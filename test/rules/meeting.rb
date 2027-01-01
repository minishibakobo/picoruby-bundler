require_relative "case"

Case.same("another name that PicoRuby gave to one of its methods still leads to it", <<~RUBY)
  five = ->(x) { x == 5 }
  p five === 5, five === 6
  case 5 when String, -> it { Integer === it && it < 9 } then p :taken end
  p Proc.new { |x| x }.===(7)
RUBY

Case.same("whether a constant is there is told as true and false", <<~RUBY)
  class Made; Inner = 1; end
  p Object.const_defined?(:Made), Object.const_defined?(:Lost), Made.const_defined?(:Inner), Made.const_defined?(:Made, false), Object.const_defined?("Made::Inner")
RUBY

Case.same("what CRuby sets at start to be loaded later is there", <<~RUBY)
  p Object.constants.filter_map { |name| [name, Object.autoload?(name)] if Object.autoload?(name) }.sort
RUBY

Case.try("a RubyGem that was built for CRuby is not one for PicoRuby, and those built for it are found") do |joined, name|
  Case.expect(["[false, true]\n[]\n", 0], joined.run(<<~RUBY))
    p [RUBY_PLATFORM, "ruby"].map { |one| Gem::Platform.match_gem?(Gem::Platform.new(one), "#{name}") }
    p Gem::Specification.select { |one| one.extensions.any? && !one.default_gem? && !File.exist?(one.gem_build_complete_path) }.map(&:name)
  RUBY
end

Case.same("a number that one side keeps in the word and the other in an object is the same on both", <<~RUBY, <<~C)
  given = [Float::INFINITY, -Float::INFINITY, -0.0, 0.0, Float::NAN, Float::MAX, Float::MIN, 5e-324, 1.5e-154, 1e200, 1.7272337110188893e-77, 2.0**-256, 2.0**257]
  given.each { |one| p [one, -one, NAME(one), one.infinite?, one.nan?, [one].pack("G").unpack1("H*"), { one => 1 }[one], one.eql?(NAME(one))] }
  p NAME(nil), NAME(nil), [1.0, Float::INFINITY].sum, [Float::INFINITY].include?(NAME(nil))
  p [2**61, 2**62 - 1, 2**62, 2**63, -2**62, -2**62 - 1, 2**64].map { |one| [one, NAME(one), one == NAME(one)] }
RUBY
  #include <ruby.h>
  #include <math.h>
  static VALUE kept;
  static VALUE NAME(VALUE self, VALUE one) {
    if (NIL_P(one)) return kept;
    return RB_FLOAT_TYPE_P(one) ? rb_float_new(RFLOAT_VALUE(one)) : rb_funcall(one, '+', 1, INT2FIX(0));
  }
  void Init_NAME(void) { rb_gc_register_address(&kept); kept = rb_float_new(HUGE_VAL); rb_define_global_function("NAME", NAME, 1); }
C

Case.same("a number whose word looks like the place of a value of CRuby or of the stack is that number", <<~RUBY)
  near = File.read("/proc/self/maps").lines.filter_map { |line| line[/\\A\\h+/].to_i(16) / 2 if line.include?("[stack]") }.first
  given = (30..62).flat_map { |bits| [2**bits - 1, 2**bits, 2**bits + 32, -2**bits] } + (0..100).map { |step| near + step * 1000 }
  p given.map { |one| [one.bit_length - one.to_s(2).delete("-").size, [one].pack("q").unpack1("q") == one, format("%d", one) == one.to_s, one.dup.equal?(one), one.fdiv(1) == one.to_f] }.uniq
RUBY

Case.try("a frame of PicoRuby has no instruction sequence of CRuby, and that is told as for a frame of C") do |joined, name|
  Case.expect(["nil\n", 0], joined.run(<<~RUBY))
    def #{name} = caller_locations(0).first
    p #{name}.syntax_tree
  RUBY
end

Case.same("an object of a class that CRuby owns has an id of its own that stays", <<~RUBY)
  one = Struct.new(:a).new([1])
  id = one.object_id
  one.instance_variable_set(:@more, 2)
  p one.object_id == id, one.dup.object_id == id, one.clone.object_id == id, one.dup.instance_variables, one.clone.instance_variable_get(:@more), ObjectSpace.respond_to?(:_id2ref)
  p one.frozen?, one.freeze.object_id == id, Struct.new(:a).new(1).freeze.object_id.class
