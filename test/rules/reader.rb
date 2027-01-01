require_relative "case"

Case.same("a method that only reads or sets a variable costs about what a method written out costs, and behaves as on CRuby", <<~'RUBY')
  kind = Class.new do
    attr_reader :one, :none
    attr_writer :one
    attr_accessor :two
    alias_method :uno, :one
    alias_method :uno=, :one=
    def plain = @one
    private
    attr_reader :shut
    protected
    attr_accessor :half
  end
  tell = ->(call) { call.call.inspect rescue $!.class }
  made = kind.new
  made.one = 1
  made.uno = made.uno + 1
  p made.one, made.none, made.plain, made.instance_variables, (made.two = [1]), made.send(:two=, a: 1), made.two
  p tell[-> { made.one(1) }], tell[-> { made.send(:one=) }], tell[-> { made.send(:one=, 1, 2) }], tell[-> { made.shut }], tell[-> { made.half }], made.send(:shut), made.one(*[])
  p kind.instance_method(:one).arity, kind.instance_method(:one=).arity, kind.instance_method(:uno).name, kind.public_method_defined?(:half)
  kind.singleton_class.attr_accessor :three
  kind.three = :c
  p kind.three, Class.new(kind).three, kind.instance_variable_get(:@three)
  made.freeze
  p made.one, tell[-> { made.one = 3 }], tell[-> { Class.new.attr_reader("1") }], Class.new.class_eval { attr_accessor :a, :b }
  text = +"a"
  text.singleton_class.attr_accessor :extra
  text.extra = 5
  p text.extra, text
  def cost = Array.new(5) { at = Process.clock_gettime(Process::CLOCK_MONOTONIC); 20_000.times { yield }; Process.clock_gettime(Process::CLOCK_MONOTONIC) - at }.min
  made = made.dup
  plain, read, set = cost { made.plain }, cost { made.one }, cost { made.one = 1 }
  puts read < plain * 3 && set < plain * 3 ? "same" : [plain, read, set].inspect
RUBY

Case.same("the error for an object that is frozen shows the object", <<~'RUBY')
  made = Class.new { attr_accessor :one }.new
  made.one = 1
  made.freeze
  begin; made.one = 3; rescue => error; puts error.message.gsub(/0x\h+/, ""); end
RUBY
