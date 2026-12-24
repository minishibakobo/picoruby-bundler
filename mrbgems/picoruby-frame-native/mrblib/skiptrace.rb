module FrameBindings
  WRITTEN_IN_RUBY = {}
  private_constant :WRITTEN_IN_RUBY

  def self.current = without_core_methods(FrameNative.bindings)

  def self.without_core_methods(bindings)
    bindings.reject do |binding|
      path = binding.source_location.to_a[0].to_s
      WRITTEN_IN_RUBY[path] = core_method_file?(path) unless WRITTEN_IN_RUBY.key?(path)
      WRITTEN_IN_RUBY[path]
    end
  end

  def self.core_method_file?(path) = path.empty? || (path.end_with?(".rb") && !path.include?("/") && !File.exist?(path))

  def self.record(exception)
    return if exception.frozen? || exception.instance_variable_defined?(:@__bindings)
    exception.instance_variable_set(:@__bindings, FrameNative.bindings)
  end
end

CRubyFeatures.register("skiptrace/location") do
  load(CRubyFeatures.file("skiptrace/location"))
  Skiptrace.define_singleton_method(:current_bindings) { FrameBindings.current }
  Exception.define_method(:bindings) { @__bindings ? FrameBindings.without_core_methods(@__bindings) : [] }
  CRubyCoreRaise.on_raise = FrameBindings.method(:record)
end
