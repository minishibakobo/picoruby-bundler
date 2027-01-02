# equations.rb <version> : a known method is an equation, what reaches closed content is an unknown
require_relative "reach"
def unknown(known)
  hit = TOUCH.reject { |n| known.include?(n) }.to_set; queue = hit.to_a
  while (x = queue.pop); UPS[x].each { |u| next if hit.include?(u) || known.include?(u); hit << u; queue << u }; end
  hit
end
if $0 == __FILE__
  known = (KEPT + GIVEN).to_set; all = unknown(Set.new); u = unknown(known)
  puts "#{VERSION}: touch #{TOUCH.to_a.sort.join(" ")}"
  puts "reach content #{all.size}, when the known ones are asked #{u.size}"
  left = ->(m, un) { IR[m].steps.select { |s| s.op == "call" && un.include?(s.callee) }.map(&:callee).uniq }
  eq = (KEPT | GIVEN).select { |m| all.include?(m) }.to_h { |m| [m, left[m, u]] }
  puts "known that reach content #{eq.size}; by the number of unknowns #{eq.values.map(&:size).tally.sort.inspect}"
  own = eq.select { |m, _| TOUCH.include?(m) }.keys; puts "known that touch it themselves #{own.size}: #{own.first(20).join(" ")}"
  ones = eq.select { |_, l| l.size == 1 }.group_by { |_, l| l[0] }.sort_by { |_, v| -v.size }
  puts "unknown that are alone in an equation #{ones.size}: #{ones.map { |f, v| "#{f}:#{v.size}(#{v.first(2).map(&:first).join("/")})" }.join(" ")}"
  # the unknowns that someone else than a known one calls: these must be solved
  need = u.select { |f| TOUCH.include?(f) || false }
  doors = u.select { |f| UPS[f].any? { |c| !u.include?(c) } || UPS[f].size > 0 }
  puts "touching functions that are not known #{need.size}"
end
