require_relative "check"

check("json is not in $LOADED_FEATURES after boot", []) { $LOADED_FEATURES.grep(/(\A|\/)json(\/|\.rb\z|\z)/) }


check_finish
