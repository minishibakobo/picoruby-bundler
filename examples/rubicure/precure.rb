require "rubicure"

Rubicure::Girl.sleep_sec = 0

puts "RUBY_ENGINE: #{RUBY_ENGINE}"
puts

girl = Cure.peace
puts "#{girl.human_name} (#{girl.name})"
girl.transform!
puts "-> #{girl.name}"
girl.humanize!
puts

puts "シリーズ数: #{Precure.map(&:series_name).count}"
puts "最初のシリーズ: #{Precure.unmarked.title}"
puts "ふたりはプリキュアの2人: #{Precure.unmarked.girls.map(&:name).join(', ')}"
puts

girl = Cure.black
girl.transform!
puts girl.name
puts "誕生日がある全員の数: #{Precure.all_girls.count { |g| g.respond_to?(:birthday) && g.birthday }}"
