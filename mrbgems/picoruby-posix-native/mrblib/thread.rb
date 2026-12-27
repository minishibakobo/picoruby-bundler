class Thread
  Monitor = ::Monitor

  alias __thread_variable_set thread_variable_set

  def thread_variable_set(key, value)
    value.nil? ? @vars.delete(key.to_sym) : __thread_variable_set(key, value)
    value
  end
end
