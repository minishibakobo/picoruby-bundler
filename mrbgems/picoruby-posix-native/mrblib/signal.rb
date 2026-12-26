class SignalException
  attr_reader :signo

  def initialize(signal, message = nil)
    @signo = Integer === signal ? signal : Signal.list[signal.to_s.delete_prefix("SIG")]
    raise ArgumentError, "unsupported signal 'SIG#{signal.to_s.delete_prefix("SIG")}'" unless @signo
    super(message || "SIG#{Signal.signame(@signo)}")
  end

  def signm = message
end

class Interrupt
  def initialize(message = "Interrupt") = super(2, message)
end

module Signal
  RAISING = %w[HUP QUIT USR1 USR2 TERM].filter_map { list[it] }.freeze
  RESERVED = %w[SEGV BUS ILL FPE VTALRM].freeze
  UNCATCHABLE = %w[KILL STOP].freeze
  BROKEN_PIPE = list["PIPE"]

  class << self
    alias __trap_interrupt trap

    def trap(signal, command = nil, &block)
      number = __number(signal)
      command = command.to_s if Symbol === command
      command = "DEFAULT" if command == "-"
      return __trap_interrupt(signal, command, &block) if number == 0
      return __trap_inherited_interrupt(command || block, __trap_interrupt(signal, command, &block)) if number == list["INT"]
      name = signame(number)
      Kernel.raise ArgumentError, "can't trap reserved signal: SIG#{name}" if RESERVED.include?(name)
      Kernel.raise Errno::EINVAL, "SIG#{name}" if UNCATCHABLE.include?(name)
      handler = command || block
      mode = __sigint_mode(handler)
      Kernel.raise ArgumentError, "wrong trap - #{handler}" if mode.nil?
      default = %w[DEFAULT SIG_DFL].include?(handler)
      mode = number == BROKEN_PIPE ? nil : RAISING.include?(number) if default
      previous = HANDLERS.fetch(number) { "DEFAULT" unless number == BROKEN_PIPE }
      HANDLERS[number] = default && number == BROKEN_PIPE ? nil : handler
      PosixNative.trap(number, mode)
      previous
    end

    def __trap_inherited_interrupt(handler, previous)
      return previous if __sigint_mode(handler) != true || Machine.__trap_sigint(true)
      PosixNative.trap(list["INT"], false)
      Machine.__trap_sigint(true)
      previous
    end

    def __number(signal)
      if Integer === signal
        Kernel.raise ArgumentError, "invalid signal number (#{signal})" unless signal == 0 || signame(signal)
        return signal
      end
      name = signal.to_s.delete_prefix("SIG")
      list[name] || Kernel.raise(ArgumentError, "unsupported signal 'SIG#{name}'")
    end

    def __deliver(number)
      handler = HANDLERS[number]
      return handler.call(number) if Proc === handler
      Kernel.exit if handler == "EXIT"
      Kernel.raise SignalException.new(number)
    end

    def __run
      number = PosixNative.instance_variable_get(:@__signals_caught).shift
      main = Task.get("main")
      held = main if main && main.status != "SUSPENDED"
      held&.suspend
      begin
        __deliver(number)
      rescue Exception => error
        Kernel.raise error unless main&.raise(error)
      ensure
        held&.resume
      end
    end
  end
end

PosixNative.instance_variable_set(:@__signals_caught, [])
PosixNative.instance_variable_set(:@__signal_runner, Proc.new { Signal.__run })
PosixNative.trap(Signal::BROKEN_PIPE, nil)
Signal::RAISING.each { PosixNative.trap(it, true, true) }
