require_relative "names/gate"

results = ["watch_test.rb", "repeat.rb", "unknown.rb", "apps/run.rb"].map { |file| system(RbConfig.ruby, File.join(__dir__, file)) }
exit(results.all?)
