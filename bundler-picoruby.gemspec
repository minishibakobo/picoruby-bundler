Gem::Specification.new do |spec|
  spec.name = "bundler-picoruby"
  spec.version = "0.1.0"
  spec.summary = "Bundler plugin that runs the RubyGem packages and apps of CRuby on PicoRuby"
  spec.authors = ["bash0C7"]
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.1.0"
  spec.files = ["plugins.rb", "LICENSE"] + Dir["lib/**/*.rb", "picoruby/**/*.rb", "examples/build_config/*.rb", "mrbgems/**/*"]
  spec.require_paths = ["lib"]
end
