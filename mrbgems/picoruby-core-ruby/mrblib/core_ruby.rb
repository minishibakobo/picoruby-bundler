if Object.const_defined?("Array")
Array.class_eval do
unless method_defined?(:fetch_values) || private_method_defined?(:fetch_values)
def fetch_values(*indexes, &block)
    indexes.map! { |i| fetch(i, &block) }
    indexes
  end
end
unless method_defined?(:collect) || private_method_defined?(:collect) || !method_defined?(:map)
alias collect map
end
unless method_defined?(:filter) || private_method_defined?(:filter) || !method_defined?(:select)
alias filter select
end
unless method_defined?(:detect) || private_method_defined?(:detect) || !method_defined?(:find)
alias detect find
end
end
end
if Object.const_defined?("RubyVM::AbstractSyntaxTree::Node")
RubyVM::AbstractSyntaxTree::Node.class_eval do
unless method_defined?(:tokens) || private_method_defined?(:tokens)
def tokens
      return nil unless all_tokens

      all_tokens.each_with_object([]) do |token, a|
        loc = token.last
        if ([first_lineno, first_column] <=> [loc[0], loc[1]]) <= 0 &&
           ([last_lineno, last_column]   <=> [loc[2], loc[3]]) >= 0
           a << token
        end
      end
    end
end
unless method_defined?(:source) || private_method_defined?(:source)
def source
      lines = script_lines
      if lines
        lines = lines[first_lineno - 1 .. last_lineno - 1]
        lines[-1] = lines[-1].byteslice(0...last_column)
        lines[0] = lines[0].byteslice(first_column..-1)
        lines.join
      else
        nil
      end
    end
end
end
end
if Object.const_defined?("Proc")
Proc.class_eval do
unless method_defined?(:syntax_tree) || private_method_defined?(:syntax_tree) || !Object.const_defined?("RubyVM::InstructionSequence")
def syntax_tree
    RubyVM::InstructionSequence.of(self)&.syntax_tree
  end
end
end
end
if Object.const_defined?("Method")
Method.class_eval do
unless method_defined?(:syntax_tree) || private_method_defined?(:syntax_tree) || !Object.const_defined?("RubyVM::InstructionSequence")
def syntax_tree
    RubyVM::InstructionSequence.of(self)&.syntax_tree
  end
end
end
end
if Object.const_defined?("UnboundMethod")
UnboundMethod.class_eval do
unless method_defined?(:syntax_tree) || private_method_defined?(:syntax_tree) || !Object.const_defined?("RubyVM::InstructionSequence")
def syntax_tree
    RubyVM::InstructionSequence.of(self)&.syntax_tree
  end
end
end
end
if Object.const_defined?("Kernel")
Kernel.class_eval do
unless method_defined?(:yield_self) || private_method_defined?(:yield_self) || !method_defined?(:then)
alias yield_self then
end
end
end
if Object.const_defined?("Numeric")
Numeric.class_eval do
unless method_defined?(:dup) || private_method_defined?(:dup)
def dup
    self
  end
end
unless method_defined?(:real?) || private_method_defined?(:real?)
def real?
    true
  end
end
unless method_defined?(:real) || private_method_defined?(:real)
def real
    self
  end
end
unless method_defined?(:integer?) || private_method_defined?(:integer?)
def integer?
    false
  end
end
unless method_defined?(:finite?) || private_method_defined?(:finite?)
def finite?
    true
  end
end
unless method_defined?(:infinite?) || private_method_defined?(:infinite?)
def infinite?
    nil
  end
end
unless method_defined?(:imaginary) || private_method_defined?(:imaginary)
def imaginary
    0
  end
end
unless method_defined?(:imag) || private_method_defined?(:imag) || !method_defined?(:imaginary)
alias imag imaginary
end
unless method_defined?(:conjugate) || private_method_defined?(:conjugate)
def conjugate
    self
  end
end
unless method_defined?(:conj) || private_method_defined?(:conj) || !method_defined?(:conjugate)
alias conj conjugate
end
unless method_defined?(:+@) || private_method_defined?(:+@)
def +@
    self
  end
end
end
end
if Object.const_defined?("Integer")
Integer.class_eval do
unless method_defined?(:integer?) || private_method_defined?(:integer?)
def integer?
    true
  end
end
unless method_defined?(:magnitude) || private_method_defined?(:magnitude) || !method_defined?(:abs)
alias magnitude abs
end
unless method_defined?(:ord) || private_method_defined?(:ord)
def ord
    self
  end
end
unless method_defined?(:to_i) || private_method_defined?(:to_i)
def to_i
    self
  end
end
unless method_defined?(:to_int) || private_method_defined?(:to_int)
def to_int
    self
  end
