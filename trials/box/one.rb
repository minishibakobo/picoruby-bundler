$LOAD_PATH.unshift ENV["WIRE"]; require "box"; b = Box.open(ENV["CR"], ENV["WIRE"] + "/world.rb")
begin; n = b.load(ENV["SO"]); puts "ok #{n} classes and modules, #{b.mirrored.size} new"; rescue Exception => e; puts "NO #{e.class} #{e.message[0, 130]}"; end
