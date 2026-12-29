require "probe"

def try(name)
  puts "#{name}: #{yield.inspect}"
rescue Exception => error
  puts "#{name}: raised #{error.class}: #{error.message}"
end

class Money
  def initialize(number) = @number = number
  def coerce(other) = [other, @number]
end

try("sets") { Probe.sets }
try("coerce") { Probe.coerce(1, Money.new(2)) }
try("coerce nil") { Probe.coerce(1, nil) }
try("coerce string") { Probe.coerce(1, "a") }
try("relop") { Probe.relop(1, Money.new(2)) }
try("relop string") { Probe.relop(1, "a") }
try("frozen") { Probe.frozen("a") }
try("frozen2") { Probe.frozen2 }
try("update") { Probe.update(+"abcd") }
try("splat") { Probe.splat([1, 2]) { |a, b| [b, a] } }
try("names") { Probe.names }
try("provide") { Probe.provide }
try("quit") { Probe.quit }
try("version") { Probe.version }
reader, writer = IO.pipe
try("maybe") { Probe.maybe(writer) }
try("descriptors") { Probe.descriptors(reader) }
writer.write("a")
try("descriptors ready") { Probe.descriptors(reader) }
try("locks") { Probe.locks }
try("garbage") { Probe.garbage(100_000) }
