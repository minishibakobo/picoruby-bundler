require_relative "case"

Case.same("a text that CRuby keeps once stays that text when nothing else holds it and its place could be taken", <<~'RUBY')
  20_000.times { |i| -"NAME-#{i}".freeze }
  20_000.times { |i| -"NAME-more #{i}" }
  3_000_000.times { [1] }
  held = Array.new(300_000) { |i| i.odd? ? [i] : "NAME-#{i % 20_000}" }
  p 20_000.times.all? { |i| [-"NAME-#{i}", -"NAME-more #{i}"].each_with_index.all? { |one, at| one == "NAME-#{"more " if at == 1}#{i}" && one.frozen? } }, held.size
RUBY
