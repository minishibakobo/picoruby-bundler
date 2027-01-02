def m(n) = (t = Process.clock_gettime(Process::CLOCK_MONOTONIC); yield; $stderr.puts "#{n} #{((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t) * 1000).round}ms")
if defined?(MessagePack)
  m("5000 small trips") { 5000.times { |i| MessagePack.unpack(MessagePack.pack([i, "a"])) } }
  big = (1..50_000).map { |i| { "id" => i, "n" => "x#{i}" } }; m("one big trip") { MessagePack.unpack(MessagePack.pack(big)).size }
else
  m("20000 additions") { a = BigDecimal("0"); o = BigDecimal("1.1"); 20_000.times { a += o }; puts a.to_s }
end
