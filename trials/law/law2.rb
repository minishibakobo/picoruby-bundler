# law2.rb <version> : laws 1 (straight), 2 (guarded: every path that returns passes the core), 3 (callback that only yields)
require_relative "law"; require "set"
def graph(fn)
  out = Hash.new { |h, k| h[k] = [] }
  fn.steps.each { |s| out[s.block] |= s.text.scan(/label %([\w.]+)/).flatten if %w[br switch].include?(s.op) }
  out
end
def start(fn) = fn.steps.first&.block
# can a return be reached without passing block
def passed?(fn, block)
  out = graph(fn); ends = fn.steps.select { |s| s.op == "ret" }.map(&:block).to_set; seen = {}; queue = [start(fn)]
  while (b = queue.pop); next if seen[b] || b == block; seen[b] = 1; return false if ends.include?(b); queue.concat(out[b]); end
  true
end
def yields?(name)
  fn = IR[name] or return false
  calls = fn.steps.select { |s| s.op == "call" }
  calls.any? { |s| s.callee.to_s.match?(YIELD) } && calls.size <= 3 && fn.steps.none? { |s| s.op == "store" } && fn.steps.count { |s| s.op == "br" }.zero?
end
# the public functions that hand values to the block of the running method: declared with the word itself read from the registry of blocks
YIELD = Regexp.union(PUBLIC.keys.select { |n| IR[n] && F[n]&.list&.none? { |_, t| t.include?("(*") } && n.match?(/yield/) }.map { |n| /\A#{n}\z/ })
def argument(fn, home, a)
  return fn.params.index(a) if fn.params.include?(a)
  s = home[a] or return
  return unless s.op == "load"
  p = s.args[0]; g = home[p]
  base, k = g && g.op == "getelementptr" ? [g.args[0], g.args.last] : [p, 0]
  i = fn.params.index(base); i && "#{i}[#{k}]"
end
def cores(name, known)
  fn = IR[name] or return []
  home = fn.steps.select(&:out).to_h { |s| [s.out, s] }; found = []
  rets = fn.steps.select { |s| s.op == "ret" }; return [] if rets.size != 1
  fn.steps.select { |s| s.op == "call" && !box?(s.callee) }.each do |call|
    next if known.key?(call.callee) || !F[call.callee] || F[call.callee].list.size != call.args.size
    next unless passed?(fn, call.block)
    cb = call.args.select { |a| a.start_with?("@") && IR.key?(a.delete_prefix("@")) }
    law = cb.empty? ? 1 : (cb.size == 1 && yields?(cb[0].delete_prefix("@")) ? 3 : next)
    words = call.args.map { |a| a.start_with?("%") ? argument(fn, home, a) : a }; next if words.include?(nil)
    used = words.grep(Integer) + words.grep(/\A\d+\[/); next if used.empty? || used.uniq != used
    rest = fn.steps.select { |s| s.op == "call" && !s.equal?(call) && !box?(s.callee) }
    next if call.out && rest.any? { |s| s.args.include?(call.out) }
    next if fn.steps.any? { |s| s.op == "store" && !s.args[1].to_s.start_with?("@") && home[s.args[1]]&.op != "alloca" }
    if law == 1
      turn = rets[0].args.empty? ? [] : turned(fn, home, rets[0].args[0], call) or next
    else turn = ["each"] end
    law = 2 if law == 1 && (rest.any? || fn.steps.any? { |s| s.op == "br" })
    found << [call.callee, law, words, turn, rest.map(&:callee)]
  end
  found
end
if $0 == __FILE__
  seeds = REG.keys.select { |n| IR[n] } | GIVEN; known = seeds.to_h { |n| [n, nil] }; queue = seeds.dup; rows = []
  while (n = queue.shift); cores(n, known).each { |c, law, w, t, r| known[c] = [law, n, w, t, r]; rows << c; queue << c }; end
  puts "#{VERSION}: reached #{rows.size}; by law #{rows.map { |c| known[c][0] }.tally.sort.inspect}"
  rows.each { |c| k = known[c]; puts "  law3 #{c} <- #{k[1]} #{k[2].inspect}" if k[0] == 3 }
  t = File.readlines("#{__dir__}/#{VERSION == "v410" ? "by_step" : "by_step40"}.tsv", chomp: true).flat_map { |l| l.split("\t", 3)[2].to_s.split.map { |w| w.split(":").first } }.uniq.reject { |x| ALLOC.key?(x) || REG.key?(x) }
  puts "answers of now: #{(t & rows).size} of #{t.size}", "  new: #{(t & rows).map { |x| "#{x}<-#{known[x][1]}(#{known[x][0]})" }.join(" ")}", "  not: #{(t - rows).join(" ")}"
  File.write("#{VERSION}/law2#{ENV[%q(OUT)]}.tsv", rows.map { |c| [c, *known[c].map(&:inspect)].join("\t") }.join("\n") + "\n")
end
