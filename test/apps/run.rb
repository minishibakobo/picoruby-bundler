require_relative "../suite"

NAMES = %w[rails installs rubicure mcp sinatra minitest test-unit rspec] + Dir.children(File.join(__dir__, "gems")).filter_map { |file| file.delete_suffix(".rb") if file.end_with?(".rb") }.sort

install_bundles(Dir.glob(File.join(__dir__, "*/Gemfile")).map { File.dirname(it) })
compare(ARGV.empty? ? NAMES : ARGV) { |engine, name| Open3.capture2e(RbConfig.ruby, File.join(__dir__, "scenario.rb"), ENGINES.fetch(engine), name) }
