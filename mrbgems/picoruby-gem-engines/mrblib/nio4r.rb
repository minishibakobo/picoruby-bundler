module NIO4REngine
  module Wakeup
    def read(_size) = read_nonblock(4096, exception: false)
  end

  module Selector
    def initialize(...)
      super
      @wakeup.extend(Wakeup)
    end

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