RUBY

Case.same("an empty String has a place also when it is a copy", <<~RUBY)
  one = "".clone
  p one, one.size, "".dup.clone.length, File.read("/dev/null").clone, (one << "a")
RUBY

Case.same("a String whose content was given back has a content of its own again", <<~RUBY)
  one, other = "foo" * 100, "bar" * 100
  one.replace(other)
  one.setbyte(0, 65)
  p one[0, 4], other[0, 4]
RUBY

Case.same("an error that C makes tells what C wrote into it, and one of Ruby what Ruby gave", <<~RUBY)
  [-> { Struct.new(:a).new(1)[:b] }, -> { Class.new.send(:remove_const, :a) }, -> { raise NameError.new("text", :name) }, -> { raise "plain" }].each do |one|
    one.call
  rescue => error
    p error.class, error.message, (error.name if error.respond_to?(:name))
  end
RUBY

Case.same("a thread that waits for a pipe reads what another thread writes", <<~RUBY)
  from, into = IO.pipe
  reads = Thread.new { [from.gets(2), from.gets, from.readpartial(9), from.gets] }
  writes = Thread.new { ["one\\n", "two"].each { |text| (sleep 0.05; into.write(text)) }; into.close }
  [writes, reads].each(&:join)
  p reads.value
RUBY

Case.same("a fiber made in Ruby stops and goes on inside a method in C, and ends with what it gives", <<~RUBY)
  held = Fiber.new { [1, 2].map { |one| Fiber.yield(one) * 2 } }
  p held.resume, held.resume(5), held.alive?, held.resume(6), held.alive?
  outer = Fiber.new { inner = Fiber.new { [3].each { |one| Fiber.yield(one) }; :inner }; [inner.resume, Fiber.yield(:outer), inner.resume] }
  p outer.resume, outer.resume(9)
  p (1..2000).sum { |one| Fiber.new { [one].each { |held| Fiber.yield(held) } }.resume }
  again = Fiber.new { again.resume }
  begin
    again.resume
  rescue FiberError => error
    p error.class
  end
RUBY

Case.same("a thread lets another one run, and waits when C has it wait", <<~RUBY)
  told = false
  held = Thread.new { told = true; sleep }
  Thread.pass until told
  Thread.pass until held.stop?
  begun = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  p IO.select(nil, nil, nil, 0.2), Process.clock_gettime(Process::CLOCK_MONOTONIC) - begun > 0.1
  held.wakeup
  p held.join(5).equal?(held), Thread.new { IO.select(nil, nil, nil, 0.1) }.value
RUBY

Case.same("a wait for a time that C asks for lasts that long, and another thread can end it", <<~RUBY)
  begun = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  p IO.select(nil, nil, nil, 0.1), Process.clock_gettime(Process::CLOCK_MONOTONIC) - begun > 0.09
  held = Thread.new { IO.select(nil, nil, nil, 60) ; :woken }
  Thread.pass until held.stop?
  held.report_on_exception = false
  held.raise(ArgumentError, "told")
  told = (held.join rescue \$!.message)
  p told, Process.clock_gettime(Process::CLOCK_MONOTONIC) - begun < 30
RUBY

Case.same("a wait without an end that C asks for ends when another thread wakes it", <<~RUBY, <<~C)
  held = Thread.new { NAME_rest; :woken }
  Thread.pass until held.stop?
  p held.status, held.wakeup.equal?(held), held.value
RUBY
  #include "ruby.h"
  static VALUE rest(VALUE self) { rb_thread_sleep_forever(); return Qnil; }
  void Init_NAME(void) { rb_define_global_function("NAME_rest", rest, 0); }
C

Case.same("a fiber begins with the keywords that it is given, later ones are a Hash, and one that stopped is not entered from aside", <<~RUBY, <<~C)
  one = Fiber.new { |*list, **words| p [list, words]; p(Fiber.yield(1, x: 2)); 3 }
  p one.resume(1, y: 2), (one.transfer rescue \$!.class), one.resume(5, z: 6)
  p Fiber.new { |a, k: 0| [a, k] }.resume(1, k: 9), Fiber.new { |a| a }.resume(k: 1), Fiber.new { |*a, **k| [a, k] }.resume({k: 1})
  p Fiber.new { |*a, **k| [a, k] }.resume(*(1..20), k: 1), Fiber.new { |*a, **k| [a, k] }.resume(**{}), (Fiber.new { |a, k:| a }.resume(1) rescue \$!.class)
  p NAME_begin(Fiber.new { |*a, **k| [a, k] }, 1), NAME_begin(Fiber.new { |*a, **k| [a, k] }, 0)
