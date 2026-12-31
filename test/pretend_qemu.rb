#!/usr/bin/env ruby
# Stands in for QEMU: prints like a board, answers each line, and counts its starts in the flash.
flash = ARGV.join(" ")[/file=(\S+flash\.bin)/, 1]
$stdout.sync = true
starts = File.binread(flash, 1).ord
File.binwrite(flash, (starts + 1).chr, 0)
print "start #{starts}\r\n", "network #{ARGV[ARGV.index("-nic") + 1]}\r\n", "ready\r\n"
while (line = $stdin.gets)
  case line.chomp
  when "crash" then print "Guru Meditation Error: Core 0 panic'ed (LoadProhibited)\r\n"
  when "end" then abort "the pretend QEMU ends"
  else print "ready for #{line.chomp}\r\n"
  end
end
