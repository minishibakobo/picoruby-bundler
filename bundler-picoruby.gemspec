Gem::Specification.new do |spec|
  spec.name = "bundler-picoruby"
  spec.version = "0.2.0"
  spec.summary = "Runs the RubyGems of a bundle on PicoRuby"
  spec.authors = ["minishibakobo"]
  spec.homepage = "https://github.com/minishibakobo/picoruby-bundler"
  spec.license = "MIT"
  spec.files = Dir.glob("{bin,fixed,lib,mrbgems}/**/*", base: __dir__).select { |file| File.file?(File.join(__dir__, file)) } + %w[LICENSE cruby.pin picoruby.pin plugins.rb]
end
