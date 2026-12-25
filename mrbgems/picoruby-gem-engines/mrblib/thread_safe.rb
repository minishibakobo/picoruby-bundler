CRubyFeatures.register("thread_safe") do
  Object.const_set(:ThreadSafe, Module.new).const_set(:RUBY_ENGINE, "ruby")
  load(CRubyFeatures.file("thread_safe"))
end
