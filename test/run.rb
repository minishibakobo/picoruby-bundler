require_relative "names/gate"

results = ["watch_test.rb", "rules/meeting.rb", "rules/crossing.rb", "rules/ending.rb", "rules/block.rb", "rules/start.rb", "rules/through.rb", "rules/sized.rb", "rules/attribute.rb", "rules/missed.rb", "repeat.rb", "unknown.rb", "apps/run.rb", "entry.rb"].map { |file| system(RbConfig.ruby, File.join(__dir__, file)) }
exit(results.all?)
