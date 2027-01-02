# cause.rb <version> : what the nearest thing is that keeps an answer from being given by a law
require_relative "law"; require "set"
border = Marshal.load(File.binread("#{VERSION}/border.bin")); kind = {}; border.each { |k, l| l.each { |n| kind[n] ||= k } }
rest = File.readlines("#{VERSION}/rest.txt", chomp: true)
running = ->(n) { f = F[n]; fn = IR[n]; VM[n] || (f && f.list.any? { |_, t| t.to_s.match?(/\b(?:struct )?rb_(?:thread_t|execution_context_t|thread_struct|thread_sched)\b/) }) || fn&.steps&.any? { |s| s.text.include?("@ruby_current_ec") || s.text.match?(/%struct\.rb_(?:execution_context|thread)_struct/) } }
seen_header = ->(n) { IR[n]&.steps&.any? { |s| s.text.include?("%struct.RBasic") } }
say = Hash.new { |h, k| h[k] = [] }
rest.each do |x|
  (say["no body"] << x; next) unless IR[x]
  level = [x]; seen = { x => 1 }; told = nil
  6.times do
    told = if level.any?(&running) then "state of the VM that runs"
      elsif (k = level.filter_map { |n| kind[n] }.find { |c| !%w[? general].include?(c) }) then "content of #{k}"
      elsif level.any? { |n| kind[n] } then "content of an object, kind not told by any method"
      elsif level.any?(&seen_header) then "head of an object (class, marks)" end
    break if told
    level = level.flat_map { |n| IR[n]&.steps.to_a.select { |s| s.op == "call" && IR[s.callee] && !seen[s.callee] }.map(&:callee) }.uniq.each { |n| seen[n] = 1 }
  end
  say[told || "nothing of these within 6 calls"] << x
end
puts VERSION; say.sort_by { |_, l| -l.size }.each { |k, l| puts "#{l.size} #{k}: #{l.join(" ")}" }
