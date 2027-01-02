require_relative "case"

Case.try("of PicoRuby only its programs are made, and its build is read as when it is asked for all") do |joined, name|
  more = "task(#{name.dump}) { } && task(default: #{name.dump})\nputs \"read for \#{Rake.application.top_level_tasks}\"\n"
  only, all = [joined.steps(more), joined.steps(more, all: true)]
  read = ->(text) { text[/^read for .*/] }
  Case.expect([[0, false], [0, true]], [only, all].map { |text, code| [code, text.sub(read[text].to_s, "").include?(name)] }) & Case.expect(read[all.first], read[only.first])
end
