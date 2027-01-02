$LOAD_PATH.unshift ENV["WIRE"]; require "box"; b = Box.open(ENV["CR"], ENV["WIRE"] + "/world.rb"); b.load(ENV["SO"])
x = BigDecimal("1"); puts "start #{b.ask("count")}"; 20_000.times { |i| x + i }; GC.start; x + 1; puts "after 20000 #{b.ask("count")}"
