# list.rb <facts.bin> <ruby> <which>: lines for see.rb. which = registered | public | names...
fx, ruby, *which = ARGV; ARGV.replace([fx, "/dev/null"]); load "#{__dir__}/declared.rb"
at = `nm #{ruby}`.scan(/^(\h+) [tT] (\w+)$/).each_with_object({}) { |(a, n), h| h[n] ||= a }
names = case which.first when "registered" then PUBLIC.keys.select { |n| REG.key?(n) } when "public" then PUBLIC.keys - REG.keys else which end
names.each { |n| f = F[n] or next; next unless at[n]; puts [n, at[n], f.type[/\A(.*?)\s*\(/, 1], *f.list.map(&:last)].join("\t") }
