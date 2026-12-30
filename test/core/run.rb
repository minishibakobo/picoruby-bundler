require_relative "../suite"

LIMIT = ENV["RUN_TIMEOUT"] || "120"
NAMES = Dir.glob("*_test.rb", base: __dir__).map { it.delete_suffix("_test.rb") }.sort

def output_of(engine, name)
  environment = Bundler.unbundled_env.merge("LANG" => "C.UTF-8", "LC_ALL" => nil, "PATH" => "#{ENGINES.fetch(engine)}:#{ENV["PATH"]}")
  output, status = Open3.capture2e(environment, "timeout", "-s", "KILL", LIMIT, "bundle", "exec", "ruby", "#{name}_test.rb", chdir: __dir__, unsetenv_others: true, stdin_data: "")
  ["#{output}exit #{status.exitstatus.inspect}\n", status]
end

install_bundles([__dir__])
compare(ARGV.empty? ? NAMES : ARGV) { |engine, name| output_of(engine, name) }
