class << IO
  def select(read, write = nil, except = nil, timeout = nil)
    unless Thread.__parkable? && (timeout.nil? || (Numeric === timeout && timeout >= 0 && timeout < 2_147_483))
      return __task_select(read, write, except, timeout)
    end
    deadline = timeout && Thread.__deadline(timeout)
    while true
      ready = __task_select(read, write, except, 0)
      return ready if ready && ready.any? { !it.empty? }
      return nil if deadline && Thread.__expired?(deadline)
      thread = Thread.current
      begin
        IOWatch.start(thread, (read || []).map(&:fileno), (write || []).map(&:fileno))
        Thread.__sleep_ms(1)
      ensure
        IOWatch.stop(thread)
      end
    end
  end
end
