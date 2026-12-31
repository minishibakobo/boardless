# boardless

Test the firmware of an ESP32-S3 from Ruby, without a board.

boardless runs the firmware that you built with ESP-IDF in Espressif's QEMU. Your test waits for lines in the log, types
into the serial port, talks to the board over TCP, and restarts it.

```ruby
require "boardless"

board = Boardless.new("build", forward: { 8080 => 80 })
board.boot
board.wait_for("server started")
board.puts("status")
puts board.wait_for(/uptime: (\d+)/)[1]
board.restart
board.wait_for("server started")
```

When the firmware crashes or a line does not come, `wait_for` raises an error with the last lines of the log, so the test
fails.

It is a RubyGem for CRuby on your computer. It works with any test framework, or with none.

## Requirements

- CRuby 4.
- Linux or macOS, on x86_64 or arm64. Only Linux on x86_64 is tested.
- A firmware for the ESP32-S3, built with [ESP-IDF](https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/).
  ESP-IDF v5.5.4 is tested.
- `curl` and `tar` with xz. They download and unpack QEMU the first time you boot a board.

QEMU needs some libraries. On macOS:

```sh
brew install libgcrypt glib pixman sdl2 libslirp
```

On Ubuntu and Debian:

```sh
sudo apt-get install libgcrypt20 libglib2.0-0 libpixman-1-0 libsdl2-2.0-0 libslirp0
```

To use a QEMU that you already have, set `QEMU` to the path of its `qemu-system-xtensa`.

## Installation

boardless is not on rubygems.org. Name its directory in your `Gemfile`:

```ruby
gem "boardless", path: "path/to/boardless"
```

## Preparing the firmware

QEMU shows what the firmware prints to UART0, and has no Wi-Fi. Make a separate build for it.

1. Add [`firmware/sdkconfig.qemu`](firmware/sdkconfig.qemu) to your settings. It sends the console to UART0 and turns on
   QEMU's Ethernet:

   ```sh
   idf.py -B build-qemu -DSDKCONFIG=build-qemu/sdkconfig -DIDF_TARGET=esp32s3 \
     "-DSDKCONFIG_DEFAULTS=sdkconfig.defaults;path/to/boardless/firmware/sdkconfig.qemu" build
   ```

2. If the firmware uses the network, connect it by Ethernet in this build. Add the component `qemu_eth` to your
   `CMakeLists.txt`, before `include(...)`:

   ```cmake
   list(APPEND EXTRA_COMPONENT_DIRS path/to/boardless/firmware/qemu_eth)
   ```

   Add `qemu_eth` to the `PRIV_REQUIRES` of your main component too. Then call these in place of your Wi-Fi code:

   ```c
   #include <qemu_eth.h>

   ESP_ERROR_CHECK(qemu_eth_init());
   ESP_ERROR_CHECK(qemu_eth_start(pdMS_TO_TICKS(30000)));  // waits for an IP address
   ```

   `qemu_eth_init` also calls `esp_netif_init` and `esp_event_loop_create_default`, so do not call them again.

## Usage

### Starting and stopping

```ruby
board = Boardless.new("build-qemu", forward: { 8080 => 80 })
```

The first argument is the build directory. Each pair in `forward` is a TCP port of your computer and the port of the board
that it leads to. Connect to `127.0.0.1`. All other arguments are optional:

| Argument | Meaning |
| --- | --- |
| `forward:` | The ports, as above |
| `images:` | Files to write over the build, such as `{ 0x210000 => "storage.bin" }`. The key is the offset in the flash |
| `crash:` | A Regexp for the lines that mean a failure. Without it, `Boardless::CRASH`: a panic, an `abort` or a failed `assert` |

To treat your own error lines as a crash too:

```ruby
Boardless.new("build-qemu", crash: Regexp.union(Boardless::CRASH, /^fatal:/))
```

- `boot` writes the firmware to an empty flash and starts it.
- `restart` turns the board off and on. What the firmware saved in its flash stays.
- `stop` turns it off. This also happens when your Ruby program ends.

### Waiting

```ruby
board.wait_for("ready")
board.wait_for(/temperature: (\d+)/, timeout: 10)[1]
board.wait_until("two connections") { board.log.scan("connected").size == 2 }
```

- `wait_for` looks at what the board has printed since it started, or since your last `puts`. It returns a `MatchData`.
- `wait_until` waits until its block is true, and returns its value. The text is for the error message.
- Both wait 60 seconds unless you give a `timeout:`. They raise `Boardless::Timeout` when the time is over, and
  `Boardless::Crash` when the firmware crashes or QEMU ends.
- `check` raises `Boardless::Crash` if the firmware has crashed, without waiting. Call it at the end of a test.

### Serial port

- `puts` sends a line, and `write` sends bytes without a newline.
- `log` returns all that the board has printed since it started.

### Network

`packets` returns every Ethernet frame since the board started, in the pcap format. `network.pcap`, in the directory that
`files` names, is the same file, and Wireshark opens it. `serial.log` is next to it.

## What it cannot do

- Other chips than the ESP32-S3.
- Wi-Fi, Bluetooth, the USB port of the chip, and devices that you connect to pins.
- UDP ports. `forward` is for TCP.
- Timing. QEMU does not run at the speed of a board.

## Development

```sh
bundle install
bundle exec rake test    # tests the library with a pretend QEMU
```

## License

MIT
