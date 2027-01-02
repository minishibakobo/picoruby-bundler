# all.rb <app> <command...> : requires each RubyGem of the lock alone, as Bundler would name it, and tells which hold
require "open3"
app, *ruby = ARGV
specs = File.read(File.join(app, "Gemfile.lock"))[/^GEM\n.*?^  specs:\n(.*?)^\n/m, 1].scan(/^    (\S+) \((\S+?)\)$/).map { |n, v| [n, v] }.uniq(&:first)
queue = specs.each_with_index.to_a; out = []
4.times.map { Thread.new { while (((n, v), i) = queue.shift)
  tries = [n, n.tr("-", "/")].uniq; told = nil
  tries.each { |name| text, status = Open3.capture2e("timeout", "60", *ruby, name, chdir: app); told = [status.success?, name, text]; break if told[0] || !text.match?(/(cannot load such file -- |LoadError).*#{Regexp.escape(name)}\b/) }
  out[i] = [n, v, told[0] ? "ok" : "NO", told[2].lines.reject { |l| l.match?(/^\s*(from|\[\d+\])|^trace/) }.join(" ").strip.gsub(/\s+/, " ")[0, 400]].join("\t") end } }.each(&:join)
puts out
