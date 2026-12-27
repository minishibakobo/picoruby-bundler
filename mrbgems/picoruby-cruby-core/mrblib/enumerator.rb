class EnumeratorSize
  RECEIVER = %i[
    each each_index each_pair each_key each_value reverse_each each_char each_entry
    map map! collect collect! flat_map collect_concat filter_map
    select select! filter filter! find_all reject reject! keep_if delete_if partition group_by chunk
    sort_by sort_by! min_by max_by minmax_by
    transform_keys transform_keys! transform_values transform_values!
  ].to_h { [it, true] }.freeze
  CORE = [Array, Hash, Range, Struct, String, Integer, Float, Enumerable, Enumerator, Kernel, Kernel.singleton_class].freeze

  def self.of(receiver, method, args)
    new(receiver, args).of(method) if CORE.include?(receiver.method(method).owner)
  end

  def initialize(receiver, args)
    @receiver = receiver
    @args = args
  end

  def of(method)
    return size if RECEIVER[method] && @args.empty?
    case method
    when :each_with_index, :with_index, :each_with_object, :with_object then size
    when :each_slice then finite { (it + count - 1) / count }
    when :each_cons then finite { [it - count + 1, 0].max }
    when :cycle then cycle
    when :each_byte then @receiver.bytesize
    when :times then [@receiver, 0].max
    when :upto then @receiver.is_a?(String) ? nil : interval(@args[0], 1)
    when :downto then interval(@args[0], -1)
    when :step then @args[0].nil? ? Float::INFINITY : interval(@args[0], @args[1] || 1)
    when :then, :yield_self then 1
    when :loop then Float::INFINITY
    end
  end

  private

  def size = @receiver.respond_to?(:size) ? @receiver.size : nil

  def count = CRubyCoreConvert.integer(@args[0])

  def finite
    total = size
    total.nil? || total == Float::INFINITY ? total : yield(total)
  end

  def cycle
    total = size
    return total if total.nil? || total == 0
    @args[0].nil? ? Float::INFINITY : total * [count, 0].max
  end

  def interval(limit, step)
    unless limit.is_a?(Numeric)
      detail = limit.nil? || limit == true || limit == false || limit.is_a?(Symbol) ? limit.inspect : limit.class
      raise ArgumentError, "comparison of #{@receiver.class} with #{detail} failed: coercion was not possible"
    end
    return Float::INFINITY if step == 0
    return float_interval(@receiver.to_f, limit.to_f, step.to_f) if [@receiver, limit, step].any?(Float)
    [((limit - @receiver) / step).floor + 1, 0].max
  end

  def float_interval(from, limit, step)
    return (step > 0 ? from <= limit : from >= limit) ? 1 : 0 if step.infinite?
    steps = (limit - from) / step
    return 0 if steps < 0
    return steps if steps.infinite?
    error = (from.abs + limit.abs + (limit - from).abs) / step.abs * Float::EPSILON
    steps = (steps + [error, 0.5].min).floor
    last = (steps + 1) * step + from
    steps += 1 if from < limit && last <= limit || from > limit && last >= limit
    steps + 1
  end
end

module Kernel
  def to_enum(method = :each, *args, **options, &size)
    enumerator = Enumerator.allocate
    enumerator.__send__(:__initialize_without_size, self, method, *args, **options)
    enumerator.__size = size
    enumerator
  end
  alias enum_for to_enum
end

class Enumerator
  alias __initialize_without_size initialize
  attr_writer :__size

  def initialize(*sizes, &block)
    raise ArgumentError, "tried to create Proc object without a block" unless block
    raise ArgumentError, "wrong number of arguments (given #{sizes.size}, expected 0..1)" if sizes.size > 1
    __initialize_without_size(&block)
    @__size = sizes[0]
  end

  def size
    return if Generator === @obj && !@args.empty?
    return EnumeratorSize.of(@obj, @meth, @args) if @__size.nil?
    @__size.respond_to?(:call) ? @__size.call(*@args) : @__size
  end

  alias __call_with_block __enumerator_block_call

  def __enumerator_block_call(&block)
    return __call_with_block(&block) unless String === @obj && Regexp === @args[0]
    @obj.__send__(@meth, *@args, **@kwd) do |value|
      __publish_match($~)
      block.call(value)
    end
  end
  private :__enumerator_block_call

  class << self
    alias __produce_without_size produce

    def produce(...)
      enumerator = __produce_without_size(...)
      enumerator.__size = Float::INFINITY
      enumerator
    end
  end
end

class Hash
  %i[select filter reject select! filter! reject! keep_if delete_if].each do |name|
    engine = instance_method(name)
    define_method(name) do |&block|
      block ? engine.bind_call(self) { |key, value| block.call(key, value) } : to_enum(name)
    end
  end
end

module Enumerable
  def lazy = Enumerator::Lazy.new(self, -> { size if respond_to?(:size) })
end

class Enumerator::Lazy
  alias __initialize_lazy initialize
  alias __to_enum_lazy to_enum

  def initialize(source, size = nil, &block)
    __initialize_lazy(source, &block)
    @__size = size
  end

  def lazy = self

  def to_enum(*args, &size)
    lazy = __to_enum_lazy(*args)
    lazy.__size = size
    lazy
  end
  alias enum_for to_enum

  {
    map: ->(total, _) { total }, collect: ->(total, _) { total }, zip: ->(total, _) { total }, with_index: ->(total, _) { total },
    take: ->(total, count) { total.nil? ? count : [total, count].min },
    drop: ->(total, count) { total && [total - count, 0].max }
  }.each do |name, rule|
    engine = instance_method(name)
    define_method(name) do |*args, &block|
      source = self
      lazy = engine.bind_call(self, *args, &block)
      lazy.__size = -> { rule.call(source.size, args[0]) }
      lazy
    end
  end

  def each_with_index(&block)
    block ? Enumerator.instance_method(:with_index).bind_call(self, 0, &block) : with_index
  end
end

class Enumerator
  def with_object(object)
    return to_enum(:with_object, object) unless block_given?
    each { |*values| yield(values.size > 1 ? values : values[0], object) }
    object
  end

  alias each_with_object with_object
end
