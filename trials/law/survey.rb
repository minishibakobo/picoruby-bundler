# survey.rb <version> : how the bodies of methods stand to what they call
require_relative "flow"; v = ARGV[0]; ARGV.replace(["#{__dir__}/#{v}/facts.bin", "/dev/null"]); load "#{__dir__}/declared.rb"
own = Flow.all("#{__dir__}/#{v}"); IR = {}; own.each { |f| IR[f.name] = f if !IR[f.name] || !f.internal }
File.binwrite("#{__dir__}/#{v}/ir.bin", Marshal.dump(IR))
VAL = ->(t) { t.to_s.gsub(/\bconst\b/, "").strip == "VALUE" }
back = ->(name) { F[name]&.type&.[](/\A(.*?)\s*\(/, 1) }
box = ->(name) { f = F[name] and VAL[back[name]] && f.list.any? && f.list.none? { |_, t| VAL[t] || t.include?("*") } }
tally = Hash.new(0); cores = Hash.new { |h, k| h[k] = [] }; show = Hash.new { |h, k| h[k] = [] }
REG.each_key do |m|
  fn = IR[m] or (tally["no body"] += 1; next)
  home = {}; fn.steps.each { |s| home[s.out] = s if s.out }
  ret = fn.steps.select { |s| s.op == "ret" }.flat_map(&:args).select { |a| a.start_with?("%") }
  seen = {}; queue = ret.dup; feeds = []
  while (x = queue.pop)
    next if seen[x]; seen[x] = 1; s = home[x] or next
    if s.op == "call" && !box[s.callee] then feeds << s else queue.concat(s.args.select { |a| a.start_with?("%") }) end
  end
  calls = fn.steps.select { |s| s.op == "call" && !box[s.callee] }
  content = fn.steps.any? { |s| %w[load store].include?(s.op) && s.args.any? { |a| home[a]&.op == "inttoptr" || home[a]&.op == "getelementptr" } }
  kind = if content then "reads content itself"
    elsif calls.empty? then "no call"
    elsif calls.size == 1 && feeds.size == 1 then "one call, its result converted"
    elsif calls.size == 1 then "one call, the result not used"
    elsif feeds.size == 1 && calls.select { |c| c != feeds[0] }.all? { |c| c.out.nil? } then "checks without a result, then one call"
    elsif feeds.size == 1 then "one call gives the result, others with results"
    elsif feeds.empty? then "result is of no call"
    else "several calls give the result" end
  tally[kind] += 1; show[kind] << m; cores[feeds[0].callee] << m if feeds.size == 1 && kind != "reads content itself"
end
tally.sort_by { |_, n| -n }.each { |k, n| puts "#{n}\t#{k}\t#{show[k].each_slice([show[k].size / 5, 1].max).map(&:first).first(5).join(" ")}" }
inner = cores.keys.reject { |c| REG.key?(c) }; puts "functions that give the result of a method: #{cores.size}, of them not registered #{inner.size}"
t = File.readlines("#{__dir__}/#{v == "v410" ? "by_step" : "by_step40"}.tsv", chomp: true).flat_map { |l| l.split("\t", 3)[2].to_s.split.map { |w| w.split(":").first } }.uniq.reject { |x| ALLOC.key?(x) || REG.key?(x) }
puts "answers that are such a function: #{(t & inner).size} of #{t.size}: #{(t & inner).map { |x| "#{x}<-#{cores[x].first(2).join("/")}" }.join(" ")}"
