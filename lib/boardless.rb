require "fileutils"

# An ESP32-S3 board in QEMU, running a firmware that `idf.py build` made.
class Boardless
  class Error < StandardError; end
  # The firmware crashed, or QEMU ended.
  class Crash < Error; end
  # What a test waits for did not come in time.
  class Timeout < Error; end

  # The directory of the parts that go into the firmware.
  FIRMWARE = File.expand_path("../firmware", __dir__)
  # What ESP-IDF prints when a firmware crashes.
  CRASH = /Guru Meditation|abort\(\) was called|assert failed|stack overflow in task|Rebooting\.\.\./
  HOST = "127.0.0.1"
  # The fuses that tell the firmware which revision of the chip it is on.
  EFUSE = Array.new(1024, 0).tap { |bytes| bytes[37] = 0x0c; bytes[64] = 0x01 }.pack("C*").freeze

  attr_reader :files

  # build:   the build directory of idf.py
  # forward: { port of this computer => TCP port of the board }
  # images:  { offset in the flash => file }, written over the build's own
  # crash:   the pattern in the log that means the firmware failed
  def initialize(build, forward: {}, images: {}, crash: CRASH)
    @build = File.expand_path(build)
    @files = "#{@build}/boardless"
    @forward = forward
    @images = images
    @crash = crash
  end

  # Starts the board with the firmware freshly written; nothing it saved before is left.
  def boot
    stop
    FileUtils.mkdir_p(files)
    File.binwrite("#{files}/flash.bin", Flash.image(@build, @images))
    start
  end

  # Turns the board off and on again. What it saved in its flash stays.
  def restart
    raise Error, "boot the board before you restart it" unless File.exist?("#{files}/flash.bin")
    stop
    start
  end

  def stop
    return self unless @pid
    Process.kill("TERM", @pid) unless ended?
    50.times { ended? ? break : sleep(0.1) }
    unless ended?
      Process.kill("KILL", @pid)
      Process.wait(@pid)
    end
    @serial.close
    @pid = nil
    self
  end

  # All that the board has printed since it started.
  def log = read(0)

  # All Ethernet frames since the board started, as the bytes of a pcap file.
  def packets = File.exist?(capture) ? File.binread(capture) : "".b

  # Sends a line to the serial port. wait_for then sees only what is printed after it.
  def puts(line = "") = write("#{line}\n")

  # Sends bytes to the serial port as they are.
  def write(bytes)
    raise Error, "the board is not running" unless @pid
    @seen = File.size(serial_log)
    @serial.write(bytes)
    self
  rescue Errno::EPIPE
    raise Crash, "QEMU ended: #{File.read("#{files}/qemu.log")}\n#{tail}"
  end

  # Waits until the board has printed a String or a match of a Regexp. Returns the MatchData.
  def wait_for(pattern, timeout: 60)
    regexp = pattern.is_a?(Regexp) ? pattern : Regexp.new(Regexp.escape(pattern))
    wait_until(pattern.inspect, timeout:) { read(@seen).match(regexp) }
  end

  # Waits until the block returns something true, and returns it.
  def wait_until(what = "the condition", timeout: 60)
    deadline = now + timeout
    loop do
      ended = ended?
      check
      result = yield
      return result if result
      raise Crash, "QEMU ended: #{File.read("#{files}/qemu.log")}\n#{tail}" if ended
      raise Timeout, "no #{what} in #{timeout} s\n#{tail}" if now > deadline
      sleep 0.1
    end
  end

  # Raises Crash if the firmware has crashed since it started.
  def check
    raise Error, "the board is not running" unless @pid
    line = log.each_line.find { |text| text.match?(@crash) }
    raise Crash, "#{line.strip}\n#{tail}" if line
    self
  end

  private

  def start
    qemu = Qemu.path
    File.binwrite("#{files}/efuse.bin", EFUSE)
    File.binwrite(serial_log, "")
    FileUtils.rm_f(capture)
    @seen = 0
    @status = nil
    input, @serial = IO.pipe
    @pid = Process.spawn(qemu, *arguments, in: input, out: serial_log, err: "#{files}/qemu.log")
    input.close
    @serial.sync = true
    @at_exit ||= at_exit { stop }
    self
  end

  def arguments
    ports = @forward.map { |here, there| ",hostfwd=tcp:#{HOST}:#{here}-:#{there}" }.join
    ["-M", "esp32s3", "-m", "8M", "-display", "none", "-monitor", "none", "-serial", "stdio",
     "-drive", "file=#{files}/flash.bin,if=mtd,format=raw",
     "-drive", "file=#{files}/efuse.bin,if=none,format=raw,id=efuse",
     "-global", "driver=nvram.esp32s3.efuse,property=drive,value=efuse",
     "-global", "driver=timer.esp32s3.timg,property=wdt_disable,value=true",
     "-nic", "user,id=net,model=open_eth#{ports}",
     "-object", "filter-dump,id=dump,netdev=net,file=#{capture}"]
  end

  def serial_log = "#{files}/serial.log"

  def capture = "#{files}/network.pcap"

  def read(from)
    File.binread(serial_log, nil, from).force_encoding("UTF-8").scrub.gsub("\r\n", "\n")
  end

  def tail = "the last lines of #{serial_log}:\n#{log.lines.last(15).join}"

  def ended?
    @status ||= Process.wait2(@pid, Process::WNOHANG)&.last
  end

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

require_relative "boardless/flash"
require_relative "boardless/qemu"
