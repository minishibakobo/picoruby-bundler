class Object; alias __plain_freeze freeze; end
# wire.rb : one file for both worlds. A value is copied, any other object goes as a number. No class, method or extension is named.
class Wire
  class Lost < Exception; end
  Gone = Class.new(Exception)
  FAR = :@__far
  attr_accessor :shared, :mirrored
  attr_reader :turns

  def initialize(input, output)
    @in, @out, @frame, @at = input, output, "".b, 0
    @kept, @ids, @next, @free = {}, {}.compare_by_identity, 0, []
    @near = ObjectSpace::WeakMap.new
    @far_classes, @standins, @raised = {}, {}.compare_by_identity, {}.compare_by_identity
    @mirrored, @turns, @sent, @got = {}, 0, {}, {}
  end

  def keep(object)
    id = @ids[object] ||= (@next += 1).tap { |one| @kept[one] = object; @sent[one] = 0 }
    @sent[id] += 1
    id
  end

  def far(object) = object.instance_variable_get(FAR)

  def put(v, o)
    case v
    when nil then o << "n"
    when true then o << "t"
    when false then o << "f"
    when Integer then text(o, "i", v.to_s)
    when Float then o << "d" << [v].pack("G")
    when Symbol then text(o, "y", v.to_s)
    when String then text(o, v.encoding.to_s == "ASCII-8BIT" ? "b" : "s", v)
    when Array then o << "a" << [v.size].pack("N"); v.each { |one| put(one, o) }
    when Hash then o << "h" << [v.size].pack("N"); v.each { |key, one| put(key, o); put(one, o) }
    when Rational then o << "r"; put(v.numerator, o); put(v.denominator, o)
    when Complex then o << "c"; put(v.real, o); put(v.imaginary, o)
    when Module then name(v, o)
    when Proc then (id = far(v)) ? number(o, "p", id) : (number(o, "q", keep(v)); o << [v.arity].pack("l>") << (v.lambda? ? "t" : "f"))
    else thing(v, o) end
    o
  end

  def text(o, mark, s) = o << mark << [s.bytesize].pack("N") << s.b
  def number(o, mark, id) = o << mark << [id].pack("N")

  def name(v, o)
    path = v.name
    return text(o, "m", path) if path && (@shared.key?(path) || @mirrored.key?(path))
    return number(o, "p", @standins[v]) if @standins[v]

    number(o, "k", keep(v)); put(path, o); put(v.is_a?(Class) ? v.superclass : nil, o)
  end

  def thing(v, o)
    id = far(v)
    return number(o, "p", id) if id
    if (k = v.class.ancestors.find { |one| one.is_a?(Class) && @mirrored[one.name] && !RUBY_ENGINE.eql?("ruby") })
      v.instance_variable_set(FAR, id = ask("make", k.name))
      mine(v, id)
      return number(o, "p", id)
    end
    if @shared.key?(v.class.name.to_s) && !v.is_a?(Exception) && (copy = (Marshal.dump(v) rescue nil))
      return text(number(o, "M", keep(v)), "M", copy)
    end
    number(o, "o", keep(v)); put(v.class, o); put(v.frozen?, o)
  end

  def get
    read
  rescue Lost then raise
  rescue StandardError
    @at = @frame.bytesize
    raise
  end

  def read
    case mark = bytes(1)
    when "n" then nil
    when "t" then true
    when "f" then false
    when "i" then take.to_i
    when "d" then bytes(8).unpack1("G")
    when "y" then take.force_encoding("UTF-8").to_sym
    when "b" then take
    when "s" then take.force_encoding("UTF-8")
    when "a" then Array.new(int) { get }
    when "h" then h = {}; int.times { key = get; h[key] = get }; h
    when "m" then find(take.force_encoding("UTF-8"))
    when "M" then id = int; bytes(1); copy = take; begin; (v = Marshal.load(copy)); @free << [id, 1]; v; rescue StandardError; known(id) { other }; end
    when "r" then Rational(get, get)
    when "c" then Complex(get, get)
    when "p" then @kept.fetch(int)
    when "q" then id, arity, strict = int, bytes(4).unpack1("l>"), bytes(1); closure(id, arity, strict == "t")
    when "k" then id, path, up = int, get, get; @far_classes[id] ||= standin(id, path, up)
    when "o" then id, k, hard = int, get, get; v = known(id) { k }; v.__plain_freeze if hard; v
    when nil then raise Lost, "the other side ended"
    else raise Lost, "not a mark: #{mark.inspect}" end
  end

  def other = @other ||= Class.new.tap { |k| forward(k); wire = self; (k.instance_methods - %i[method_missing respond_to_missing? object_id class is_a? kind_of? instance_of? equal? instance_variable_get instance_variable_set]).each { |n| next if n.to_s.start_with?("__"); k.define_method(n) { |*a, **o, &b| wire.call(self, n, a, o, b) } } }
  def bytes(n)
    if @at == @frame.bytesize
      size = @in.read(4) or return
      @frame = @in.read(size.unpack1("N")); @at = 0
    end
    part = @frame.byteslice(@at, n); @at += n
    part
  end
  def int = bytes(4).unpack1("N")
  def take = (n = int).zero? ? "".b : bytes(n)
  def find(path) = path.split("::").inject(Object) { |at, one| at.const_get(one) }

  def closure(id, arity, strict)
    wire = self
    made = strict ? lambda { |*a, &b| wire.call(Number.new(id), :call, a, {}, b) } : proc { |*a, &b| wire.call(Number.new(id), :call, a, {}, b) }
    made.instance_variable_set(FAR, id)
    made
  end
  Number = Struct.new(:id)

  def known(id)
    return stand(id, yield) unless (v = @near[id])

    @got[id][1] += 1
    v
  end

  def stand(id, k)
    v = k.allocate
    v.instance_variable_set(FAR, id)
    mine(v, id)
    v
  end

  def mine(v, id)
    @near[id] = v
    ObjectSpace.define_finalizer(v, self.class.freeing(@free, @got[id] = [id, 1]))
  end
  def self.freeing(free, count) = proc { free << count }

  def standin(id, path, up)
    k = up ? Class.new(up) : Module.new
    @standins[k] = id
    forward(k)
    k.define_singleton_method(:name) { path }
    k.define_singleton_method(:to_s) { path }
    k
  end

  # what this side does not have of an object of the other side is asked there
  def forward(k)
    wire = self
    k.define_method(:method_missing) { |name, *a, **o, &b| wire.far(self) ? wire.call(self, name, a, o, b) : super(name, *a, **o, &b) }
    k.define_method(:respond_to_missing?) { |name, all = false| wire.far(self) ? wire.call(self, :respond_to?, [name, all], {}, nil) : false }
  end

  def ask(what, *a) = send_out("x", what, a, {}, nil)
  def call(target, name, a, o, b) = send_out("c", target, name, a, o, b)

  def send_out(kind, *parts)
    @turns += 1
    block = parts.pop
    o = "".b
    @free.size.times { id, n = @free.shift; number(o, "-", id); o << [n].pack("N") }
    texts = kind == "c" ? parts[2].grep(String) : []
    was = texts.map(&:dup)
    body = "".b
    parts.each { |one| one.is_a?(Number) ? number(body, "p", one.id) : put(one, body) }
    o << kind << body << (block ? "t" : "f")
    write(o)
    answer(block, texts, was)
  end

  def write(o) = (@out.write([o.bytesize].pack("N") << o); @out.flush)

  def answer(block, texts = [], was = [])
    loop do
      case kind = bytes(1)
      when "=" then v = get; changed = get; changed.each { |i, s| texts[i].replace(s) unless texts[i].frozen? }; return v
      when "!" then raise(error(*Array.new(4) { get }))
      when "y" then serve { a = get; yielded(block, a) }
      when nil then raise Lost, "the other side ended"
      else turn(kind) end
    end
  end

  # a block that is left with break or throw ends the call on the other side first
  def yielded(block, a)
    done = false
    begin
      v = block.call(*a); done = true; v
    rescue Exception
      done = true; raise
    ensure
      unless done
        write("~")
        begin; answer(nil); rescue Lost; raise; rescue Exception; nil; end
      end
    end
  end

  def error(path, message, near, id)
    return @kept.fetch(id) if id

    k = begin; find(path); rescue NameError; nil; end
    k = StandardError unless k.is_a?(Class) && k <= Exception
    e = (k.new(message) rescue RuntimeError.new(message))
    e.instance_variable_set(FAR, near)
    e
  end

  def turn(kind)
    case kind
    when "-" then id, n = int, int; (@sent[id] -= n).zero? && (@ids.delete(@kept.delete(id)); @sent.delete(id))
    when "c" then target, name, a, o, b = get, get, get, get, bytes(1); act(target, name, a, o, b == "t")
    when "x" then what, a, _, _b = get, get, get, bytes(1); serve { special(what, *a) }
    else raise Lost, "not a turn: #{kind.inspect}" end
  end

  def act(target, name, a, o, block)
    texts = a.grep(String); was = texts.map(&:dup)
    wire = self
    given = block ? proc { |*one| wire.write("y".b << wire.put(one, "".b)); wire.back } : nil
    serve(texts, was) { o.empty? ? target.__send__(name, *a, &given) : target.__send__(name, *a, **o, &given) }
  end

  def back
    loop do
      case kind = bytes(1)
      when "=" then v = get; get; return v
      when "!" then raise(error(*Array.new(4) { get }))
      when "~" then raise Gone
      when nil then raise Lost, "the other side ended"
      else turn(kind) end
    end
  end

  def serve(texts = [], was = [])
    v = yield
    o = "=".b
    put(v, o); put(texts.each_index.select { |i| texts[i] != was[i] }.map { |i| [i, texts[i]] }, o)
    write(o)
  rescue Lost then raise
  rescue Exception => e
    o = "!".b
    k = e.class.ancestors.find { |one| one.is_a?(Class) && one.name && (@shared.key?(one.name) || @mirrored.key?(one.name)) } || StandardError
    [k.name, e.message.to_s, far(e) ? nil : keep(e), far(e)].each { |one| put(one, o) }
    write(o)
  end
end
