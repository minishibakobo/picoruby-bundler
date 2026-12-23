module CRubyCoreRaise
  BACKTRACE_MESSAGE = "backtrace must be an Array of String or an Array of Thread::Backtrace::Location"

  class << self
    attr_accessor :on_raise
  end

  def self.locations?(trace) = Array === trace && !trace.empty? && trace.all? { Thread::Backtrace::Location === it }

  def self.backtrace_error(trace)
    return nil if String === trace
    return nil if Array === trace && (trace.all? { String === it } || locations?(trace))
    TypeError.new(BACKTRACE_MESSAGE)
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
    error = trace && backtrace_error(trace)
    made.set_backtrace(trace) if trace && !error
    error || made
  end
end

class Exception
  alias __set_backtrace_of_array set_backtrace

  def set_backtrace(trace)
    return nil if trace.nil?
    error = CRubyCoreRaise.backtrace_error(trace)
    raise error if error
    locations = CRubyCoreRaise.locations?(trace)
    @__backtrace_locations = locations ? trace : backtrace_locations
    __set_backtrace_of_array(locations ? trace.map(&:to_s) : Array(trace))
  end

  def instance_variables = super - %i[@__backtrace_locations @__bindings]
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

  alias fail raise

  module_function :raise, :fail
end
