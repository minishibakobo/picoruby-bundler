# score2.rb <version> : what running the unchanged CRuby says of each link that the law gives
v = ARGV[0]; require_relative "law"
law = File.readlines("#{v}/law2.tsv", chomp: true).to_h { |l| a = l.split("\t"); [a[0], { law: a[1], from: eval(a[2]), words: eval(a[3]), calls: eval(a[5]) }] }
root = ->(n) { n = law[n][:from] while law[n]; n }
out = Hash.new { |h, k| h[k] = [] }
File.foreach("#{v}/law2.out", chomp: true) do |l|
  name, found = l.split("\t"); k = law[name] or next
  (out["not observable (its types)"] << name; next) if found.start_with?("not observable")
  links, _ = eval(found); own = REG[root[name]].to_a.map { |r| r[1].to_s }
  fixed = k[:words].any? { |w| w.to_s.match?(/\A-?\d+\z|\A[a-z@]/) && !w.is_a?(Integer) }
  said = links.flat_map { |x| x.flatten.grep(String) }.map { |t| t.sub(/@\d+\z/, "") }
  key = own.empty? ? "its root has no method, only the C API" : links.empty? ? (fixed ? "no link seen, the law fixes an argument" : "no link seen") : (own & said).any? ? "the method of the law is seen" : "another method is seen"
  out[key] << "#{name}<-#{root[name]}"
end
puts v; out.sort_by { |_, l| -l.size }.each { |k, l| puts "#{l.size} #{k}: #{l.first(12).join(" ")}" }
