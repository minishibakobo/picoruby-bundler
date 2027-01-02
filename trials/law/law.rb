# law.rb <version> : what is known gives its one core, and so on down
# law 1: known(p) = E(core(p, constants)), E only changes how the result is represented  =>  core(p, constants) = E^-1(known(p))
require_relative "flow"; VERSION = ARGV[0]; ARGV.replace(["#{__dir__}/#{VERSION}/facts.bin", "/dev/null"]); load "#{__dir__}/declared.rb"
IR = Marshal.load(File.binread("#{__dir__}/#{VERSION}/ir.bin"))
VAL = ->(t) { t.to_s.gsub(/\bconst\b/, "").strip == "VALUE" }
def back(name) = F[name]&.type&.[](/\A(.*?)\s*\(/, 1)
PURE = {}; def pure?(name) = PURE.fetch(name) { PURE[name] = false; PURE[name] = GIVEN.include?(name) || ((fn = IR[name]) && fn.steps.none? { |s| %w[load store].include?(s.op) } && fn.steps.all? { |s| s.op != "call" || s.callee.start_with?("llvm.") || pure?(s.callee) }) }
def box?(name) = pure?(name) && (f = F[name]) && VAL[back(name)] && f.list.any? && f.list.none? { |_, t| VAL[t] || t.include?("*") }
GIVEN = Dir["#{__dir__}/gen/fixed/*.c"].flat_map { |x| File.read(x).scan(/^(?:[A-Za-z_][\w *]*[ *])?\(?([a-z_A-Z]\w+)\)?\(/).flatten }.uniq.select { |n| F[n] && PUBLIC[n] }
Link = Struct.new(:core, :from, :root, :where, :turn, :left, :checks)
# a step that only changes the representation, and that can be undone
def turned(fn, home, word, core)
  turns = []
  loop do
    step = home[word] or return
    return turns if step.equal?(core)
    case step.op
    when "zext", "sext" then turns << step.op; word = step.args[0]
    when "trunc" then return unless step.text.match?(/ to i1\z/); turns << "truth"; word = step.args[0]
    when "icmp" then return unless step.text.match?(/\Aicmp (?:eq|ne) \S+ %[\w.]+, (?:0|null)/); turns << (step.text.include?(" eq ") ? "none" : "any"); word = step.args[0]
    when "select" then return unless step.args.drop(1).none? { |a| a.start_with?("%") } && step.args[1] != step.args[2]; turns << "of #{step.args.drop(1).join("/")}"; word = step.args[0]
    when "call" then return unless box?(step.callee); turns << "box"; word = step.args[0]
    else return end
    return unless word&.start_with?("%")
  end
end
def core(name)
  fn = IR[name] or return
  home = fn.steps.select(&:out).to_h { |s| [s.out, s] }
  calls = fn.steps.select { |s| s.op == "call" && !box?(s.callee) }
  rets = fn.steps.select { |s| s.op == "ret" }; return unless rets.size == 1
  return if fn.steps.any? { |s| %w[store load getelementptr switch].include?(s.op) }
  void = rets[0].args.empty?
  calls.each do |call|
    rest = calls - [call]
    next if rest.any? { |c| c.out && fn.steps.any? { |s| s != c && s.args.include?(c.out) } }
    turn = void ? [] : turned(fn, home, rets[0].args[0], call) or next
    next if call.callee.start_with?("%") || !F[call.callee] || F[call.callee].list.size != call.args.size
    mine = call.args.select { |a| a.start_with?("%") }
    next unless mine.uniq == mine && mine.any? && mine.all? { |a| fn.params.include?(a) }
    left = fn.params - mine
    return Link.new(call.callee, name, nil, call.args.map { |a| a.start_with?("%") ? fn.params.index(a) : a }, turn, left.size, rest.map(&:callee))
  end
  nil
end
def follow(seeds)
  known = seeds.to_h { |n| [n, n] }; queue = seeds.dup; links = {}
  while (name = queue.shift)
    link = core(name) or next
    link.root = known[name]; (links[link.core] ||= []) << link
    next if known[link.core]
    known[link.core] = known[name]; queue << link.core
  end
  links
end
if $0 == __FILE__
  seeds = REG.keys.select { |n| IR[n] } | GIVEN
  links = follow(seeds); fresh = links.reject { |c, _| seeds.include?(c) }
  plain = fresh.select { |_, l| l.any? { |x| x.left.zero? && x.checks.empty? } }
  puts "#{VERSION}: seeds #{seeds.size}; cores reached #{fresh.size}; without other calls or parameters left #{plain.size}"
  File.write("#{__dir__}/#{VERSION}/law1.tsv", fresh.map { |c, l| x = l.min_by { |y| [y.left, y.checks.size] }; [c, x.from, x.root, x.where.inspect, x.turn.join("."), x.left, x.checks.join(",")].join("\t") }.sort.join("\n") + "\n")
  t = File.readlines("#{__dir__}/#{VERSION == "v410" ? "by_step" : "by_step40"}.tsv", chomp: true).flat_map { |l| l.split("\t", 3)[2].to_s.split.map { |w| w.split(":").first } }.uniq.reject { |x| ALLOC.key?(x) || REG.key?(x) }
  puts "of the answers of now: #{(t & fresh.keys).size} of #{t.size}: #{(t & fresh.keys).join(" ")}"
  puts "not: #{(t - fresh.keys).join(" ")}"
end
