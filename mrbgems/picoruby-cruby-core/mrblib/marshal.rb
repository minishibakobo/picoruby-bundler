module Marshal
  MAJOR_VERSION = 4 unless const_defined?(:MAJOR_VERSION)
  MINOR_VERSION = 8 unless const_defined?(:MINOR_VERSION)

  class << self
    def dump(object, io = nil, limit = nil)
      io, limit = nil, io if Integer === io && limit.nil?
      raise TypeError, "instance of IO needed" unless io.nil? || io.respond_to?(:write)
      data = Dumper.new.dump(object, limit || -1)
      return data unless io
      io.binmode if io.respond_to?(:binmode)
      io.write(data)
      io
    end

    def load(source, proc = nil, freeze: false)
      reader = if source.respond_to?(:to_str) then Loader.new(source.to_str)
      elsif source.respond_to?(:getbyte) && source.respond_to?(:read) then StreamLoader.new(source)
      else raise TypeError, "instance of IO needed"
      end
      reader.load(proc, freeze)
    end
    alias restore load
  end

  module Text
    def self.binary?(string) = string.encoding == Encoding::BINARY
    def self.common?(string) = [Encoding::UTF_8, Encoding::BINARY].include?(string.encoding)
  end

  class Dumper
    NO_DATA = [Proc, Method, UnboundMethod, Binding, Thread, Mutex, Enumerator, MatchData].freeze

    def initialize
      @out = "\x04\x08".b
      @symbols = {}
      @objects = {}.compare_by_identity
      @numbers = {}
      @zones = {}
      @custom = {}.compare_by_identity
      @count = 0
    end

    def dump(object, limit)
      write(object, limit)
      @out
    end

    private

    def write(object, limit)
      raise ArgumentError, "exceed depth limit" if limit == 0
      limit -= 1
      case object
      when nil then @out << "0"
      when true then @out << "T"
      when false then @out << "F"
      when Integer then integer(object)
      when Symbol then symbol(object)
      when Float then number(object)
      else
        index = @objects[object]
        return link(index) if index
        reference(object, limit)
      end
    end

    def link(index)
      @out << "@"
      long(index)
    end

    def number(value)
      text = float_text(value)
      index = @numbers[text]
      return link(index) if index
      @numbers[text] = @count
      @count += 1
      @out << "f"
      bytes(text)
    end

    def remember(object)
      index = @objects[object] = @count
      @count += 1
      index
    end

    def long(value)
      if value == 0 then @out << "\0"
      elsif value.between?(1, 122) then @out << (value + 5).chr
      elsif value.between?(-123, -1) then @out << ((value - 5) & 255).chr
      else
        parts = []
        rest = value
        until rest == 0 || rest == -1
          parts << (rest & 255)
          rest >>= 8
        end
        @out << ((value < 0 ? -parts.size : parts.size) & 255).chr << parts.pack("C*")
      end
    end

    def bytes(string)
      long(string.bytesize)
      @out << (Text.binary?(string) ? string : string.b)
    end

    def integer(value)
      if value.between?(-0x40000000, 0x3fffffff)
        @out << "i"
        return long(value)
      end
      @count += 1
      @out << "l" << (value < 0 ? "-" : "+")
      rest = value.abs
      shorts = []
      while rest > 0
        shorts << (rest & 0xffff)
        rest >>= 16
      end
      long(shorts.size)
      @out << shorts.pack("v*")
    end

    def float_text(value)
      return "nan" if value.nan?
      return value > 0 ? "inf" : "-inf" if value.infinite?
      return 1 / value < 0 ? "-0" : "0" if value == 0
      sign = value < 0 ? "-" : ""
      mantissa, exponent = value.abs.to_s.split("e")
      whole, fraction = mantissa.split(".")
      digits = "#{whole}#{fraction}"
      point = whole.size + exponent.to_i
      stripped = digits.sub(/\A0+/, "")
      point -= digits.size - stripped.size
      digits = stripped.sub(/0+\z/, "")
      text = if point < -3 || point > digits.size
        "#{digits[0]}#{".#{digits[1..]}" if digits.size > 1}e#{point - 1}"
      elsif point > 0
        "#{digits[0, point]}#{".#{digits[point..]}" if digits.size > point}"
      else
        "0.#{"0" * -point}#{digits}"
      end
      sign + text
    end

    def symbol(value)
      index = @symbols[value]
      if index
        @out << ";"
        return long(index)
      end
      name = value.name
      plain = name.ascii_only?
      @symbols[value] = @symbols.size unless plain
      @out << (plain ? ":" : "I:")
      bytes(name)
      return @symbols[value] = @symbols.size if plain
      long(1)
      symbol(:E)
      @out << "T"
    end

    def path(mod)
      name = mod.name
      raise TypeError, "can't dump anonymous #{Class === mod ? "class" : "module"} #{mod.inspect}" unless name
      symbol(name.to_sym)
    end

    def extended(object)
      return unless Marshal.__send__(:__singleton?, object)
      singleton = object.singleton_class
      raise TypeError, "singleton can't be dumped" unless singleton.instance_methods(false).empty? && singleton.private_instance_methods(false).empty?
      singleton.ancestors.each do |mod|
        break if mod == object.class
        next if mod == singleton
        @out << "e"
        path(mod)
      end
    end

    def user_class(object, base)
      extended(object)
      return if object.instance_of?(base)
      @out << "C"
      path(object.class)
    end

    def tagged(type, object)
      extended(object) unless type.casecmp?("u")
      @out << type
      path(object.class)
    end

    def pairs(names, limit)
      long(names.size)
      names.each do |name, value|
        symbol(name)
        write(value, limit)
      end
    end

    def variables(object) = object.instance_variables.map { [it, object.instance_variable_get(it)] }

    def reference(object, limit)
      klass = object.class
      return plain(object, klass, limit) unless Marshal.__send__(:__singleton?, object) || @custom.fetch(klass) { @custom[klass] = custom?(klass) }
      if object.respond_to?(:marshal_dump, true)
        remember(object)
        data = object.__send__(:marshal_dump)
        tagged("U", object)
        return write(data, limit)
      end
      return user_dump(object, object.__send__(:_dump, limit), nil, limit) if object.respond_to?(:_dump, true)
      described(object, limit)
    end

    def custom?(klass) = %i[marshal_dump _dump].any? { klass.method_defined?(it) || klass.private_method_defined?(it) }

    def plain(object, klass, limit)
      if klass == String
        remember(object)
        return described_string(object, limit) unless object.instance_variables.empty? && Text.common?(object)
        return bytes_of_binary(object) if Text.binary?(object)
        @out << 'I"'
        bytes(object)
        @out << "\x06"
        symbol(:E)
        return @out << "T"
      end
      described(object, limit)
    end

    def bytes_of_binary(object)
      @out << '"'
      bytes(object)
    end

    def described_string(object, limit) = with_variables(object, encoding_mark(object), limit) { user_class(object, String); bytes_of_binary(object) }

    def described(object, limit)
      return time(object, limit) if Time === object
      remember(object)
      case object
      when String then described_string(object, limit)
      when Array
        with_variables(object, [], limit) do
          user_class(object, Array)
          @out << "["
          long(object.size)
          object.each { write(it, limit) }
        end
      when Hash then hash(object, limit)
      when Set then set(object, limit)
      when Struct, Data then structure(object, limit)
      when Range then members("o", object, [[:excl, object.exclude_end?], [:begin, object.begin], [:end, object.end]] + variables(object), limit)
      when Regexp then regexp(object)
      when Rational then members_of_number(object, [object.numerator, object.denominator], limit)
      when Complex then members_of_number(object, [object.real, object.imaginary], limit)
      when Exception then members("o", object, [[:mesg, message(object)], [:bt, object.backtrace]] + variables(object), limit)
      when Class
        raise TypeError, "singleton class can't be dumped" if object.singleton_class?
        named("c", object)
      when Module then named("m", object)
      when IO then raise TypeError, "can't dump #{object.class}"
      when *NO_DATA then raise TypeError, "no _dump_data is defined for class #{object.class}"
      else members("o", object, variables(object), limit)
      end
    end

    def regexp(object)
      @out << "I"
      user_class(object, Regexp)
      @out << "/"
      bytes(object.source)
      @out << (object.options & 0x17).chr
      long(1)
      symbol(:E)
      @out << (object.source.ascii_only? ? "F" : "T")
    end

    def message(error)
      text = Exception.instance_method(:to_s).bind_call(error)
      text == error.class.name ? nil : text
    end

    def named(type, mod)
      name = mod.name
      raise TypeError, "can't dump anonymous #{Class === mod ? "class" : "module"} #{mod.inspect}" unless name
      @out << type
      bytes(name)
    end

    def members(type, object, names, limit)
      tagged(type, object)
      pairs(names, limit)
    end

    def members_of_number(object, parts, limit)
      tagged("U", object)
      write(parts, limit)
    end

    def encoding_mark(string)
      return [] if Text.binary?(string)
      return [[:E, string.encoding == Encoding::UTF_8]] if [Encoding::UTF_8, Encoding::US_ASCII].include?(string.encoding)
      [[:encoding, string.encoding.to_s.b]]
    end

    def with_variables(object, marks, limit)
      names = object.instance_variables.empty? ? marks : marks + variables(object)
      return yield if names.empty?
      @out << "I"
      yield
      pairs(names, limit)
    end

    def hash(object, limit)
      raise TypeError, "can't dump hash with default proc" if object.default_proc
      with_variables(object, [], limit) do
        user_class(object, Hash)
        if object.compare_by_identity?
          @out << "C"
          symbol(:Hash)
        end
        entries(object, object.default, limit)
      end
    end

    def entries(object, default, limit)
      @out << (default.nil? ? "{" : "}")
      long(object.size)
      Hash.instance_method(:each_pair).bind_call(object) do |key, value|
        write(key, limit)
        write(value, limit)
      end
      write(default, limit) unless default.nil?
    end

    def set(object, limit)
      tagged("o", object)
      names = variables(object).reject { |name, _| name == :@hash }
      long(names.size + 1)
      symbol(:@hash)
      @count += 1
      if object.compare_by_identity?
        @out << "C"
        symbol(:Hash)
      end
      entries(object.to_h { [it, true] }, false, limit)
      names.each { |name, value| symbol(name); write(value, limit) }
    end

    def structure(object, limit)
      with_variables(object, [], limit) do
        tagged("S", object)
        pairs(object.to_h.to_a, limit)
      end
    end

    def user_dump(object, data, marks, limit)
      raise TypeError, "_dump() must return string" unless String === data
      marks ||= encoding_mark(data).map { |name, _| [name, !data.ascii_only? || data.encoding == Encoding::UTF_8] } + variables(data)
      @out << "I" unless marks.empty?
      tagged("u", object)
      bytes(data)
      pairs(marks, limit) unless marks.empty?
      remember(object)
    end

    def time(object, limit)
      utc = object.getutc
      year = utc.year - 1900
      raise ArgumentError, "year too big to marshal: #{utc.year} UTC" unless year.between?(0, 0xffff)
      high = 1 << 31 | (object.utc? ? 1 : 0) << 30 | year << 14 | (utc.month - 1) << 10 | utc.day << 5 | utc.hour
      low = utc.min << 26 | utc.sec << 20 | utc.usec
      marks = []
      nanoseconds = (utc.subsec * 1_000_000_000).to_r - utc.usec * 1000
      if nanoseconds > 0
        digits = utc.nsec % 1000
        marks.push([:nano_num, nanoseconds.numerator], [:nano_den, nanoseconds.denominator])
        marks.push([:submicro, [digits / 100 << 4 | digits / 10 % 10, digits % 10 << 4].pack("C2").delete_suffix("\0".b)]) if digits > 0
      end
      marks << [:offset, object.utc_offset] unless object.utc?
      zone = object.zone
      zone = zone.respond_to?(:name) ? zone.name : nil unless zone.nil? || String === zone
      @out << "I"
      tagged("u", object)
      bytes([high, low].pack("V2"))
      marks += variables(object)
      long(marks.size + 1)
      marks.each { |name, value| symbol(name); write(value, limit) }
      symbol(:zone)
      zone_name(zone)
      remember(object)
    end

    def zone_name(zone)
      return @out << "0" if zone.nil? || zone.empty?
      index = @zones[zone]
      return link(index) if index
      @zones[zone] = remember(zone)
      @out << 'I"'
      bytes(zone)
      long(1)
      symbol(:E)
      @out << "F"
    end
  end

  class Loader
    def initialize(data)
      @data = Text.binary?(data) ? data : data.b
      @position = 0
    end

    def load(proc, freeze)
      major = byte
      minor = byte
      unless major == MAJOR_VERSION && minor <= MINOR_VERSION
        raise TypeError, "incompatible marshal file format (can't be read)\n\tformat version #{MAJOR_VERSION}.#{MINOR_VERSION} required; #{major}.#{minor} given"
      end
      @proc = proc
      @freeze = freeze
      @symbols = []
      @objects = []
      read
    end

    private

    def byte
      value = @data.getbyte(@position) or raise ArgumentError, "marshal data too short"
      @position += 1
      value
    end

    def take(size)
      raise ArgumentError, "marshal data too short" if @position + size > @data.bytesize
      part = @data.byteslice(@position, size)
      @position += size
      part
    end

    def long
      first = byte
      first -= 256 if first > 127
      return 0 if first == 0
      return first - 5 if first > 4
      return first + 5 if first < -4
      value = first < 0 ? -1 << (8 * -first) : 0
      first.abs.times { |index| value |= byte << (8 * index) }
      value
    end

    def bytes = take(long)

    def reserve
      @objects << nil
      @objects.size - 1
    end

    def finish(object, index = nil)
      object.freeze if @freeze && !(Module === object)
      object = @proc.call(object) if @proc
      @objects[index] = object if index
      object
    end

    def read(marks = nil, extensions = nil, user_class = nil)
      type = byte.chr
      case type
      when "0" then finish(nil)
      when "T" then finish(true)
      when "F" then finish(false)
      when "i" then finish(long)
      when ":" then finish(new_symbol(false))
      when ";" then finish(known_symbol)
      when "@" then linked
      when "I" then with_variables(extensions, user_class)
      when "e" then read(marks, [constant(symbol)] + (extensions || []), user_class)
      when "C" then user_class_of(marks, extensions)
      when '"' then string(marks, extensions, user_class)
      when "/" then regexp(marks, user_class)
      when "[" then array(marks, extensions, user_class)
      when "{", "}" then hash(type == "}", marks, extensions, user_class)
      when "l" then bignum
      when "f" then index = reserve; finish(float(bytes), index)
      when "S" then structure(marks, extensions)
      when "o" then object(extensions)
      when "u" then user_load(marks)
      when "U" then user_marshal(extensions)
      when "c", "m", "M" then named(type)
      else raise ArgumentError, "dump format error(0x#{type.ord.to_s(16)})"
      end
    end

    def linked
      index = long
      raise ArgumentError, "dump format error (unlinked)" unless index.between?(0, @objects.size - 1)
      object = @objects[index]
      @proc ? @proc.call(object) : object
    end

    def symbol
      case byte
      when 58 then new_symbol(false)
      when 59 then known_symbol
      when 73
        raise ArgumentError, "dump format error for symbol(0x#{@data.getbyte(@position - 1).to_s(16)})" unless byte == 58
        new_symbol(true)
      else raise ArgumentError, "dump format error for symbol"
      end
    end

    def known_symbol = @symbols[long] || raise(ArgumentError, "bad symbol")

    def new_symbol(marked)
      name = bytes
      index = @symbols.size
      @symbols << nil
      utf8 = name.ascii_only?
      long.times { utf8 = true if symbol == :E; read } if marked
      @symbols[index] = (utf8 ? name.force_encoding("UTF-8") : name).to_sym
    end

    def constant(name)
      name.name.split("::").inject(Object) { |mod, part| mod.const_get(part) }
    rescue NameError
      raise ArgumentError, "undefined class/module #{name}"
    end

    def class_named(name)
      klass = constant(name)
      raise ArgumentError, "#{name} does not refer to class" unless Class === klass
      klass
    end

    def named(type)
      name = bytes.force_encoding("UTF-8")
      index = reserve
      mod = constant(name.to_sym)
      raise ArgumentError, "#{name} does not refer to #{type == "c" ? "class" : "module"}" if type != "M" && (type == "c") != (Class === mod)
      finish(mod, index)
    end

    def with_variables(extensions, user_class)
      marks = {pending: true}
      object = read(marks, extensions, user_class)
      read_variables(object) if marks[:pending]
      marks[:finish] ? marks[:finish].call(object) : object
    end

    def completed(marks, object, index)
      return finish(object, index) unless marks
      marks[:finish] = ->(value) { finish(value, index) }
      object
    end

    def read_variables(object)
      long.times do
        name = symbol
        value = read
        if name == :E || name == :encoding then encode(object, name, value)
        elsif name != :K then object.instance_variable_set(name, value)
        end
      end
    end

    def encode(object, name, value)
      return unless String === object
      object.force_encoding(name == :E ? (value ? "UTF-8" : "US-ASCII") : value)
    end

    def extend_with(object, extensions)
      extensions&.reverse_each { object.extend(it) }
      object
    end

    def user_class_of(marks, extensions)
      klass = class_named(symbol)
      read(marks, extensions, klass)
    end

    def build(user_class, base)
      return base.new if user_class.nil? || user_class == base
      raise ArgumentError, "dump format error (user class)" unless user_class <= base
      user_class.allocate
    end

    def string(marks, extensions, user_class)
      text = bytes
      text = build(user_class, String).replace(text) if user_class
      extend_with(text, extensions)
      @objects << text
      completed(marks, text, @objects.size - 1)
    end

    def regexp(marks, user_class)
      source = bytes
      options = byte
      if marks
        read_variables(source)
        marks.delete(:pending)
      end
      source.force_encoding("UTF-8") if source.encoding != Encoding::BINARY || source.ascii_only?
      index = reserve
      finish((user_class || Regexp).new(source, options), index)
    end

    def array(marks, extensions, user_class)
      size = long
      list = extend_with(build(user_class, Array), extensions)
      @objects << list
      index = @objects.size - 1
      push = Array.instance_method(:push)
      size.times { push.bind_call(list, read) }
      completed(marks, list, index)
    end

    def hash(default, marks, extensions, user_class)
      size = long
      identity = user_class == Hash
      table = extend_with(build(identity ? nil : user_class, Hash), extensions)
      table.compare_by_identity if identity
      @objects << table
      index = @objects.size - 1
      store = Hash.instance_method(:store)
      size.times { key = read; store.bind_call(table, key, read) }
      table.default = read if default
      completed(marks, table, index)
    end

    def bignum
      negative = byte == 45
      value = 0
      take(long * 2).unpack("v*").each_with_index { |short, index| value |= short << (16 * index) }
      index = reserve
      finish(negative ? -value : value, index)
    end

    def float(text)
      case text
      when "nan" then Float::NAN
      when "inf" then Float::INFINITY
      when "-inf" then -Float::INFINITY
      else text.to_f
      end
    end

    def structure(marks, extensions)
      klass = class_named(symbol)
      index = reserve
      size = long
      if klass <= Struct
        object = klass.allocate
        Struct.instance_method(:initialize).bind_call(object)
        @objects[index] = extend_with(object, extensions)
        members = klass.members
        size.times do |position|
          name = symbol
          raise TypeError, "struct #{klass} not compatible (:#{name} for :#{members[position]})" unless members[position] == name
          object[position] = read
        end
      else
        object = klass.allocate
        @objects[index] = object
        values = {}
        size.times { name = symbol; values[name] = read }
        Data.instance_method(:initialize).bind_call(object, **values)
      end
      completed(marks, object, index)
    end

    def object(extensions)
      klass = class_named(symbol)
      index = reserve
      return finish(range(klass), index) if klass <= Range
      object = extend_with(klass.allocate, extensions)
      @objects[index] = object
      long.times do
        name = symbol
        value = read
        if name.start_with?("@")
          Set === object && name == :@hash ? Set.instance_method(:initialize).bind_call(object, value.keys) : object.instance_variable_set(name, value)
        elsif Exception === object
          name == :mesg ? Exception.instance_method(:initialize).bind_call(object, *value) : name == :bt && value && object.set_backtrace(value)
        end
      end
      finish(object, index)
    end

    def range(klass)
      parts = {}
      long.times { name = symbol; parts[name] = read }
      klass.new(parts[:begin], parts[:end], parts[:excl])
    end

    def user_load(marks)
      klass = class_named(symbol)
      data = bytes
      extra = {}
      if marks
        marks.delete(:pending)
        long.times do
          name = symbol
          value = read
          klass <= Time ? extra[name] = value : name == :E || name == :encoding ? encode(data, name, value) : data.instance_variable_set(name, value)
        end
      end
      if klass <= Time && klass.method(:_load).owner == Time.singleton_class
        object = time(klass, data, extra)
      else
        raise TypeError, "class #{klass} needs to have method '_load'" unless klass.respond_to?(:_load, true)
        object = klass.__send__(:_load, data)
      end
      finish(object, reserve)
    end

    def time(klass, data, extra)
      high, low = data.unpack("V2")
      return klass.at(high, low) if high & 1 << 31 == 0
      seconds = Time.utc((high >> 14 & 0xffff) + 1900, (high >> 10 & 15) + 1, high >> 5 & 31, high & 31, low >> 26 & 63, low >> 20 & 63).to_i
      microseconds = low & 0xfffff
      time = klass.at(seconds, extra[:nano_num] ? microseconds * 1000 + Rational(extra[:nano_num], extra[:nano_den] || 1) : microseconds * 1000, :nsec)
      time = high & 1 << 30 != 0 ? time.utc : extra[:offset] && extra[:offset] != time.utc_offset ? time.localtime(extra[:offset]) : time
      extra.each { |name, value| time.instance_variable_set(name, value) if name.start_with?("@") }
      time
    end

    def user_marshal(extensions)
      klass = class_named(symbol)
      index = reserve
      if klass == Rational || klass == Complex
        parts = read
        return finish(klass == Rational ? Rational(*parts) : Complex(*parts), index)
      end
      object = extend_with(klass.allocate, extensions)
      @objects[index] = object
      data = read
      raise TypeError, "instance of #{klass} needs to have method 'marshal_load'" unless object.respond_to?(:marshal_load, true)
      object.__send__(:marshal_load, data)
      finish(object, index)
    end
  end

  class StreamLoader < Loader
    def initialize(io)
      io.binmode if io.respond_to?(:binmode)
      @io = io
      @data = "".b
      @position = 0
    end

    private

    def byte
      value = @io.getbyte
      raise EOFError, "end of file reached" unless value || @started
      raise ArgumentError, "marshal data too short" unless value
      @started = true
      value
    end

    def take(size)
      return "".b if size == 0
      part = @io.read(size)
      raise ArgumentError, "marshal data too short" unless part && part.bytesize == size
      part.b
    end
  end

  Time.define_singleton_method(:_load) { |data| Loader.allocate.__send__(:time, self, data, {}) }
  Time.singleton_class.__send__(:private, :_load)

  private_constant :Text, :Dumper, :Loader, :StreamLoader
end
