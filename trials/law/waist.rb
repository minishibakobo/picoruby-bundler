# waist.rb <version> : which functions open the content of an object themselves, and of whose object
require_relative "law"; require "set"
OWN = File.readlines("#{ENV["S"]}/facts/full.tsv", chomp: true).map { |l| l.split("\t", -1) }.select { |f| f[0] == "C" && f[2] == "class" && f[5].include?("__own__=true") }.map { |f| f[1].delete("::") }.to_set
NAME = ->(home) { home.to_s.sub(/\Arb_[cme]/, "") }
OPEN = {}   # function => { index of parameter => [struct, ...] }
IR.each do |name, fn|
  f = F[name] or next
  f.list.each_with_index do |(_, type), at|
    next unless VAL[type] && fn.params[at]&.start_with?("%")
    from = { fn.params[at] => 1 }; place = {}; seen = []
    4.times { fn.steps.each { |s| next unless s.out
      from[s.out] = 1 if %w[add and freeze].include?(s.op) && from[s.args[0]] && s.args.drop(1).none? { |a| a.start_with?("%") }
      place[s.out] = 1 if s.op == "inttoptr" && from[s.args[0]] } }
    fn.steps.each do |s|
      on = s.op == "store" ? s.args[1] : s.args[0]
      next unless place[on]
      kind = s.text[/getelementptr (?:inbounds )?%(?:struct|union)\.([\w.]+)/, 1]
      if s.op == "getelementptr" then seen << (kind || "place") unless kind == "RBasic"
      elsif %w[load store].include?(s.op) && from[fn.steps.find { |x| x.out == on }.args[0]] && fn.steps.find { |x| x.out == on }.args[0] != fn.params[at] then seen << "place" end
    end
    (OPEN[name] ||= {})[at] = seen.uniq if seen.any?
  end
end
# whose object: the class of every registered method whose self is handed down to it
WHOSE = Hash.new { |h, k| h[k] = Hash.new(0) }
REG.each do |n, rows|
  next unless IR[n] && rows.none? { |_, _, w| w.to_s.match?(/singleton|function/) }
  at = IR[n].params.size == 3 && F[n]&.list&.[](1)&.last.to_s.include?("*") ? 2 : 0; seen = {}; queue = [[n, at]]
  while (x, i = queue.pop)
    next if seen[[x, i]] || !IR[x]; seen[[x, i]] = 1
    rows.each { |h, _, _| WHOSE[[x, i]][NAME[h]] += 1 } if OPEN.dig(x, i)
    IR[x].steps.each { |s| s.op == "call" && s.args.each_with_index { |a, j| queue << [s.callee, j] if a == IR[x].params[i] && F[s.callee] } }
  end
end
def whose(name, at) = WHOSE[[name, at]].then { |h| h.empty? ? nil : h.max_by(&:last).first }
if $0 == __FILE__
  outside = OPEN.reject { |n, _| VM[n] }
  puts "#{VERSION}: #{IR.size} functions, #{outside.size} open the content of an object that they are given"
  rows = outside.flat_map { |n, ats| ats.map { |at, s| [n, at, s, whose(n, at)] } }
  rows.group_by { |_, _, _, k| k.nil? ? "?" : OWN.include?(k) ? "owned by PicoRuby" : "other" }.each { |k, l| puts "#{k}: #{l.map(&:first).uniq.size}" }
  mine = rows.select { |_, _, s, k| k && OWN.include?(k) && s.none? { |x| x.match?(/\AR(?:String|Array)/) } }.group_by(&:last)
  mine.sort_by { |_, l| -l.size }.each { |k, l| puts "  #{k} #{l.size}: #{l.map { |n, at, s, _| "#{n}@#{at}" }.join(" ")[0, 900]}" }
end
if $0 == __FILE__
  q = OPEN.reject { |n, _| VM[n] }.select { |n, ats| ats.any? { |at, _| whose(n, at).nil? } }.keys
  puts "unknown whose: #{q.first(150).join(" ")}"
  %w[RHASH_AR_TABLE RHASH_ST_TABLE RHASH_SIZE].each { |n| p [n, OPEN[n], IR[n]&.steps&.map(&:text)&.first(6)] }
end
