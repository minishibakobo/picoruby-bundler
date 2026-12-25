require_relative "check"

class CopyTestDup
  attr_reader :items, :calls

  def initialize
    @items = [1]
    @calls = []
  end

  def initialize_dup(other)
    @items = other.items.dup
    @calls = other.calls + [[:dup, other.class]]
    super
  end
end

class CopyTestClone
  attr_reader :items, :calls

  def initialize
    @items = [1]
    @calls = []
  end

  def initialize_clone(other, **options)
    @items = other.items.dup
    @calls = other.calls + [[:clone, options]]
    super
  end
end

class CopyTestCopy
  attr_reader :items, :calls

  def initialize
    @items = [1]
    @calls = []
  end

  def initialize_copy(other)
    @items = other.items.dup
    @calls = other.calls + [:copy]
    super
  end
end

class CopyTestBoth < CopyTestCopy
  def initialize_dup(other)
    @dup_seen = true
    super
  end

  def dup_seen = @dup_seen
end

check("Kernel#dup calls initialize_dup", [[[:dup, CopyTestDup]], [1], false]) do
  original = CopyTestDup.new
  copy = original.dup
  copy.items << 2
  [copy.calls, original.items, copy.equal?(original)]
end
check("Kernel#dup of a frozen object", [false, [[:dup, CopyTestDup]]]) do
  copy = CopyTestDup.new.freeze.dup
  [copy.frozen?, copy.calls]
end
check("Kernel#dup keeps initialize_copy", [[:copy], [1]]) do
  original = CopyTestCopy.new
  copy = original.dup
  copy.items << 2
  [copy.calls, original.items]
end
check("Kernel#dup with initialize_copy in the superclass", [[:copy], true]) do
  copy = CopyTestBoth.new.dup
  [copy.calls, copy.dup_seen]
end
check("Kernel#dup drops singleton methods", false) do
  original = Object.new
  def original.extra = 1
  original.dup.respond_to?(:extra)
end
check("Kernel#dup of immediates", [1, nil, :a, true]) { [1.dup, nil.dup, :a.dup, true.dup] }

check("Kernel#clone calls initialize_clone", [[[:clone, {}]], [1], false]) do
  original = CopyTestClone.new
  copy = original.clone
  copy.items << 2
  [copy.calls, original.items, copy.frozen?]
end
check("Kernel#clone freeze: true", [[[:clone, { freeze: true }]], true, false]) do
  original = CopyTestClone.new
  copy = original.clone(freeze: true)
  [copy.calls, copy.frozen?, original.frozen?]
end
check("Kernel#clone freeze: false", [[[:clone, { freeze: false }]], false]) do
  copy = CopyTestClone.new.freeze.clone(freeze: false)
  [copy.calls, copy.frozen?]
end
check("Kernel#clone of a frozen object", [[[:clone, {}]], true, [1]]) do
  copy = CopyTestClone.new.freeze.clone
  [copy.calls, copy.frozen?, copy.items]
end
check("Kernel#clone keeps initialize_copy", [[:copy], true]) do
  copy = CopyTestCopy.new.freeze.clone
  [copy.calls, copy.frozen?]
end
check("Kernel#clone keeps singleton methods", [1, true]) do
  original = Object.new
  def original.extra = 1
  copy = original.clone(freeze: true)
  [copy.extra, copy.frozen?]
end
check("Kernel#clone of a frozen object without initialize_clone", [1, true]) do
  original = Object.new
  def original.extra = 1
  copy = original.freeze.clone
  [copy.extra, copy.frozen?]
end
check("Kernel#clone of a string", ["ab", false, true]) do
  original = +"ab"
  [original.clone, original.clone.frozen?, original.freeze.clone.frozen?]
end
check_raises("Kernel#clone freeze: 1", ArgumentError, "unexpected value for freeze: Integer") { Object.new.clone(freeze: 1) }
check_raises("Kernel#clone freeze: nil string", ArgumentError, "unexpected value for freeze: String") { Object.new.clone(freeze: "yes") }
check("Kernel#initialize_dup is private", [false, true]) { [Object.new.respond_to?(:initialize_dup), Object.private_method_defined?(:initialize_dup)] }
check("Kernel#initialize_clone is private", [false, true]) { [Object.new.respond_to?(:initialize_clone), Object.private_method_defined?(:initialize_clone)] }
check("Module#dup keeps singleton methods", [3, 3]) { made = Module.new { def self.extra = 3 }; [made.dup.extra, made.clone.extra] }
check("Kernel#clone calls initialize_copy by way of initialize_clone", [:copied, true]) do
  copied = Class.new { attr_reader :log; def initialize_copy(_original) = @log = :copied }
  copy = copied.new.clone(freeze: true)
  [copy.log, copy.frozen?]
end

check_finish
