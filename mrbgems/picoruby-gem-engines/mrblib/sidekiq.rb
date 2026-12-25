CRubyFeatures.register("sidekiq/redis_connection") do
  Object.const_set(:Sidekiq, Module.new) unless defined?(Sidekiq)
  main = Module.new { def self.current = self; def self.main = self }
  Sidekiq.const_set(:RedisConnection, Module.new).const_set(:Ractor, main)
  load(CRubyFeatures.file("sidekiq/redis_connection"))
end
