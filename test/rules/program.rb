require_relative "case"

Case.try("of PicoRuby only its programs are made, and not what else its build does when it is asked for all") do |joined, name|
  more = "task(#{name.dump}) { } && task(default: #{name.dump})\n"
  only, all = [joined.steps(more), joined.steps(more, "default")]
  Case.expect([[0, false], [0, true]], [only, all].map { |text, code| [code, text.include?(name)] })
end
