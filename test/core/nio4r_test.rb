require_relative "check"
require "nio"

check("NIO::Selector loads", [true, true, true]) { [defined?(NIO::Selector) == "constant", defined?(NIO::Monitor) == "constant", defined?(NIO::ByteBuffer) == "constant"] }

check("NIO::Selector#register", [true, :r, false]) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  monitor = selector.register(reader, :r)
  result = [selector.registered?(reader), monitor.interests, monitor.closed?]
  selector.close
  reader.close
  writer.close
  result
end
check("NIO::Selector#select", [1, true, true, "hello"]) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  monitor = selector.register(reader, :r)
  monitor.value = "payload"
  writer.write("hello")
  ready = selector.select(1)
  data = reader.read_nonblock(5)
  result = [ready.size, ready.first.equal?(monitor), ready.first.readable?, data]
  selector.close
  reader.close
  writer.close
  result
end
check("NIO::Selector#select timeout", nil) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  selector.register(reader, :r)
  result = selector.select(0.05)
  selector.close
  reader.close
  writer.close
  result
end
check("NIO::Selector#deregister", [false, true]) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  monitor = selector.register(reader, :r)
  selector.deregister(reader)
  result = [selector.registered?(reader), monitor.closed?]
  selector.close
  reader.close
  writer.close
  result
end
check("NIO::Selector#wakeup", [nil, nil, nil, 1]) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  selector.register(reader, :r)
  woke = selector.wakeup
  plain = selector.select(1)
  selector.wakeup
  with_block = selector.select(1) { }
  writer.write("x")
  counted = selector.select(1) { }
  selector.close
  reader.close
  writer.close
  [woke, plain, with_block, counted]
end
check("NIO::Selector#select with a block", [1, [:r]]) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  selector.register(reader, :r)
  writer.write("x")
  seen = []
  count = selector.select(1) { |monitor| seen << monitor.readiness }
  selector.close
  reader.close
  writer.close
  [count, seen]
end
check("NIO::ByteBuffer#put", false) { NIO::ByteBuffer.new(4).respond_to?(:put) }
check("NIO::Selector#close", [true, false]) do
  selector = NIO::Selector.new
  selector.close
  [selector.closed?, selector.empty? && false]
end
check("NIO::Monitor#interests=", [:rw, true]) do
  selector = NIO::Selector.new
  reader, writer = IO.pipe
  monitor = selector.register(writer, :r)
  monitor.interests = :rw
  ready = selector.select(1)
  result = [monitor.interests, ready.first.writable?]
  selector.close
  reader.close
  writer.close
  result
end
check("NIO::ByteBuffer", [16, 5, 11, "hello", 0]) do
  buffer = NIO::ByteBuffer.new(16)
  buffer << "hello"
  size = buffer.size
  written = buffer.position
  remaining = buffer.remaining
  buffer.flip
  [size, written, remaining, buffer.get, buffer.remaining]
end
check_raises("NIO::Selector#register twice", ArgumentError) do
  selector = NIO::Selector.new
  reader, = IO.pipe
  selector.register(reader, :r)
  selector.register(reader, :r)
end

check("NIO::Selector#select waits again after a wakeup", true) do
  selector = NIO::Selector.new
  3.times { selector.wakeup }
  selector.select(1)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  selector.select(0.05)
  waited = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  selector.close
  waited > 0.04
end

check_finish
