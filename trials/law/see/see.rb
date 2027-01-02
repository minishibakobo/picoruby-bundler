# see.rb <functions.tsv> : calls each C function and each method on the same values, in the CRuby that runs this
# line: name <tab> address <tab> type returned <tab> type|type|...
require "#{ENV["SEE"]}/see.so"
GC.disable
$stdout.sync = true
SEEDS = ["nil", "true", "0", "1", "-1", "7", "2**70", "1.5", "2r", "2i", ":a", "\"\"", "\"a\"", "\"ab\u00e9\"", "[]", "[1, 2, 3]", "[[1, 2], [:a, 4]]", "{}", "{1 => 2, :a => 4}", "{\"a\" => 1}", "{\"a\" => 1}.freeze", "(1..3)", "(1...3)", "(\"a\"..\"c\")", "/a/", "/a/mix", "proc { |a, b| }", "lambda { |a, b = 1| }", "proc { |*a| }", "lambda { |a| a }", "self", "self.class", "method(:puts)"]
HOME = {}
PRINT = {}
def print_of(v)
  return "undef!" if v == :undef!
  text = begin; v.inspect.gsub(/0x\h+/, ""); rescue Exception; "?"; end
  dump = begin; Marshal.dump(v).hash; rescue Exception; 0; end
  [v.class.to_s.gsub(/0x\h+/, ""), text[0, 200], dump, (v.frozen? rescue 0)].hash
end
def pool
  @pool ||= begin
    list = SEEDS.dup
    # what a class makes of the seeds, and what a method without arguments gives: no class is named
    ObjectSpace.each_object(Class).select(&:name).reject(&:singleton_class?).sort_by(&:name).each do |k|
      next if k <= Exception
      (["#{k}.new"] + SEEDS.map { |s| "#{k}.new(#{s})" } + ["#{k}.new(5)"]).each { |t| list << t }
    end
    zero = SEEDS.flat_map { |s| v = eval(s); v.public_methods(false).sort.select { |m| v.method(m).arity.between?(-1, 0) }.map { |m| "(#{s}).public_send(#{m.inspect})" } rescue [] }
    list += zero
    told = guarded(list, 1) { |t| v = (made(t) rescue :no); v == :no || (v.nil? && t != "nil") ? nil : [print_of(v), v.class.to_s, print_of(made(t))] }
    per = Hash.new(0); seen = {}
    list.each_index.select do |i|
      key, home, again = told[i]
      next false if key.nil? || key != again || seen[key] || per[home] >= 6
      seen[key] = 1; per[home] += 1; true
    end.map { |i| HOME[list[i]] = told[i][1]; PRINT[list[i]] = told[i][0]; list[i] }
  end
end
def tried
  r = nil; t = Thread.new { Thread.current.report_on_exception = false; r = begin; yield; rescue Exception; nil; end }; t.join(0.3) || t.kill; r
end
SCALARS = { "VALUE" => :value, "_Bool" => :bool, "bool" => :bool, "int" => :int, "unsigned int" => :int, "long" => :long, "unsigned long" => :long, "size_t" => :long, "ID" => :id, "void" => :none, "st_data_t" => :value, "const VALUE" => :value }
def kind(type)
  type = type.strip.sub(/\A(const|register) /, "").sub(/\Aenum \w+\z/, "int")
  SCALARS[type] || ((inner = type[/\A(.*?)\s*\*\z/, 1]) && !type.include?("const") && SCALARS[inner.strip] && inner.strip != "void" ? [:out, SCALARS[inner.strip]] : nil)
end
NUMBERS = { bool: %w[0 1], int: %w[0 1 2], long: %w[0 1 2], id: %w[:a :to_s :size] }
MADE = {}
def made(t) = (MADE[t] ||= eval("-> { #{t} }", TOPLEVEL_BINDING)).call
def tuples(kinds, pool)
  few = pool.each_slice([pool.size / 24, 1].max).map(&:first).first(24) | SEEDS.first(20)
  first = true
  lists = kinds.map { |k| k.is_a?(Array) ? [nil] : k == :value ? (first ? (first = false; pool) : few) : NUMBERS.fetch(k) }
  lists.empty? ? [[]] : lists.first.product(*lists.drop(1))
