module CRubyCoreErrno
  def self.string(value) = value.nil? ? nil : CRubyCoreConvert.string(value)
end

class Exception
  alias __exception_initialize initialize
end

class SystemCallError
  alias __system_call_error_initialize initialize

  def initialize(*args)
    if self.class != SystemCallError && self.class.constants.include?(:Errno)
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 0..2)" if args.size > 2
      message = CRubyCoreErrno.string(args[0])
      func = args[1]
      text = SystemCallError.new(self.class::Errno).message
      text += " @ #{func}" if func && message
      text += " - #{message}" if message
      __exception_initialize(text)
    else
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..3)" if args.empty? || args.size > 3
      __system_call_error_initialize(*args.first(2))
      number = args.size == 1 ? args[0] : args[1]
      if defined?(PosixNative) && Integer === number && self.message.start_with?("Unknown error: ")
        text = PosixNative.strerror(number)
        text += " - #{CRubyCoreErrno.string(args[0])}" unless args.size == 1 || args[0].nil?
        __exception_initialize(text)
      end
      func = args[2]
      if func && !args[0].nil? && !args[1].nil?
        __exception_initialize("#{SystemCallError.new(args[1]).message} @ #{func} - #{args[0]}")
      end
    end
  end
end
