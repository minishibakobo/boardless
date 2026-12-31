require "digest"
require "fileutils"
require "open3"
require "rbconfig"

class Boardless
  module Qemu
    VERSION = "esp_develop_9.2.2_20261109"
    RELEASE = "https://github.com/espressif/qemu/releases/download/esp-develop-9.2.2-20261109"
    BUILDS = {
      "x86_64-linux" => ["x86_64-linux-gnu", "fbc3bffa9fa71192847969a627a584aabe2e86d85bed4902a096ff06c2b8a815"],
      "aarch64-linux" => ["aarch64-linux-gnu", "dad4a8f44b5649b1f110963d479a77edb0ad2484cde79403e3a19c50efdd5281"],
      "x86_64-darwin" => ["x86_64-apple-darwin", "f0d0e055fb4e190cc2c652f0591f74ea00e543acd7b88cde7e34d24f51f87d11"],
      "aarch64-darwin" => ["aarch64-apple-darwin", "35d0b68908c90697f997543e0c604d4462b46abff7c4bcb07ba513dcc300c792"]
    }.freeze
    LIBRARIES = {
      "linux" => "sudo apt-get install libgcrypt20 libglib2.0-0 libpixman-1-0 libsdl2-2.0-0 libslirp0",
      "darwin" => "brew install libgcrypt glib pixman sdl2 libslirp"
    }.freeze

    module_function

    # The QEMU named by ENV["QEMU"], or Espressif's build, downloaded when it is not there yet.
    def path
      ENV["QEMU"] || begin
        directory = File.join(ENV["XDG_CACHE_HOME"] || File.expand_path("~/.cache"), "boardless", VERSION)
        binary = "#{directory}/qemu/bin/qemu-system-xtensa"
        download(directory) unless File.executable?(binary)
        check(binary)
      end
    end

    def platform
      cpu = RbConfig::CONFIG["host_cpu"].sub("arm64", "aarch64").sub("amd64", "x86_64")
      "#{cpu}-#{RbConfig::CONFIG["host_os"][/linux|darwin/]}"
    end

    def download(directory)
      build, sha256 = BUILDS.fetch(platform) { raise Error, "no QEMU for #{platform}; set QEMU to the path of yours" }
      url = "#{RELEASE}/qemu-xtensa-softmmu-#{VERSION}-#{build}.tar.xz"
      partial = "#{directory}.#{Process.pid}"
      FileUtils.mkdir_p(partial)
      warn "downloading #{url}"
      run("curl", "-fsSL", "-o", "#{partial}/qemu.tar.xz", url)
      found = Digest::SHA256.file("#{partial}/qemu.tar.xz").hexdigest
      raise Error, "#{url} has the SHA-256 #{found}, not #{sha256}" unless found == sha256
      run("tar", "-xJf", "#{partial}/qemu.tar.xz", "-C", partial)
      File.delete("#{partial}/qemu.tar.xz")
      FileUtils.rm_rf(directory)
      File.rename(partial, directory)
    ensure
      FileUtils.rm_rf(partial) if partial
    end

    def check(binary)
      output, status = Open3.capture2e(binary, "--version")
      return binary if status.success?
      raise Error, "QEMU does not start. Install its libraries: #{LIBRARIES[platform[/linux|darwin/]]}\n#{output}"
    end

    def run(*command)
      output, status = Open3.capture2e(*command)
      raise Error, "#{command.first} failed: #{output}" unless status.success?
    end
  end
end
