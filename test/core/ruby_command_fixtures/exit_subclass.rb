class RubyCommandExit < SystemExit
end
raise RubyCommandExit.new(3)
