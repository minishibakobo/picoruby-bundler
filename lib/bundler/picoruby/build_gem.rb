require_relative "extensions"

digest, file, *destinations = ARGV
target = Bundler::Picoruby::Extensions::Target.new(digest)
ENV.update(target.environment)
built = Bundler::Picoruby::Extensions.build(target, eval(File.read(file))) or exit(false)
destinations.each do |destination|
  FileUtils.mkdir_p(destination)
  FileUtils.cp_r(File.join(built, "."), destination)
end
