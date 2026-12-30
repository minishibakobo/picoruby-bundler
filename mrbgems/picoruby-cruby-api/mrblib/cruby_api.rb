module CRubyApi
  def self.ended_thread = Thread.new {}

  def self.new_with_keywords(klass, arguments, options) = Class.instance_method(:new).bind_call(klass, *arguments, **options)

  def self.path_to_class(path)
    found = Object.const_get(path)
    raise TypeError, "#{path} does not refer to class/module" unless Module === found
    found
  rescue NameError
    raise ArgumentError, "undefined class/module #{path}"
  end

  def self.encoding_name(name)
    Encoding.find(name).name
  rescue ArgumentError
    nil
  end

  def self.others? = Thread.__on_task? && Thread.list.size > 1

  def self.run_others(descriptor)
    thread = Thread.current
    IOWatch.start(thread, [descriptor], [])
    Thread.__run_others
  ensure
    IOWatch.stop(thread)
  end

  def self.library_of(feature) = CRubyExtensions.find(feature)
end

module CRubyApi
  def self.describe(cache)
    path = File.join(cache, digest, "functions")
    unless File.file?(path)
      make_directory(File.dirname(path))
      File.write("#{path}.#{Process.pid}", exports.join("\n"))
      File.rename("#{path}.#{Process.pid}", path)
    end
    digest
  end

  def self.make_directory(path)
    return if File.directory?(path)
    make_directory(File.dirname(path))
    Dir.mkdir(path)
  rescue Errno::EEXIST
    raise unless File.directory?(path)
  end

  def self.provides?(feature) = [feature, "#{feature}.so"].any? { $LOADED_FEATURES.include?(it) || !Kernel.__send__(:extern, it).nil? }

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

  def self.on_raise(_point) = raise(NotImplementedError, "PicoRuby has no trace point for a raise")
end
