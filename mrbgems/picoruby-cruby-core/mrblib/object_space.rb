class << GC
  alias __start start

  def start(full_mark: true, immediate_mark: true, immediate_sweep: true) = __start
end

module ObjectSpace
  def garbage_collect(full_mark: true, immediate_sweep: true, **unknown)
    unless unknown.empty?
      raise ArgumentError, "unknown keyword#{unknown.size == 1 ? "" : "s"}: #{unknown.keys.map { it.inspect }.join(", ")}", caller(0)
    end
    GC.start
    nil
  end

  module_function :garbage_collect
end

CRubyFeatures.register("objspace.so") do
  %i[_dump _dump_all _dump_shapes].each do |name|
    ObjectSpace.define_singleton_method(name) { |*| raise NotImplementedError, "ObjectSpace.#{name.to_s.delete_prefix("_")} is not implemented on PicoRuby" }
  end
end
