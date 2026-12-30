def fail_in(value) = raise(IOError, value)
at_exit { print "at_exit "; $stdout.flush }
fail_in("uncaught")
