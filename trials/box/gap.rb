# gap.rb : what each C extension asks of the C API of CRuby, and what spinel has of it
b = ENV["S"] + "/box"; sp = b + "/spinel"
text = Dir["#{sp}/lib/sp_cext*.{c,h}", "#{sp}/include/**/*.h", "#{sp}/lib/sp_*.{c,h}"].map { |f| File.binread(f).scrub }.join("\n")
code = text.gsub(%r{/\*.*?\*/}m, "")
macros = Dir["#{sp}/include/**/*.h"].flat_map { |f| File.read(f).scan(/#\s*define\s+(\w+)/).flatten }; inline = code.scan(/static[^;{}]*?\b((?:rb|ruby)_\w+)\s*\(/).flatten; defined = (`nm --defined-only #{Dir["#{sp}/lib/libspinel_cext_r*.a"].join(" ")} 2>/dev/null`.scan(/ [TDBRVWC] (\w+)/).flatten | macros | inline)
decl = code.scan(/\b((?:rb|ruby|st|onig)_\w+)\b/).flatten.uniq
dirs = Dir["#{ENV["W"]}/cn/v/ruby/4.1.0/gems/*"]
rows = dirs.filter_map do |d|
  sos = Dir["#{d}/lib/**/*.so"]; next if sos.empty?
  sos = sos.select { |f| f !~ %r{/\d\.\d/} || f.include?("/4.1/") } if sos.any? { |f| f.include?("/4.1/") }
  asked = sos.flat_map { |f| `nm -D --undefined-only #{f}`.scan(/ U ((?:rb|ruby|st|onig)_\w+)/).flatten }.uniq
  next if asked.empty?
  miss = asked - defined
  [File.basename(d), asked.size, miss.size, miss]
end
puts "spinel defines #{defined.size} names of the C API"
rows.sort_by { |r| [r[2], r[1]] }.each { |n, a, m, l| puts "#{n}\tasks #{a}\tlacks #{m}\t#{l.first(12).join(" ")}" }
all = rows.flat_map(&:last).tally.sort_by { |_, c| -c }; puts "different ones that lack: #{all.size}", all.first(25).map { |n, c| "#{n}:#{c}" }.join(" ")
