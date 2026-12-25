CRubyFeatures.register("coverage.so") do
  module Coverage
    @state = :idle

    class << self
      def setup(*)
        raise "coverage measurement is already setup" unless @state == :idle
        warn "coverage: PicoRuby does not measure coverage, the result is empty"
        @state = :suspended
        nil
      end

      def start(...)
        setup(...) if @state == :idle
        resume if @state == :suspended
      end

      def resume
        raise "coverage measurement is not set up yet" if @state == :idle
        @state = :running
        nil
      end

      def suspend
        raise "coverage measurement is not running" unless @state == :running
        @state = :suspended
        nil
      end

      def peek_result
        raise "coverage measurement is not enabled" if @state == :idle
        {}
      end

      def result(stop: true, clear: true)
        result = peek_result
        @state = :idle if stop
        result
      end

      def running? = @state == :running

      def supported?(_mode) = false
    end
  end
end
