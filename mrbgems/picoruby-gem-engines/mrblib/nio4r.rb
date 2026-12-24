module NIO4REngine
  module Selector
    def select(timeout = nil, &block)
      result = super
      result == 0 || result == [] ? nil : result
    end
  end
end

CRubyFeatures.register("nio4r_ext") do
  %w[nio/monitor nio/selector nio/bytebuffer].each { require it }
  NIO::Selector.prepend(NIO4REngine::Selector)
  NIO::ByteBuffer.class_eval do
    alias_method :size, :capacity
    undef_method :put
  end
end
