module CRubyApi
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

  def self.warning(message, category)
    return unless $VERBOSE
    return if category && !Warning[category]
    location = caller_locations(1, 1)&.first
    warn(location ? "#{location.path}:#{location.lineno}: warning: #{message}" : "warning: #{message}")
  end
end
