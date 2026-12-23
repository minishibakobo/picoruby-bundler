class SecurityError < Exception
end

class SyntaxError
  def path = @path
end

module CRubyCoreErrorDetails
  UNSET = Object.new.freeze

  def self.define(klass, *names)
    klass.define_method(:initialize) do |message = nil, **details|
      message.nil? ? super() : super(message)
      unknown = details.keys - names
      raise ArgumentError, "unknown keyword: #{unknown.first.inspect}" unless unknown.empty?
      details.each { |name, value| instance_variable_set(:"@#{name}", value) }
    end
    names.each do |name|
      klass.define_method(name) do
        raise ArgumentError, "no #{name} is available" unless instance_variable_defined?(:"@#{name}")
        instance_variable_get(:"@#{name}")
      end
    end
  end
end

class NoMatchingPatternKeyError < NoMatchingPatternError
end

CRubyCoreErrorDetails.define(NoMatchingPatternKeyError, :matchee, :key)
CRubyCoreErrorDetails.define(KeyError, :receiver, :key)

class Regexp::TimeoutError < RegexpError
end

class IO
  class TimeoutError < IOError
  end

  class EINPROGRESSWaitReadable < Errno::EINPROGRESS
    include WaitReadable
  end

  class EINPROGRESSWaitWritable < Errno::EINPROGRESS
    include WaitWritable
  end

  [EINPROGRESSWaitReadable, EINPROGRESSWaitWritable].each { it.const_set(:Errno, Errno::EINPROGRESS::Errno) }
  [EAGAINWaitReadable, EAGAINWaitWritable].each { it.const_set(:Errno, Errno::EAGAIN::Errno) }

  EWOULDBLOCKWaitReadable = EAGAINWaitReadable
  EWOULDBLOCKWaitWritable = EAGAINWaitWritable
end

{EWOULDBLOCK: :EAGAIN, EDEADLOCK: :EDEADLK, EOPNOTSUPP: :ENOTSUP}.each do |other, name|
  klass = Errno.const_get(name)
  Errno.const_set(other, klass) if Errno.const_get(other)::Errno == klass::Errno
end

class Exception
  alias __detailed_message_engine detailed_message

  def self.to_tty? = $stderr.tty?

  def message = to_s

  def ==(other) = equal?(other) || other.class == self.class && message == other.message && backtrace == other.backtrace

  def inspect
    text = to_s
    return self.class.to_s if text.empty?
    text.include?("\n") ? "#<#{self.class}:#{text.inspect}>" : "#<#{self.class}: #{text}>"
  end

  def detailed_message(highlight: false, **) = __detailed_message_engine(highlight: highlight ? true : false)

  def full_message(highlight: Exception.to_tty?, order: :top, **options)
    first, *rest = backtrace
    trace = rest.map { "\tfrom #{it}\n" }
    message = "#{first || $0}: #{detailed_message(highlight:, **options)}\n"
    return "Traceback (most recent call last):\n#{trace.reverse.join}#{message}" if order == :bottom
    message + trace.join + cause&.full_message(highlight:, **options).to_s
  end
end
