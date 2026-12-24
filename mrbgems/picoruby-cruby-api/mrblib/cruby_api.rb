module CRubyApi
  def self.ended_thread = Thread.new {}

  def self.new_with_keywords(klass, options)
    klass.new(**options)
  end

  def self.path_to_class(path)
    found = Object.const_get(path)
    raise TypeError, "#{path} does not refer to class/module" unless Module === found
    found
  rescue NameError
    raise ArgumentError, "undefined class/module #{path}"
  end

  def self.coerce_compare(left, right, name)
    return nil unless right.respond_to?(:coerce)
    left, right = right.coerce(left)
    left.__send__(name, right)
  end

  def self.warning(message, category)
    warn_always(message, category) if $VERBOSE
  end

  def self.warn_always(message, category)
    return if $VERBOSE.nil? || category && !Warning[category]
    location = caller_locations(1, 1)&.first
    warn(location ? "#{location.path}:#{location.lineno}: warning: #{message}" : "warning: #{message}")
  end
end
