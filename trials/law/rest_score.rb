v = ARGV[0]; n = Hash.new { |h, k| h[k] = [] }
File.foreach("#{v}/rest.out", chomp: true) { |l| a, f = l.split("\t"); k = f.start_with?("not observable") ? "not observable" : (links, tried = eval(f); links.any? ? "a method does the same for some class" : tried.any? ? "seen on values, no method does the same" : "gave nothing to compare"); n[k] << a }
puts v; n.each { |k, l| puts "#{l.size} #{k}: #{l.first(14).join(" ")}" }
