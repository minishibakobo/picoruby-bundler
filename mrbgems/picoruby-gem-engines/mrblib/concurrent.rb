CRubyFeatures.register("concurrent/utility/engine") do
  load(CRubyFeatures.file("concurrent/utility/engine"))
  Concurrent::Utility::EngineDetector.define_method(:on_cruby?) { true }
end
