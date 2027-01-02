# declared.rb <facts.bin> : only what CRuby declares. Nothing here names a class, a method or a function of CRuby but the door words of the public API (define / alloc)
Fact = Struct.new(:name, :object, :origin, :static, :type, :list, :calls, :members, :refs, keyword_init: true)
by, machine, public = Marshal.load(File.binread(ARGV[0]))
F = {}; by.each { |object, list| list.each { |name, h| h[:origin] = h[:origin].to_s; own = !h[:origin].to_s.end_with?(".h"); F[name] ||= Fact.new(name: name, **h); F[name] = Fact.new(name: name, **h) if own } }
VM = F.values.select { |f| machine.include?(f.object) && !f.origin.end_with?(".h") }.to_h { |f| [f.name, true] }
PUBLIC = public.to_h { |name| [name, true] }
# registrations: a public function whose own declaration has a parameter that is a pointer to a function, called with a class, a text and a function
REG = Hash.new { |h, k| h[k] = [] }; ALLOC = Hash.new { |h, k| h[k] = [] }
F.each_value { |f| f.calls.each { |callee, args, _|
  names = Array(callee[1]); next unless %i[function choice].include?(callee[0]) && (word = names.find { |n| n.match?(/\Arb_define/) })
  fn = args.find { |a| a[0] == :function }; home = args.find { |a| a[0] == :name || a[0] == :own }; text = args.find { |a| a[0] == :text }
  next unless fn
  if text then REG[fn[1]] << [home&.last, text[1].delete('"'), word[/\Arb_define_(?:[a-z]+_)*?(?:method(?:_id)?|function|attr)/] || word] elsif args.size == 2 then ALLOC[fn[1]] << home&.last else REG[fn[1]] << [home&.last, args[1]&.last, word] end } }
if $0 == __FILE__
  puts "functions #{F.size}, of the VM #{VM.size}, registered #{REG.size}, allocators #{ALLOC.size}, public #{PUBLIC.size}, public and registered #{(PUBLIC.keys & REG.keys).size}"
  targets = File.readlines("#{ARGV[1]}", chomp: true).flat_map { |l| l.split("\t", 3)[2].to_s.split.map { |w| w.split(":").first } }.uniq
  puts "answers #{targets.size}"
  kind = ->(t) { f = F[t]; f.nil? ? :not_read : REG.key?(t) ? :registered : ALLOC.key?(t) ? :allocator_registered : PUBLIC[t] ? :public_only : f.origin.include?("/include/") ? :header_inline : f.static ? :static : :internal }
  targets.group_by(&kind).each { |k, v| puts "#{k} #{v.size}: #{v.join(" ")}" }
end
