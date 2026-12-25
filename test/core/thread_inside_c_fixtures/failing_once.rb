$loads_of_failing_once = $loads_of_failing_once.to_i + 1
sleep 0.02
raise "once" if $loads_of_failing_once == 1
