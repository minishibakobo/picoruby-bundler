class Exception
  alias __backtrace_locations_of_vm backtrace_locations

  def backtrace_locations
    return @__backtrace_locations || __backtrace_locations_of_vm if frozen?
    @__backtrace_locations ||= __backtrace_locations_of_vm
  end
end

class Thread::Backtrace::Location
  def base_label = label.sub(/\Ablock (?:\(\d+ levels\) )?in /, "").sub(/\A[^<].*[#.](?=.)/, "")
end