RUBY
  #include "ruby.h"
  static VALUE begin(VALUE self, VALUE fiber, VALUE words)
  {
      VALUE given[2];
      given[0] = INT2FIX(7);
      given[1] = rb_hash_new();
      rb_hash_aset(given[1], ID2SYM(rb_intern("k")), INT2FIX(8));
      return rb_fiber_resume_kw(fiber, 2, given, NUM2INT(words));
  }
  void Init_NAME(void) { rb_define_global_function("NAME_begin", begin, 2); }
C

Case.same("a wait is never shorter than it was asked to be", <<~RUBY)
  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  p [0.0001, 0.0015, 0.005, 0.0101, 0.0139].reject { |time| Array.new(30) { begun = clock.call; IO.select(nil, nil, nil, time); clock.call - begun }.min >= time }
  p [0.0001, 0.005, 0.0139].reject { |time| Array.new(30) { begun = clock.call; sleep(time); clock.call - begun }.min >= time }
RUBY

Case.same("a program waits after its end as before it, and other threads go on meanwhile", <<~RUBY)
  held = []
  at_exit do
    begun = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    sleep(0.1)
    IO.select(nil, nil, nil, 0.05)
    p Process.clock_gettime(Process::CLOCK_MONOTONIC) - begun >= 0.15
    Thread.new { 3.times { |time| sleep(0.01); held << time } }
    long = Thread.new { sleep(30); held << :late }
    sleep(0.3)
    p held
    told = false
    Thread.new { told = true }
    Thread.pass until told
    p Thread.new { IO.select(nil, nil, nil, 0.05); 5 }.value, long.alive?
  end
  puts "main"
RUBY

Case.same("what runs at the end of a program is the main thread as before, whatever other threads wait for", <<~RUBY)
  require "timeout"
  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  took = ->(least, most, &body) { begun = clock.call; held = begin body.call rescue $!.class end; [held, (least..most).cover?(clock.call - begun)] }
  main = Thread.current
  at_exit { puts "last" }
  $stderr = File.open(File::NULL, "w")
  at_exit do
    p $!.class, Thread.current == main, Thread.main == main
    2.times { Thread.new { IO.select(nil, nil, nil, 20) } }
    p took.call(0.2, 2) { sleep(0.2); 1 }
    p took.call(0.1, 2) { Thread.new { sleep(0.1); 2 }.value }
    p took.call(0.1, 2) { Thread.new { sleep(0.1); main.raise(IOError) }; sleep(20) }
    p took.call(0.1, 2) { Thread.new { sleep(0.1); main.wakeup }; sleep; 3 }
    p took.call(0.1, 2) { Thread.new { sleep(0.1); main.wakeup }; sleep(20); 4 }
    p took.call(0.1, 2) { Timeout.timeout(0.1) { sleep(20) } }
    p took.call(0.1, 2) { Timeout.timeout(0.1) { Queue.new.pop } }
    at_exit { puts "one more" }
    exit(7)
  end
  raise ArgumentError, "NAME"
RUBY

Case.same("a thread that waits for a time is woken before it", <<~RUBY)
  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  main = Thread.current
  begun = clock.call
  Thread.new { sleep(0.1); main.wakeup }
  sleep(20)
  one = Thread.new { sleep(20); 5 }
  sleep(0.1)
  p one.status, one.wakeup.equal?(one), one.value
  lock, told = Mutex.new, ConditionVariable.new
  p lock.synchronize { Thread.new { sleep(0.05); lock.synchronize { told.signal } }; told.wait(lock, 20); 6 }
  p clock.call - begun < 5
RUBY

Case.same("a signal that is handled during a wait waits as long as it asks for itself", <<~RUBY)
  clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  waited = nil
  trap(:USR1) { begun = clock.call; sleep(0.5); waited = clock.call - begun }
  busy = true
  Thread.new { Thread.pass while busy }
  Thread.new { sleep(0.1); Process.kill(:USR1, Process.pid) }
  sleep(0.2)
  sleep(0.05) until waited
  busy = false
  p waited >= 0.5
RUBY
