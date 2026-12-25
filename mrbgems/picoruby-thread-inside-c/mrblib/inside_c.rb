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
  end

  alias __join_outside_c join

  def join(limit = nil)
    if limit.nil? && Thread.__on_task? && Thread.__inside_c? && !equal?(Thread.current) && !equal?(Thread.main)
      Thread.__run_others(false) until __done?
    end
    __join_outside_c(limit)
  end
end
