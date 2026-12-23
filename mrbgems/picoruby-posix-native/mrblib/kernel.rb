module Kernel
  private

  def select(*args) = IO.select(*args)

  module_function :Pathname, :autoload, :autoload?, :load, :select, :system, :trap
end
