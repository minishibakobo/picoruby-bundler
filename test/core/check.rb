if ENV["PICO_SETUP"]
  load ENV["PICO_SETUP"]
end

if ENV["PICO_LOAD_PATH"]
  ENV["PICO_LOAD_PATH"].split(":").each { |dir| $LOAD_PATH << dir }
end

$check_failures = 0
$checks_run = 0

def check(label, expected)
  $checks_run += 1
  actual = yield
  if expected.inspect == actual.inspect
    puts "ok #{label}"
  else
    puts "NG #{label}: expected #{expected.inspect} got #{actual.inspect}"
    $check_failures += 1
  end
rescue Exception => e
  puts "NG #{label}: raised #{e.class}: #{e.message}"
  $check_failures += 1
end

def check_raises(label, klass, message = nil)
  $checks_run += 1
  yield
  puts "NG #{label}: nothing raised"
  $check_failures += 1
rescue Exception => e
  if e.class == klass && (message.nil? || e.message == message)
    puts "ok #{label}"
  else
    puts "NG #{label}: expected #{klass} #{message.inspect} got #{e.class} #{e.message.inspect}"
    $check_failures += 1
  end
end

def observe(label)
  $checks_run += 1
  result = begin
    yield.inspect
  rescue SystemCallError => e
    "raised #{e.class}"
  rescue Exception => e
    "raised #{e.class}: #{e.message}"
  end
  puts "ok #{label}"
  puts "  #{result}"
end

def check_count = puts("checks #{$checks_run}")

def check_finish
  check_count
  exit($check_failures == 0 ? 0 : 1)
end
