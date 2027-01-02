# reach.rb <version> : which functions stay, when what the laws link is asked of PicoRuby and the rest keeps the C of CRuby
require_relative "law"; require "set"
NAME = ->(home) { home.to_s.sub(/\Arb_[cme]/, "") }
pico = Hash.new { |h, k| h[k] = {} }; File.foreach("#{ENV["S"]}/facts/bare.tsv", chomp: true) { |l| f = l.split("\t"); pico[f[1]][f[2]] = 1 if f[0] == "M" }
facts = File.readlines("#{ENV["S"]}/facts/full.tsv", chomp: true).map { |l| l.split("\t", -1) }.select { |f| f[0] == "C" && f[2] == "class" && f[5].include?("__own__=true") }.map { |f| f[1].delete("::") }
OWN = facts.to_set
def selfs(name) = REG[name].any? { |_, _, w| w.to_s.include?("singleton") || w.to_s.include?("function") } ? nil : (IR[name].params.size == 3 && F[name].list[1]&.last.to_s.include?("*") ? 2 : 0)
def structs(name, at)
  fn = IR[name]; word = { fn.params[at] => 1 }; out = []
  3.times { fn.steps.each { |s| word[s.out] = 1 if s.op == "inttoptr" && word[s.args[0]] } }
  fn.steps.each { |s| out << s.text[/%struct\.([\w.]+)/, 1] if s.op == "getelementptr" && word[s.args[0]] }
  out.compact.uniq
end
inner = ->(name, at, depth, seen) { next [] if depth > 4 || !IR[name] || seen[[name, at]]; seen[[name, at]] = 1; structs(name, at) + IR[name].steps.select { |s| s.op == "call" && F[s.callee] }.flat_map { |s| (i = s.args.index(IR[name].params[at])) ? inner[s.callee, i, depth + 1, seen] : [] } }
by = Hash.new { |h, k| h[k] = Hash.new(0) }
REG.each { |n, rows| next unless IR[n] && (at = selfs(n)); inner[n, at, 0, {}].uniq.each { |t| rows.map { |r| NAME[r[0]] }.uniq.each { |k| by[t][k] += 1 } } }
closed = by.select { |t, ks| !%w[RBasic].include?(t) && ks.size <= 12 && ks.max_by(&:last).then { |k, n| OWN.include?(k) && n >= 2 } }.reject { |t, ks| t.match?(/\ARString|\ARArray/) }
puts "#{VERSION} content of classes that PicoRuby owns: #{closed.map { |t, ks| "#{t}(#{ks.max_by(&:last).first})" }.join(" ")}"
CLOSED = closed.keys.to_set
TOUCH = IR.select { |n, fn| !VM[n] && fn.steps.any? { |s| s.op == "getelementptr" && CLOSED.include?(s.text[/%struct\.([\w.]+)/, 1]) } }.keys.to_set
KEPT = REG.keys.select { |n| IR[n] && REG[n].any? { |h, m, _| pico[NAME[h]][m] && (OWN.include?(NAME[h]) || NAME[h] == "Kernel" || NAME[h] == "Object") } }
UPS = Hash.new { |h, k| h[k] = [] }; IR.each { |n, fn| next if VM[n]; fn.steps.each { |s| UPS[s.callee] |= [n] if s.op == "call" } }
def blocked(known)
  start = (TOUCH.to_a + VM.keys.reject { |n| known.include?(n) }.flat_map { |n| UPS[n] }).uniq.reject { |n| known.include?(n) }
  hit = start.to_set; queue = start.dup
  while (x = queue.pop); UPS[x].each { |u| next if hit.include?(u) || known.include?(u); hit << u; queue << u }; end
  hit
end
def tell(title, known)
  hit = blocked(known); regs = REG.keys.select { |n| IR[n] && !KEPT.include?(n) }
  puts "#{title}: functions that stop #{hit.size}; of #{regs.size} methods asked of CRuby #{regs.count { |n| hit.include?(n) }}; of #{PUBLIC.size} public #{PUBLIC.keys.count { |n| hit.include?(n) }}"
  hit
end
if $0 == __FILE__
  puts "functions #{IR.size} touch #{TOUCH.size} kept #{KEPT.size} given #{GIVEN.size}"
  base = (KEPT + GIVEN).to_set
  tell("nothing linked", base)
  links = follow(KEPT | GIVEN); hit = tell("law 1", base + links.keys)
  now = File.readlines("#{__dir__}/#{VERSION == "v410" ? "by_step" : "by_step40"}.tsv", chomp: true).flat_map { |l| l.split("\t", 3)[2].to_s.split.map { |w| w.split(":").first } }.uniq
  hit2 = tell("the rules of now", base + now)
  # the doors that matter most: a function that stops by itself, by how many it alone would free
  first = (TOUCH.to_a + VM.keys).select { |n| !(base + links.keys).include?(n) }
  score = first.select { |n| UPS[n].any? { |u| hit.include?(u) } || TOUCH.include?(n) }.to_h { |n| [n, UPS[n].size] }.sort_by { |_, c| -c }
  puts "first stops under law 1: #{score.size}: #{score.first(70).map { |n, c| "#{n}#{"*" if VM[n]}:#{c}" }.join(" ")}"
end
