module CRubyCoreRaise
  class << self
    attr_accessor :on_raise
  end

  def self.exception_from(args)
    first, message, trace = args
    case args
    in [] then return $! || RuntimeError.new("")
    in [String] then return RuntimeError.new(first)
    in [_, _, _, _, *] then return ArgumentError.new("wrong number of arguments (given #{args.size}, expected 0..3)")
    else return TypeError.new("exception class/object expected") unless first.respond_to?(:exception)
    end
    made = args.size == 1 ? first.exception : first.exception(message)
    return TypeError.new("exception object expected") unless Exception === made
    made.set_backtrace(trace) if trace
    made
  end
end

module Kernel
  alias __raise_without_backtrace raise

  def raise(*args, **opts)
    extra = opts.except(:cause)
    args << extra unless extra.empty?
    cause = opts.slice(:cause)
    if args.empty? && !cause.empty?
      cause = {}
      args << ArgumentError.new("only cause is given with no arguments")
    end
    exc = CRubyCoreRaise.exception_from(args)
    CRubyCoreRaise.on_raise&.call(exc)
    __raise_without_backtrace(exc, **cause)
  end

  module_function :raise
end