end
def shown(word, kind)
  case kind
  when :value then print_of(See.value(word))
  when :bool then word & 0xff != 0
  when :int then [word & 0xffffffff].pack("L").unpack1("l")
  when :long then [word].pack("Q").unpack1("q")
  when :id then word
  else nil
  end
end
def guarded(items, patience, dead = nil)
  # each item is done in a child; a child that dies loses only the item it was at
  done = {}; at = 0
  while at < items.size
    read, write = IO.pipe.map { |io| IO.for_fd(io.fcntl(0, 100)).tap { io.close } }
    write.sync = true
    pid = fork do
      read.close; $stdout.reopen("/dev/null"); $stderr.reopen("/dev/null"); $stdin.reopen("/dev/null")
      See.quiet
      (at...items.size).each { |i| next if dead && dead[items[i].first] > 2; r = yield(items[i]); write.write([Marshal.dump([i, r])].pack("m0") + "\n") }
      write.close; exit!(0)
    end
    write.close; last = at - 1
    while IO.select([read], nil, nil, patience) && (line = read.gets) && line.end_with?("\n"); i, r = (Marshal.load(line.chomp.unpack1("m0")) rescue break); done[i] = r; last = i; end
    Process.kill(:KILL, pid) rescue nil; Process.wait(pid); read.close
    at = last + 1
    at += 1 while dead && at < items.size && dead[items[at].first] > 2
    dead[items[at].first] += 1 if dead && at < items.size
    at += 1
  end
  done
end
def ask_function(place, back, kinds, tuple)
  values = tuple.each_with_index.map { |t, i| kinds[i].is_a?(Array) ? nil : made(t) }
  words = values.each_with_index.map { |v, i| case kinds[i] when :value then See.word(v) when :id then See.id(v) when Array then 0 else v & 0xffffffffffffffff end }
  told = See.call(place, words, kinds.map { |k| k.is_a?(Array) })
  return [:raised, told.name] if told.is_a?(Class)
  outs = kinds.grep(Array).each_with_index.map { |(_, k), i| told[i + 1] && shown(told[i + 1], k) }
  same = back == :value ? values.index { |v| !v.nil? && !v.is_a?(Integer) && !v.is_a?(Symbol) && v != true && v != false && See.word(v) == told[0] } : nil
  [:told, shown(told[0], back), outs, values.each_with_index.map { |v, i| kinds[i] == :value ? print_of(v) : 0 }, same]
end
def ask_method(name, at, kinds, tuple)
  values = tuple.each_with_index.map { |t, i| kinds[i].is_a?(Array) ? nil : made(t) }
  rest = values.each_index.reject { |i| i == at || kinds[i].is_a?(Array) }.map { |i| kinds[i] == :bool ? values[i] != 0 : values[i] }
  r = begin; at ? values[at].public_send(name, *rest) : name.new(*rest); rescue Exception => e; return [:raised, e.class.name]; end
  [:told, [print_of(r), r == true || (r ? true : false), r.is_a?(Integer) ? r : nil, r == true || r == false || r.nil?], values.each_with_index.map { |v, i| kinds[i] == :value ? print_of(v) : 0 }, values.index { |v| !v.nil? && !v.is_a?(Integer) && !v.is_a?(Symbol) && v != true && v != false && v.equal?(r) }]
end
def fits(mine, back, method)
  text, truth, number, logic = method
  case back
  when :value then mine == text
  when :bool then mine == truth
  when :int, :long then number ? mine == number : logic && (mine != 0) == truth
  when :none then true
  else false
  end
end
def link(name, place, back, kinds, pool)
  items = tuples(kinds, pool); dead = Hash.new(0)
  told = guarded(items, 2, dead) { |t| ask_function(place, back, kinds, t) }
  spot = kinds.index(:value)
  told.group_by { |i, _| spot && HOME[items[i][spot].to_s] }.filter_map { |home, part| one = compare(items, told, part.to_h, back, kinds); [home, *one] if one.size > 2 }
