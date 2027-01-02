require_relative "../inputs"
require_relative "cruby_names"
require_relative "picoruby_source"
require_relative "repository"

directory = File.expand_path(ARGV.fetch(0, Inputs::ROOT))
cruby = CRubyNames.new(rubygems: Inputs.rubygem_names)
source = Inputs.picoruby
picoruby = PicoRubySource.load(source, "#{source}.names-#{RUBY_VERSION}")
repository = Repository.new(directory, cruby, picoruby, PublicHeaders.new(Inputs.cruby_source, source), SystemHeaders.new(cruby))
findings = repository.findings

puts "check A: #{repository.files.size} files of #{directory}"
puts "CRuby #{RUBY_VERSION}: #{cruby}"
puts "not loaded: #{cruby.unloaded.join(" ")}" if cruby.unloaded.any?
puts "PicoRuby #{Inputs.picoruby_revision}: #{picoruby}"
puts findings.map(&:to_line)
findings.group_by(&:rule).each { |rule, list| puts "#{list.size}\t#{rule}" }
puts "check A: #{findings.empty? ? "passed" : "FAILED"}, #{findings.size} found"
exit(findings.empty?)
