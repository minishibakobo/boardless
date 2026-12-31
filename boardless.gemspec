Gem::Specification.new do |spec|
  spec.name = "boardless"
  spec.version = "0.1.0"
  spec.authors = ["bash0C7"]
  spec.summary = "Test ESP32-S3 firmware from Ruby, in QEMU, without a board"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"
  spec.files = Dir["lib/**/*.rb", "firmware/**/*", "README.md", "LICENSE", base: __dir__]
  spec.metadata["allowed_push_host"] = "none"
end
