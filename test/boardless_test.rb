require "json"
require "minitest/autorun"
require "boardless"
require "tmpdir"

ENV["QEMU"] = File.expand_path("pretend_qemu.rb", __dir__)

class BoardlessTest < Minitest::Test
  def setup
    @build = Dir.mktmpdir
    File.binwrite("#{@build}/app.bin", "\0app")
    write_settings
    @board = Boardless.new(@build, forward: { 18080 => 80 })
  end

  def teardown
    @board.stop
    FileUtils.rm_rf(@build)
  end

  def write_settings(chip: "esp32s3", size: "2MB")
    File.write("#{@build}/flasher_args.json", JSON.generate(
      flash_settings: { flash_size: size }, flash_files: { "0x0" => "app.bin" }, extra_esptool_args: { chip: }
    ))
  end

  def test_the_flash_holds_each_image_at_its_offset
    File.binwrite("#{@build}/storage.bin", "files")
    flash = Boardless::Flash.image(@build, 0x1000 => "#{@build}/storage.bin")
    assert_equal 2 * 1024 * 1024, flash.bytesize
    assert_equal "\0app\xFF".b, flash[0, 5]
    assert_equal "\xFFfiles\xFF".b, flash[0xfff, 7]
  end

  def test_an_image_past_the_end_of_the_flash_is_refused
    assert_raises(Boardless::Error) { Boardless::Flash.image(@build, 0x1ffffe => "#{@build}/app.bin") }
  end

  def test_another_chip_is_refused
    write_settings(chip: "esp32c3")
    assert_match(/esp32c3/, assert_raises(Boardless::Error) { @board.boot }.message)
  end

  def test_restart_keeps_what_the_board_saved_and_boot_does_not
    @board.boot.wait_for("start 0\n")
    @board.restart.wait_for("start 1\n")
    @board.boot.wait_for("start 0\n")
  end

  def test_ports_are_forwarded
    @board.boot
    assert_equal "127.0.0.1:18080-:80", @board.wait_for(/hostfwd=tcp:(\S+)/)[1]
  end

  def test_a_line_gets_its_own_answer
    @board.boot.wait_for("ready")
    @board.puts("more")
    assert_equal "ready for more", @board.wait_for(/ready.*/)[0]
    assert_includes @board.log, "start 0"
  end

  def test_a_crash_ends_the_wait
    @board.boot.puts("crash")
    assert_match(/LoadProhibited/, assert_raises(Boardless::Crash) { @board.wait_for("never") }.message)
  end

  def test_the_end_of_qemu_ends_the_wait
    @board.boot.puts("end")
    assert_match(/the pretend QEMU ends/, assert_raises(Boardless::Crash) { @board.wait_for("never") }.message)
  end

  def test_what_does_not_come_is_a_timeout
    @board.boot
    assert_raises(Boardless::Timeout) { @board.wait_for("never", timeout: 0.3) }
  end
end
