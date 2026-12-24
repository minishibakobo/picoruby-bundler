class Time
  alias_method :tv_sec, :to_i
  alias_method :tv_usec, :usec
  alias_method :tv_nsec, :nsec

  def to_r = to_i + Rational(nsec, 1_000_000_000)
end

class << Time
  alias __at_number at
  alias __now now

  def at(time, *rest, **options)
    return __copy(time, options) if Time === time && rest.empty?
    time = __exact(time) unless Integer === time || Float === time
    __in(__at_number(time, *rest), options)
  end

  def now(**options) = __in(__now, options)

  private

  def __copy(time, options)
    copy = __at_number(time.to_i, time.nsec, :nsec)
    options.empty? && time.utc? ? copy.utc : __in(copy, options)
  end

  def __exact(value)
    return value if Numeric === value
    return value.to_r if Time === value || (value.respond_to?(:to_int) && value.respond_to?(:to_r))
    raise TypeError, "can't convert #{value.class} into an exact number"
  end

  def __in(time, options)
    return time if options.empty?
    unknown = options.keys - [:in]
    raise ArgumentError, "unknown keyword: #{unknown[0].inspect}" unless unknown.empty?
    options[:in] ? time.localtime(options[:in]) : time
  end
end
