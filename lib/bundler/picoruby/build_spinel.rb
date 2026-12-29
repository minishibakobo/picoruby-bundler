require "bundler/setup"
require "json"

tool, name, directory = ARGV
$LOAD_PATH.unshift(File.join(tool, "lib"))
require "spinel_mrbgem"

output = $stdout.dup
$stdout.reopen($stderr)
begin
  gem = SpinelMrbgem::Rubygem.new(Gem::Specification.find_by_name(name))
  left_out = gem.uncarried
  abort "it adds methods that would be missing on PicoRuby: #{left_out.join(", ")}" if left_out.any?
  SpinelMrbgem::CLI.run(["--gem", name, "-d", directory])
rescue SpinelMrbgem::Error => error
  abort error.message
end
own = gem.spec.full_require_paths.select { File.directory?(it) }.map { "#{File.realpath(it)}/" }
features = gem.loaded.filter_map { |feature, path| feature if own.any? { path.start_with?(it) } }
output.puts JSON.generate("name" => name, "directory" => File.join(directory, "picoruby-#{name.tr("-", "_")}"), "feature" => gem.feature, "features" => features - [gem.feature])
