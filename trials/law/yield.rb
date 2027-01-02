require_relative "law"
count = Hash.new(0)
IR.each_value { |fn| fn.steps.each { |s| next unless s.op == "call" && GIVEN.include?(s.callee) == false || s.op == "call"
  s.args.each { |a| next unless a.start_with?("@") && (cb = IR[a.delete_prefix("@")]); cb.steps.select { |x| x.op == "call" }.map(&:callee).uniq.each { |c| count[c] += 1 if GIVEN.include?(c) } } } }
puts count.sort_by { |_, n| -n }.first(12).inspect
