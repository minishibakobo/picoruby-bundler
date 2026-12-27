module CRubyCoreExit
  EXIT = Kernel.instance_method(:exit)

  def self.error(*args)
    EXIT.bind_call(Kernel, true)
  rescue SystemExit => error
    error.__send__(:initialize, *args)
    error
  end
end

class SystemExit
  def self.new(*args) = equal?(SystemExit) ? CRubyCoreExit.error(*args) : super

  singleton_class.alias_method :exception, :new
end

module Kernel
  alias __exit_bang_engine exit!

  def exit(status = true) = raise(SystemExit.new(status, "exit"))

  def exit!(status = false) = __exit_bang_engine(status)

  def abort(message = nil)
    text = message || $!&.full_message
    $stderr.puts(text) if text
    raise SystemExit.new(1, message || "exit")
  end

  module_function :exit, :exit!, :abort
end

module Process
  def self.argv0 = @argv0 ||= $0.dup.freeze

  %i[exit exit! abort].each { |name| define_singleton_method(name) { |*args| Kernel.__send__(name, *args) } }
end
