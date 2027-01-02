# border.rb <version> : law W. the border of the content of a kind is where no pointer into it goes out any more
require_relative "law"; require "set"
NAME = ->(home) { home.to_s.sub(/\Arb_[cme]/, "") }
OWN = File.readlines("#{ENV["S"]}/facts/full.tsv", chomp: true).map { |l| l.split("\t", -1) }.select { |f| f[0] == "C" && f[2] == "class" && f[5].include?("__own__=true") }.map { |f| f[1].delete("::") }.to_set
UPS = Hash.new { |h, k| h[k] = [] }; IR.each { |n, fn| fn.steps.each { |s| UPS[s.callee] |= [n] if s.op == "call" } }
# parameters of a function that hold a pointer into content, and whether it gives one back
inner = {}  # name => true: gives back a pointer into the content of parameter i
taint = ->(fn, i) {
  word = { fn.params[i] => :object }
  6.times { fn.steps.each { |s| next unless s.out && !word[s.out]
    a = s.args.find { |x| word[x] }
    next unless a
    word[s.out] = case s.op
      when "add", "and", "or" then word[a]
      when "inttoptr" then :inside
      when "getelementptr", "phi", "select", "ptrtoint" then word[a]
      when "call" then inner[[s.callee, s.args.index(a)]] ? :inside : nil
    end
    word.delete(s.out) if word[s.out].nil? } }
  word }
4.times { IR.each { |n, fn| next if fn.ret != "ptr"; fn.params.each_index { |i| next if inner[[n, i]] || !VAL[F[n]&.list&.[](i)&.last]; w = taint[fn, i]; r = fn.steps.select { |s| s.op == "ret" }.flat_map(&:args); inner[[n, i]] = 1 if r.any? { |x| w[x] == :inside } } } }
touch = {}
IR.each { |n, fn| next if VM[n] || !F[n]; fn.params.each_index { |i| next unless VAL[F[n].list[i]&.last]; w = taint[fn, i]
  used = fn.steps.any? { |s| %w[load store].include?(s.op) && w[s.op == "load" ? s.args[0] : s.args[1]] == :inside && !(s.text =~ /RBasic/) } || fn.steps.any? { |s| s.op == "call" && s.args.each_with_index.any? { |a, j| w[a] == :inside || (w[a] && inner[[s.callee, j]]) } }
  touch[[n, i]] = 1 if used && !inner[[n, i]] } }
# of which class: by all methods whose object is handed down to it
whose = Hash.new { |h, k| h[k] = Hash.new(0) }
REG.each { |n, rows| next unless IR[n]; rows = rows.reject { |_, _, w| w.to_s.match?(/singleton|function/) }; next if rows.empty?
  at = IR[n].params.size == 3 && F[n]&.list&.[](1)&.last.to_s.include?("*") ? 2 : 0; seen = {}; q = [[n, at]]
  while (x, i = q.pop); next if seen[[x, i]] || !IR[x]; seen[[x, i]] = 1; rows.map { |r| NAME[r[0]] }.uniq.each { |k| whose[[x, i]][k] += 1 } if touch[[x, i]]
    IR[x].steps.each { |s| s.op == "call" && s.args.each_with_index { |a, j| q << [s.callee, j] if a == IR[x].params[i] && F[s.callee] } }; end }
kind = ->(k) { h = whose[k]; next "?" if h.empty?; c, n = h.max_by(&:last); n * 10 >= h.values.sum * 8 ? c : "general" }
by = touch.keys.group_by(&kind)
puts "#{VERSION}: give a pointer into content #{inner.size}; stand at a border #{touch.size}"
out = by.transform_values { |l| l.map(&:first).uniq.sort }
File.binwrite("#{VERSION}/border.bin", Marshal.dump(out))
out.select { |k, _| OWN.include?(k) }.sort_by { |_, l| -l.size }.each { |k, l| puts "  #{k} #{l.size} (registered #{l.count { |n| REG.key?(n) }}): #{l.reject { |n| REG.key?(n) }.first(60).join(" ")}" }
puts "  not owned #{out.reject { |k, _| OWN.include?(k) || %w[? general].include?(k) }.sum { |_, l| l.size }}, general #{out["general"].to_a.size}, no method reaches it #{out["?"].to_a.size}"
