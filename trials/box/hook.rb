# hook.rb : a file that require finds as .so is opened in the box
require "box"
module Kernel
  BOXED = {}
  alias __plain_require require
  def require(name)
    unless name.end_with?(".rb")
      file = name.end_with?(".so") ? name : "#{name}.so"
      found = file.start_with?("/") ? file : $LOAD_PATH.map { |d| File.join(d, file) }.find { |f| File.file?(f) }
      plain = !name.end_with?(".so") && !name.start_with?("/") && $LOAD_PATH.any? { |d| File.file?(File.join(d, "#{name}.rb")) }
      if found && File.file?(found) && !plain
        return false if BOXED[found]
        BOXED[found] = Box.open(ENV["CR"], ENV["WIRE"] + "/world.rb"); BOXED[found].load(found); return true
      end
    end
    __plain_require(name)
  end
end