end
unless method_defined?(:ceildiv) || private_method_defined?(:ceildiv)
def ceildiv(other)
    -div(0 - other)
  end
end
unless method_defined?(:numerator) || private_method_defined?(:numerator)
def numerator
    self
  end
end
unless method_defined?(:denominator) || private_method_defined?(:denominator)
def denominator
    1
  end
end
end
end
if Object.const_defined?("Float")
Float.class_eval do
unless method_defined?(:to_f) || private_method_defined?(:to_f)
def to_f
    self
  end
end
unless method_defined?(:magnitude) || private_method_defined?(:magnitude) || !method_defined?(:abs)
alias magnitude abs
end
end
end
if Object.const_defined?("Ractor")
Ractor.class_eval do
unless method_defined?(:receive) || private_method_defined?(:receive)
def receive(timeout: nil)
    default_port.receive(timeout: timeout)
  end
end
unless method_defined?(:recv) || private_method_defined?(:recv) || !method_defined?(:receive)
alias recv receive
end
unless method_defined?(:send) || private_method_defined?(:send)
def send(...)
    default_port.send(...)
    self
  end
end
unless method_defined?(:<<) || private_method_defined?(:<<) || !method_defined?(:send)
alias << send
end
unless method_defined?(:to_s) || private_method_defined?(:to_s) || !method_defined?(:inspect)
alias to_s inspect
end
unless method_defined?(:close) || private_method_defined?(:close)
def close
    default_port.close
  end
end
end
end
if Object.const_defined?("Ractor::Port")
Ractor::Port.class_eval do
unless method_defined?(:<<) || private_method_defined?(:<<) || !method_defined?(:send)
alias << send
end
end
end
if Object.const_defined?("Symbol")
Symbol.class_eval do
unless method_defined?(:id2name) || private_method_defined?(:id2name) || !method_defined?(:to_s)
alias id2name to_s
end
unless method_defined?(:name) || private_method_defined?(:name) || !method_defined?(:to_s)
alias name to_s
end
unless method_defined?(:to_sym) || private_method_defined?(:to_sym)
def to_sym
    self
  end
end
unless method_defined?(:intern) || private_method_defined?(:intern) || !method_defined?(:to_sym)
alias intern to_sym
end
end
end
if Object.const_defined?("Thread::Queue")
Thread::Queue.class_eval do
unless method_defined?(:marshal_dump) || private_method_defined?(:marshal_dump) || !Object.const_defined?("TypeError")
def marshal_dump # :nodoc:
      raise TypeError, "can't dump #{self.class}"
    end
end
unless method_defined?(:freeze) || private_method_defined?(:freeze) || !Object.const_defined?("TypeError")
def freeze
      raise TypeError, "cannot freeze #{self}"
    end
end
end
end
if Object.const_defined?("Thread::Mutex")
Thread::Mutex.class_eval do
unless method_defined?(:initialize) || private_method_defined?(:initialize)
def initialize
    end
end
end
end
if Object.const_defined?("Thread::ConditionVariable")
Thread::ConditionVariable.class_eval do
unless method_defined?(:initialize) || private_method_defined?(:initialize)
def initialize
    end
end
unless method_defined?(:marshal_dump) || private_method_defined?(:marshal_dump) || !Object.const_defined?("TypeError")
def marshal_dump
      raise TypeError, "can't dump #{self.class}"
    end
end
end
end
if Object.const_defined?("Thread::Monitor")
Thread::Monitor.class_eval do
unless method_defined?(:new_cond) || private_method_defined?(:new_cond) || !Object.const_defined?("ConditionVariable")
def new_cond
      ConditionVariable.new(self)
    end
end
end
end
if Object.const_defined?("Thread::Monitor::ConditionVariable")
Thread::Monitor::ConditionVariable.class_eval do
unless method_defined?(:initialize) || private_method_defined?(:initialize) || !Object.const_defined?("Thread::ConditionVariable")
def initialize(monitor) # :nodoc:
        @monitor = monitor
        @cond = Thread::ConditionVariable.new
      end
end
unless method_defined?(:wait) || private_method_defined?(:wait)
def wait(timeout = nil)
        @monitor.mon_check_owner
        @monitor.wait_for_cond(@cond, timeout)
      end
end
unless method_defined?(:wait_while) || private_method_defined?(:wait_while)
def wait_while
        while yield
          wait
        end
      end
end
unless method_defined?(:wait_until) || private_method_defined?(:wait_until)
def wait_until
        until yield
          wait
        end
      end
end
unless method_defined?(:signal) || private_method_defined?(:signal)
def signal
        @monitor.mon_check_owner
        @cond.signal
      end
end
unless method_defined?(:broadcast) || private_method_defined?(:broadcast)
def broadcast
        @monitor.mon_check_owner
        @cond.broadcast
      end
end
end
end
