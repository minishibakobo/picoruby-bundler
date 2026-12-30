require "nio"
selector = NIO::Selector.new
reader, writer = IO.pipe
monitor = selector.register(reader, :r)
monitor.value = :pipe
p monitor.interests, selector.registered?(reader), selector.select(0)
writer << "hello"
selector.select(1) { |ready| p ready.value, ready.readable?, ready.io.read_nonblock(5) }
Thread.new { sleep 0.05; selector.wakeup }
p selector.select(5)
p selector.deregister(reader).class, selector.empty?
selector.close
p selector.closed?
buffer = NIO::ByteBuffer.new(16)
buffer << "abc" << "def"
buffer.flip
p buffer.get(3), buffer.remaining, buffer.get, buffer.capacity
