class Time
  MONTHS = %w[jan feb mar apr may jun jul aug sep oct nov dec].freeze
  UNITS = {millisecond: 1_000, usec: 1_000_000, microsecond: 1_000_000, nsec: 1_000_000_000, nanosecond: 1_000_000_000}.freeze
  NOT_AN_OFFSET = '"+HH:MM", "-HH:MM", "UTC" or "A".."I","K".."Z" expected for utc_offset: '
  STAMP = /\A\s*(\d{4,})-(\d+)-(\d+)[ T]+(\d+):(\d+)(?::(\d+)(\.\d*)?)?\s*(\S+)?\s*\z/
  private_constant :MONTHS, :UNITS, :NOT_AN_OFFSET, :STAMP

  class << self
    private

    def __now(options)
      unknown = options.keys - [:in]
      raise ArgumentError, "unknown keyword#{"s" if unknown.size > 1}: #{unknown.map(&:inspect).join(", ")}" unless unknown.empty?
      new(**options)
    end

    def __at(arguments, options)
      raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 1..3)" unless arguments.size.between?(1, 3)
      unknown = options.keys - [:in]
      raise ArgumentError, "unknown keyword#{"s" if unknown.size > 1}: #{unknown.map(&:inspect).join(", ")}" unless unknown.empty?
      number, below, unit = arguments
      time = allocate
      if number.class <= Time && arguments.size == 1
        time.__send__(:initialize_copy, number)
        time.__send__(:__copy_zone, number)
      else
        scale = arguments.size < 3 ? 1_000_000 : UNITS.fetch(unit) { raise ArgumentError, "unexpected unit: #{unit}" }
        time.__send__(:__set, __exact(number), below.nil? && arguments.size == 1 ? 0 : __exact(below).to_r / scale, nil)
      end
      options[:in].nil? ? time : time.__send__(:__move_to, options[:in])
    end

    def __exact(value)
      return value if Integer === value || Float === value || Rational === value
      raise TypeError, "can't convert #{CRubyCoreConvert.type_name(value)} into an exact number" if value.nil? || String === value || !value.respond_to?(:to_r) && !(Numeric === value) || !value.respond_to?(:to_int) && !(Numeric === value) && !(Time === value)
      return value.to_r unless Numeric === value && value.method(:to_r).owner == Numeric
      value.to_int
    end

    def __from_parts(utc, arguments)
      raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 1..8)" unless arguments.size.between?(1, 8) || arguments.size == 10
      dst = -1
      if arguments.size == 10
        dst = arguments[8] ? 1 : 0
        arguments = arguments[0, 6].reverse
      end
      *wall, below = __parts(*arguments[0, 7])
      time = allocate
      time.__send__(:__set, __wall_to_seconds(*wall, !utc, dst), below, utc ? true : nil)
      time
    end

    def __integer(value)
      return value if Integer === value
      String === value ? Integer(value, 10) : CRubyCoreConvert.integer(value)
    end

    def __month(value)
      return 1 if value.nil?
      if String === value && (index = MONTHS.index(value.downcase))
        return index + 1
      end
      __integer(value)
    end

    def __parts(year, month = nil, day = nil, hour = nil, minute = nil, second = nil, microseconds = nil)
      below = 0
      if second && !(Integer === second)
        if String === second then second = __integer(second)
        else
          exact = __exact(second).to_r
          second = exact.floor
          below = exact - second
        end
      end
      below += __exact(String === microseconds ? __integer(microseconds) : microseconds).to_r / 1_000_000 if microseconds
      parts = [__integer(year), __month(month), day.nil? ? 1 : __integer(day), hour.nil? ? 0 : __integer(hour), minute.nil? ? 0 : __integer(minute), second || 0, below]
      raise ArgumentError, "argument out of range" unless parts[2].between?(1, 31) && parts[3].between?(0, 24)
      raise ArgumentError, "mon out of range" unless parts[1].between?(1, 12)
      raise ArgumentError, "min out of range" unless parts[4].between?(0, parts[3] == 24 ? 0 : 59)
      raise ArgumentError, "sec out of range" unless parts[5].between?(0, parts[3] == 24 ? 0 : 60)
      raise ArgumentError, "subsecx out of range" unless below >= 0 && below < 1
      parts
    end

    def __offset(zone)
      case zone
      when Integer, Rational, Float
        raise ArgumentError, "utc_offset out of range" unless zone.abs < 86_400
        zone.to_i
      when String
        return true if zone == "UTC" || zone == "Z" || zone == "-00:00"
        return (zone.ord - 64 - (zone > "J" ? 1 : 0)) * 3600 if zone.match?(/\A[A-IK-M]\z/)
        return (77 - 1 - zone.ord + 1) * 3600 if zone.match?(/\A[N-Y]\z/)
        match = zone.match(/\A([+-])(\d\d)(?::(\d\d)(?::(\d\d))?|(\d\d)(\d\d)?)?\z/) or return
        hours = match[2].to_i
        minutes = (match[3] || match[5]).to_i
        seconds = (match[4] || match[6]).to_i
        raise ArgumentError, "utc_offset out of range" if hours > 23 || minutes > 59 || seconds > 59
        offset = hours * 3600 + minutes * 60 + seconds
        match[1] == "-" ? -offset : offset
      end
    end

    def __zone_object(zone)
      return zone unless String === zone
      found = find_timezone(zone) if respond_to?(:find_timezone)
      found or raise ArgumentError, "#{NOT_AN_OFFSET}#{zone}"
    end
  end

  def round(digits = 0) = __to_digits(digits) { |value| value.round(half: :up) }
  def floor(digits = 0) = __to_digits(digits, &:floor)
  def ceil(digits = 0) = __to_digits(digits, &:ceil)

  def subsec
    rest = __rest
    return Rational(nsec * rest[1] + rest[0], rest[1] * 1_000_000_000) if rest
    nsec == 0 ? 0 : Rational(nsec, 1_000_000_000)
  end

  def to_r = to_i + subsec.to_r
  def to_a = [sec, min, hour, day, month, year, wday, yday, isdst, zone]
  def ctime = strftime("%a %b %e %H:%M:%S %Y")
  alias asctime ctime

  def inspect
    below = __rest ? " #{subsec}" : nsec == 0 ? "" : ".#{nsec.to_s.rjust(9, "0").sub(/0+\z/, "")}"
    "#{strftime("%Y-%m-%d %H:%M:%S")}#{below} #{utc? ? "UTC" : strftime(utc_offset % 60 == 0 ? "%z" : "%::z").delete(":")}"
  end

  def sunday? = wday == 0
  def monday? = wday == 1
  def tuesday? = wday == 2
  def wednesday? = wday == 3
  def thursday? = wday == 4
  def friday? = wday == 5
  def saturday? = wday == 6

  def deconstruct_keys(keys)
    raise TypeError, "wrong argument type #{keys.class} (expected Array or nil)" unless keys.nil? || Array === keys
    known = %i[year month day yday wday hour min sec subsec dst zone]
    (keys ? keys & known : known).to_h { [it, __send__(it == :dst ? :dst? : it)] }
  end


  private

  def __to_digits(digits)
    digits = CRubyCoreConvert.integer(digits)
    raise ArgumentError, "negative ndigits given" if digits < 0
    scale = 10**digits
    exact = subsec * scale
    rounded = yield(exact.to_r)
    self + (rounded - exact) / scale.to_r
  end

  def __copy_zone(time)
    zone = time.zone
    __keep_zone(zone) unless zone.nil? || String === zone
  end

  def __build(arguments, options)
    unknown = options.keys - %i[in precision]
    raise ArgumentError, "unknown keyword#{"s" if unknown.size > 1}: #{unknown.map(&:inspect).join(", ")}" unless unknown.empty?
    raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 0..7)" if arguments.size > 7
    zone = options[:in]
    if arguments.size == 7 && !arguments[6].nil?
      raise ArgumentError, "timezone argument given as positional and keyword arguments" unless zone.nil?
      zone = arguments[6]
    end
    if arguments.empty?
      now = Time.__wall_now
      __set(now.to_i, now.subsec, nil)
      return zone.nil? ? self : __move_to(zone)
    end
    raise TypeError, "no implicit conversion of nil into Integer" if arguments[0].nil?
    if arguments.size == 1 && String === arguments[0]
      *wall, below, written = __read(arguments[0], options.fetch(:precision, 9))
      zone = written if written
    else
      *wall, below = Time.__send__(:__parts, *arguments[0, 6])
    end
    __place(wall, below, zone)
  end

  def __place(wall, below, zone)
    return __set(Time.__wall_to_seconds(*wall, true), below, nil) if zone.nil?
    seconds = Time.__wall_to_seconds(*wall, false)
    offset = Time.__send__(:__offset, zone)
    return __set(seconds - (offset == true ? 0 : offset), below, offset) if offset
    zone = Time.__send__(:__zone_object, zone)
    raise TypeError, "can't convert #{CRubyCoreConvert.type_name(zone)} into an exact number" unless zone.respond_to?(:local_to_utc)
    utc = zone.local_to_utc(Time.at(seconds + below).utc)
    __set(utc.to_i, below, seconds - utc.to_i)
    __keep_zone(zone)
  end

  def __read(text, precision)
    raise ArgumentError, "no time information in #{text.inspect}" if text.strip.empty?
    return [text.to_i, 1, 1, 0, 0, 0, 0, nil] if text.match?(/\A\d+\z/)
    raise ArgumentError, "no time information" if text.match?(/\A\s*\d{4,}-\d+(-\d+)?\s*\z/)
    match = STAMP.match(text) or raise ArgumentError, "can't parse: #{text.inspect}"
    clock = "#{match[4]}:#{match[5]}"
    raise ArgumentError, "missing sec part: #{clock}#{" " if match[8]}" if match[6].nil?
    names = %w[mon mday hour min sec]
    values = (2..6).map { match[it] }
    values.each_with_index { |value, index| raise ArgumentError, "two digits #{names[index]} is expected:#{index < 2 ? "-" : ":"}#{value}" unless value.size == 2 }
    raise ArgumentError, "subsecond expected after dot: #{clock}:#{match[6]}." if match[7] == "."
    wall = [match[1].to_i, *values.map(&:to_i)]
    {1 => 1..12, 2 => 1..31, 3 => 0..24, 4 => 0..59, 5 => 0..60}.each { |index, range| raise ArgumentError, "#{names[index - 1]} out of range" unless range.include?(wall[index]) }
    digits = match[7].to_s.delete_prefix(".")[0, precision].to_s
    [*wall, digits.empty? ? 0 : Rational(digits.to_i, 10**digits.size), match[8]]
  end

  def __move_to(zone)
    offset = Time.__send__(:__offset, zone)
    return __set_offset(offset) if offset
    zone = Time.__send__(:__zone_object, zone)
    raise TypeError, "can't convert #{CRubyCoreConvert.type_name(zone)} into an exact number" unless zone.respond_to?(:utc_to_local)
    __set_offset(__offset_in(zone))
    __keep_zone(zone)
    self
  end

  def __offset_in(zone)
    local = zone.utc_to_local(getutc)
    wall = if local.class <= Time then local.to_i + local.utc_offset
    elsif Integer === local then local
    elsif local.respond_to?(:year) then Time.__wall_to_seconds(local.year, local.month, local.mday, local.hour, local.min, local.sec, false)
    else local.to_i
    end
    wall - to_i
  end

  def __follow_zone
    zone = self.zone
    __set_offset(__offset_in(zone))
    __keep_zone(zone)
  end

  def __compare_by(object)
    return nil if Thread.current[:__comparing_time]
    begin
      Thread.current[:__comparing_time] = true
      order = object <=> self
    ensure
      Thread.current[:__comparing_time] = nil
    end
    order.nil? ? nil : -(order <=> 0)
  end
end
