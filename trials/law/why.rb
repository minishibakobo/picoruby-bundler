# why.rb <version> : what keeps each answer of now outside law 1 and 2, told by the shape of its body and of its callers
require_relative "law2"; 
t = File.readlines("#{__dir__}/#{VERSION == "v410" ? "by_step" : "by_step40"}.tsv", chomp: true).flat_map { |l| a = l.split("\t", 3); a[2].to_s.split.map { |w| [w.split(":").first, a[0]] } }.uniq(&:first).reject { |x, _| ALLOC.key?(x) || REG.key?(x) }
got = File.readlines("#{VERSION}/law2.tsv").map { |l| l.split("\t")[0] }.to_set
ups = Hash.new { |h, k| h[k] = [] }; IR.each { |n, fn| fn.steps.each { |s| ups[s.callee] |= [n] if s.op == "call" } }
regs = REG.keys.to_set
t.reject { |x, _| got.include?(x) }.each do |x, step|
  fn = IR[x]; f = F[x]
  direct = ups[x].select { |u| regs.include?(u) }
  puts [x, step, "#{f&.type}"[0, 70], "callers #{ups[x].size}", "methods #{direct.size}", "takes fn" * (f&.type.to_s.include?("(*") || f&.list.to_a.any? { |_, ty| ty.to_s =~ /func|\(\*/ } ? 1 : 0), fn ? "steps #{fn.steps.size} calls #{fn.steps.count { |s| s.op == "call" }}" : "no body", "VM" * (VM[x] ? 1 : 0)].join(" | ")
end
