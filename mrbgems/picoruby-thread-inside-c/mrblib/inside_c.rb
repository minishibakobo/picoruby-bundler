class Thread
  class << self
    alias __pop_outside_c __pop

    def __pop(queue, timeout_ms = nil)
      return __pop_outside_c(queue, timeout_ms) unless __inside_c?
      start = Task.tick
      while queue.empty? && !queue.closed?
        return nil if timeout_ms && __expired?([start, timeout_ms])
        __run_others(!timeout_ms.nil?)
      end
      queue.empty? ? nil : queue.pop(true)
    end

    alias __kernel_sleep_outside_c __kernel_sleep

    # A block that a C function calls gives way in sleep too
    def __kernel_sleep(args)
      return __kernel_sleep_outside_c(args) unless args.size < 2 && __on_task? && __inside_c?
      start = Task.tick
      __sleep(args[0])
      __seconds_since(start)
    end
  end

  alias __join_outside_c join

  def join(limit = nil)
    if limit.nil? && Thread.__on_task? && Thread.__inside_c? && !equal?(Thread.current) && !equal?(Thread.main)
      Thread.__run_others(false) until __done?
    end
    __join_outside_c(limit)
  end
end
