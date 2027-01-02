# doors.rb: from each answer up to the nearest functions that CRuby declares
ARGV.replace(ARGV); load "#{__dir__}/declared.rb"
UP = Hash.new { |h, k| h[k] = [] }
F.each_value { |f| next if VM[f.name]; (f.calls.flat_map { |c, _, _| Array(c[1]) if %i[function choice].include?(c[0]) }.compact | f.refs).each { |t| UP[t] |= [f.name] } }
targets = File.readlines(ARGV[1], chomp: true).flat_map { |l| l.split("\t", 3)[2].to_s.split.map { |w| w.split(":").first } }.uniq.reject { |t| REG.key?(t) || ALLOC.key?(t) }
tot = Hash.new(0)
targets.each do |t|
  seen = { t => 1 }; queue = PUBLIC[t] ? [] : [t]; doors = { public: [], registered: [], none: [] }
  doors[:public] << t if PUBLIC[t]
  while (x = queue.pop)
    ups = UP[x].reject { |u| seen[u] }
    doors[:none] << x if UP[x].empty?
    ups.each { |u| seen[u] = 1; REG.key?(u) || ALLOC.key?(u) ? doors[:registered] << u : PUBLIC[u] ? doors[:public] << u : queue << u }
  end
  homes = doors[:registered].flat_map { |d| (REG[d].map(&:first) + ALLOC[d]).compact }.tally.sort_by { |k, v| -v }
  puts "#{t}\tregistered=#{doors[:registered].size} in #{homes.size} homes #{homes.first(4).map { |k, v| "#{k}:#{v}" }.join(",")}\tpublic=#{doors[:public].size} #{doors[:public].first(6).join(",")}\tdead ends=#{doors[:none].size}\tinside=#{seen.size}"
end
