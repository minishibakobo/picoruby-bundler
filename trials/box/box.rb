# box.rb : the side of PicoRuby. It makes the classes and the methods that the other side tells.
require "wire"
class Box < Wire
  def self.open(ruby, world) = new(*[IO.popen([ruby, "--disable-gems", world], "r+")] * 2).start
  def start = (@shared = {}; @shared = ask("shared").to_h { |n| [n, 1] }; self)
  def load(path)
    list = ask("load", path)
    list.each { |one| make(*one.first(4)) if one[1] != 0 }
    list.each { |one| fill(*one) }
    list.size
  end
  def make(path, kind, up, _ins)
    *outer, name = path.split("::"); at = outer.empty? ? Object : find(outer.join("::"))
    at.__send__(:remove_const, name) if at.const_defined?(name, false)
    m = kind == 1 ? Class.new((Class.new(find(up)).allocate && find(up) rescue Object)) : Module.new
    at.const_set(name, m); @mirrored[path] = m
  end
  def fill(path, _kind, _up, ins, pub, pro, pri, singles, without, constants)
    m = find(path); wire = self
    ins.reverse_each { |n| m.include(find(n)) if (find(n) rescue nil) }
    [pub, pro, pri].each_with_index do |names, i|
      names.each { |n| m.define_method(n) { |*a, **o, &b| wire.call(self, n, a, o, b) }; m.__send__(%i[public protected private][i], n) }
    end
    singles.each { |n| m.define_singleton_method(n) { |*a, **o, &b| wire.call(self, n, a, o, b) } }
    without.each { |n| m.define_singleton_method(n) { |*_| raise NoMethodError, "undefined method '#{n}' for class #{path}" } }
    constants.each { |n| v = ask("constant", path, n); m.__send__(:remove_const, n) if m.const_defined?(n, false); m.const_set(n, v) }
  end
end
