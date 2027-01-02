require_relative "names/gate"

results = ["watch_test.rb", "outside_test.rb", *Dir.glob("rules/*.rb", base: __dir__).sort - %w[rules/case.rb rules/joined.rb], "repeat.rb", "unknown.rb", "apps/run.rb", "entry.rb"].map { |file| system(RbConfig.ruby, File.join(__dir__, file)) }
exit(results.all?)
