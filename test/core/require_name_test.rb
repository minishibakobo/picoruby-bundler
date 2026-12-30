require_relative "check"
$require_name = []
FIRST, SECOND = %w[first second].map { File.join(File.realpath(__dir__), "require_name_fixtures", it) }

check("a file by its name", [true, [:first]]) { $LOAD_PATH.unshift(FIRST); [require("below/named"), $require_name] }
check("another file of that name in front of it is not loaded", [false, false, [:first]]) { $LOAD_PATH.unshift(SECOND); [require("below/named"), require("below/named.rb"), $require_name] }
check("the other file is loaded when the directory of the first is no longer searched", [true, [:first, :second]]) { $LOAD_PATH.delete(FIRST); [require("below/named"), $require_name] }

check_finish
