require "json"

class Boardless
  module Flash
    ERASED = "\xFF".b.freeze

    module_function

    # What the flash memory holds after `idf.py flash` of this build, then the extra images.
    def image(build, extra = {})
      settings = JSON.parse(File.read("#{build}/flasher_args.json"))
      chip = settings.dig("extra_esptool_args", "chip")
      raise Error, "#{build} is for the #{chip}; only the esp32s3 is supported" unless chip == "esp32s3"
      size = settings.dig("flash_settings", "flash_size")
      megabytes = size.to_s[/\A(\d+)MB\z/, 1] or raise Error, "the flash size is #{size.inspect}; set it in sdkconfig"
      files = settings["flash_files"].to_h { |offset, file| [Integer(offset), File.expand_path(file, build)] }
      flash = ERASED * (Integer(megabytes) * 1024 * 1024)
      files.merge(extra).each do |offset, file|
        content = File.binread(file)
        raise Error, "#{file} does not fit in #{size} of flash" if offset + content.bytesize > flash.bytesize
        flash[offset, content.bytesize] = content
      end
      flash
    end
  end
end
