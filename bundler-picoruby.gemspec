Gem::Specification.new do |spec|
  spec.name = "bundler-picoruby"
  spec.version = "0.1.0"
  spec.summary = "Bundler plugin that writes the load path, the gem list and RbConfig for PicoRuby at bundle install"
  spec.authors = ["bash0C7"]
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.1.0"
  spec.files = ["plugins.rb", "LICENSE", "LICENSE.rubygems"] + Dir["lib/**/*.rb", "picoruby/lib/**/*.rb", "picoruby/bin/*.rb", "picoruby/prefix/**/*.rb", "examples/build_config/*.rb", "mrbgems/**/*"]
  spec.require_paths = ["lib"]
end
