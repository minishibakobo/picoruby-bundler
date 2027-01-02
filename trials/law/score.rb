# score.rb : of public functions that are registered too, does the observation find the method they are registered as
require_relative "law"
rows = File.readlines("#{__dir__}/reg410.out", chomp: true).map { |l| l.split("\t") }
count = Hash.new { |h, k| h[k] = [] }
rows.each do |name, found|
  links, _ = (eval(found) rescue [nil, nil]); (count["unreadable"] << name; next) unless links
  (count["no link"] << name; next) if links.empty?
  said = links.flat_map { |l| l.flatten.grep(String) }.map { |t| t.sub(/@\d+\z/, "") }
  own = REG[name].map { |r| r[1].to_s }
  count[(own & said).any? ? "own method found" : "only another method found"] << name
end
count.each { |k, l| puts "#{k} #{l.size}: #{l.first(25).join(" ")}" }