end
def compare(items, told, part, back, kinds)
  good = part.select { |_, r| r[0] == :told }; raised = part.select { |_, r| r[0] == :raised }
  before = {}
  return [] if good.size < 3
  outs = kinds.grep(Array).map(&:last)
  same = good.values.map { |r| r[4] }.uniq
  given = back == :value && same.size == 1 && same.first
  wants = []; wants << [:back, back] if back != :none && !given; outs.each_with_index { |k, i| wants << [i, k] }; wants << [:back, :none] if wants.empty?
  # candidates: public methods of what stands at each place, tried on few items first
  keys = (good.keys.each_slice([good.size / 12, 1].max).map(&:first) + good.keys.group_by { |i| good[i][1] }.values.map(&:first).first(10)).uniq
  spots = kinds.each_index.select { |i| kinds[i] == :value }
  names = spots.flat_map { |s| keys.map { |i| (made(items[i][s]).class rescue nil) }.compact.uniq.flat_map { |c| c.public_instance_methods.sort }.tally.map { |m, _| [m, s] } }
  names += ObjectSpace.each_object(Class).select(&:name).reject(&:singleton_class?).sort_by(&:name).map { |k| [k, nil] }
  names = names.uniq
  found = wants.to_h { |w, k| [w, []] }
  names -= SLOW.keys
  tried = guarded(names, 0.5) do |(m, s)|
    ok = wants.to_h { |w, _| [w, true] }
    [keys, good.keys + raised.keys.first(200)].each do |list|
      list.each do |i|
        mine = told[i]; other = ask_method(m, s, kinds, items[i])
        if mine[0] == :raised then ok.clear if other[0] != :raised; next(ok.empty? ? break : nil) end
        break ok.clear if other[0] == :raised || other[2] != mine[3]
        wants.each { |w, k| v = w == :back ? mine[1] : mine[2][w]; next if w != :back && v.nil?; ok.delete(w) unless fits(v, k, other[1]) && (w != :back || k != :value || mine[4] == other[3]) }
        break if ok.empty?
      end
      break if ok.empty?
    end
    ok.keys
  end
  names.each_index { |i| SLOW[names[i]] = 1 unless tried.key?(i) }
  tried.each { |i, oks| oks.each { |w| found[w] << names[i] } }
  plain = guarded(good.keys, 2) { |i| items[i].each_with_index.map { |t, n| kinds[n] == :value ? made(t) : 0 }.each_with_index.map { |v, n| kinds[n] == :value ? print_of(v) : 0 } }
  changed = good.keys.each_with_index.count { |i, at| plain[at] && plain[at] != good[i][3] }
  kinds_seen = wants.to_h { |w, k| [w, k == :none ? changed : good.values.map { |r| w == :back ? r[1] : r[2][w] }.compact.uniq.size] }
  found.each { |w, list| list.clear if kinds_seen[w] < (wants.to_h[w] == :none ? 1 : 2) }
  [good.size, raised.size, given ? [[:back, :same, given, ["argument #{given}"]]] + wants.map { |w, k| [w, k, kinds_seen[w], found[w].map { |m, s| s ? "#{m}@#{s}" : "#{m}.new" }] } : wants.map { |w, k| [w, k, kinds_seen[w], found[w].map { |m, s| s ? "#{m}@#{s}" : "#{m}.new" }] }]
end
SLOW = {}
def dead_by(_, _) = false
if $0 == __FILE__
  base = See.at("rb_define_method") - ENV["ZERO"].to_i(16)
  list = pool; list.each { |x| MADE[x] ||= eval("-> { #{x} }", TOPLEVEL_BINDING) }
  $stderr.puts "#{list.size} values in the pool"
  File.foreach(ARGV[0], chomp: true) do |line|
    clock = Process.clock_gettime(1)
    name, place, back, *kinds = line.split("\t", -1); k = kinds.reject(&:empty?).map { |t| kind(t) }; b = kind(back)
    puts [name, (b && k.all? && k.size <= 6 ? (link(name, base + place.to_i(16), b, k, list).then { |all| hit, miss = all.partition { |one| one[3].any? { |w| w[1] != :same && w[3].any? } }; [hit, miss.map(&:first)] }).inspect : "not observable: #{[back, *kinds].join(" | ")}"), (Process.clock_gettime(1) - clock).round(1)].join("\t")
  end
end
