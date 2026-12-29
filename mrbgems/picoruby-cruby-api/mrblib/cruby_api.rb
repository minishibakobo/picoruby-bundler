module CRubyApi
  def self.ended_thread = Thread.new {}

  def self.new_with_keywords(klass, arguments, options) = klass.new(*arguments, **options)

  def self.call(receiver, name, arguments, keywords, block)
    options = keywords ? arguments.pop : {}
    receiver.__send__(name, *arguments, **options, &block)
  end

  def self.evaluate(code) = eval(code, TOPLEVEL_BINDING)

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

  def self.ascii_only(symbol) = symbol.to_s.ascii_only?

  def self.encoding_name(name)
    Encoding.find(name).name
  rescue ArgumentError
    nil
  end

  def self.encoding_of(object)
    case object
    when Encoding then object.name
    when Regexp then object.encoding.name
    when IO then (object.external_encoding || Encoding.default_external).name
    end
  end

  # events and the answer are bits: 1 to read, 2 for urgent data, 4 to write
  def self.wait_for(descriptor, events, timeout)
    io = IO.for_fd(descriptor, autoclose: false)
    ready = IO.select(events & 1 == 0 ? nil : [io], events & 4 == 0 ? nil : [io], events & 2 == 0 ? nil : [io], timeout) or return false
    (ready[0].empty? ? 0 : 1) | (ready[1].empty? ? 0 : 4) | (ready[2].empty? ? 0 : 2)
  end

  # Whether other threads can run while this one waits. While PicoRuby ends, no thread runs.
  def self.others? = Thread.__on_task? && Thread.list.size > 1

  # The other threads take a turn, or all wait until the descriptor has something to read
  def self.run_others(descriptor)
    thread = Thread.current
    IOWatch.start(thread, [descriptor], [])
    Thread.__run_others(true)
  ensure
    IOWatch.stop(thread)
  end

  def self.library_of(feature) = CRubyExtensions.find(feature)
end

module CRubyApi
  @on_raise = {}

  # Writes down for the builds what the functions are, in the directory of the extensions for this C API, and answers its digest
  def self.describe(cache)
    path = File.join(cache, digest, "functions")
    unless File.file?(path)
      require "fileutils"
      FileUtils.mkdir_p(File.dirname(path))
      File.write("#{path}.#{Process.pid}", exports.join("\n"))
      File.rename("#{path}.#{Process.pid}", path)
    end
    digest
  end

  # Whether PicoRuby has the feature itself and needs no extension for it
  def self.provides?(feature) = [feature, "#{feature}.so"].any? { CRubyFeatures::LOADERS.key?(it) || $LOADED_FEATURES.include?(it) || !Kernel.__send__(:extern, it).nil? }

  # The locations below the C function, and the binding of each that has one. A binding whose location mruby leaves out stands beside nil.
  def self.frames
    locations = caller_locations(0).to_a
    frames = []
    FrameBindings.current.each do |binding|
      if (index = locations.index { frame_of?(it, binding) })
        frames.concat(locations.shift(index).map { [it, nil] }) << [locations.shift, binding]
      else
        frames << [nil, binding]
      end
    end
    frames.concat(locations.map { [it, nil] })
    [frames.map(&:first), frames.map(&:last)]
  end

  def self.frame_of?(location, binding)
    return false unless binding.source_location == [location.path, location.lineno]
    method = binding.eval("__method__")
    method.nil? || location.base_label.end_with?(method.to_s)
  end

  def self.on_raise(point, &block)
    @on_raise[point] = block
    CRubyCoreRaise.on_raise = method(:raised)
  end

  def self.off_raise(point)
    @on_raise.delete(point)
    CRubyCoreRaise.on_raise = nil if @on_raise.empty?
  end

  # As in CRuby, a trace point sees nothing of what happens while one runs
  def self.raised(exception)
    return if @tracing || exception.frozen?
    @tracing = true
    begin
      @on_raise.each_value { it.call(exception) }
    ensure
      @tracing = false
    end
  end
end
