$require_threads_failed = $require_threads_failed.to_i + 1
sleep 0.1
raise IOError if $require_threads_failed == 1
