require "rake/testtask"

Rake::TestTask.new do |t|
  t.description = "Test the library itself, with a pretend QEMU"
  t.libs = ["lib"]
  t.pattern = "test/*_test.rb"
end

desc "Download QEMU, or say where it is"
task :qemu do
  ruby "-Ilib", "-rboardless", "-e", "puts Boardless::Qemu.path"
end

task default: :test
