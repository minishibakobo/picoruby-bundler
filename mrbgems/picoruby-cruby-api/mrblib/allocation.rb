module CRubyApiAllocation
  def new(...)
    object = allocate
    object.__send__(:initialize, ...)
    object
  end
end
