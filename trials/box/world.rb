# world.rb : the side of CRuby. It loads extensions and tells what was added by comparing before and after.
require "set"
require_relative "wire"
class World < Wire
  def special(what, *a) = __send__("do_#{what}", *a)
  def do_make(path) = keep(find(path).allocate)
  def do_shared = (@shared = ObjectSpace.each_object(Module).filter_map(&:name).reject { |n| n.start_with?("Wire", "World", "#<") }.to_h { |n| [n, 1] }).keys
  def look
    ObjectSpace.each_object(Module).reject(&:singleton_class?).select(&:name).to_h do |m|
      [m, [%i[public protected private].to_h { |v| [v, m.__send__("#{v}_instance_methods", false)] }, m.singleton_methods(false) | m.singleton_class.private_instance_methods(false), m.constants(false), m.ancestors]]
    end
  end
  def do_load(path)
    before = look; globals = global_variables
    require path
    after = look
    after.keys.sort_by { |m| [m.name.count(":"), m.ancestors.size] }.filter_map do |m|
      kinds, singles, constants, ups = after[m]; was = before[m]
      old = was || [{ public: [], protected: [], private: [] }, [], [], m.is_a?(Class) ? m.superclass.ancestors : []]
      added = kinds.to_h { |v, l| [v, l - old[0][v]] }
      plain = (constants - old[2]).reject { |c| m.autoload?(c) || m.const_get(c).is_a?(Module) && m.const_get(c).name == [m == Object ? nil : m.name, c].compact.join("::") }
      next if was && added.values.all?(&:empty?) && (singles - old[1]).empty? && plain.empty?
      unless was then @mirrored[m.name] = m; ask_back(m) end
      [m.name, was ? 0 : m.is_a?(Class) ? 1 : 2, (m.superclass&.name if m.is_a?(Class)), (ups - old[3] - [m]).filter_map(&:name), added[:public], added[:protected], added[:private], singles - old[1],
        m.is_a?(Class) && !was ? %i[new allocate].reject { |n| m.respond_to?(n) } : [], plain]
    end
  end
  def do_count = @kept.size
  def do_constant(path, name) = find(path).const_get(name)
  def ask_back(m)
    wire = self
    m.define_method(:method_missing) { |name, *a, **o, &b| (id = wire.id_of(self)) ? wire.call(self, name, a, o, b) : super(name, *a, **o, &b) } unless m.method_defined?(:method_missing, false)
  end
  def id_of(object) = @ids[object]
  def put(v, o) = v.is_a?(Module) || !@mirrored.key?(v.class.ancestors.find { |k| @mirrored.key?(k.name) }&.name) ? super : ((id = far(v)) ? number(o, "p", id) : (number(o, "o", keep(v)); super(v.class, o); super(v.frozen?, o)))
  def run = (while (kind = bytes(1)); turn(kind); end)
end
given, told = $stdin.dup.binmode, $stdout.dup.binmode
$stdout.reopen($stderr)
World.new(given, told).run
