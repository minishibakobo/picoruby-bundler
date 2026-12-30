require "herb"
require "herb/engine"
source = "<ul>\n  <% items.each do |item| %>\n    <li class=\"a\"><%= item %></li>\n  <% end %>\n</ul>\n"
result = Herb.parse(source)
p result.errors.size, result.value.class, result.value.children.map(&:class)
puts result.value.inspect
puts Herb.lex(source).value.first(5).map(&:inspect)
puts Herb.extract_ruby(source), Herb.extract_html(source)
p Herb.parse("<div><p></div>").errors.map(&:class)
puts eval(Herb::Engine.new(source, escape: false).src, binding.tap { |scope| scope.local_variable_set(:items, %w[x y]) })
