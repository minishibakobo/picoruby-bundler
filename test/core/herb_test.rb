require_relative "check"
require "herb"
require "herb/engine"

TEMPLATES = {
  "text" => "plain text\n",
  "empty" => "",
  "output" => "<p><%= name %></p>\n",
  "raw output" => "<%== name %> <%# comment %> <%% literal %>",
  "trim" => "<ul>\n  <% items.each do |item| -%>\n    <li><%= item -%></li>\n  <% end %>\n</ul>\n",
  "attributes" => %(<a href="/x?a=1&b=<%= b %>" class='c <%= "d" if e %>' disabled data-x=1>z</a>),
  "void and self closing" => "<br><img src='a.png'/><input>",
  "if" => "<% if a %>1<% elsif b %>2<% else %>3<% end %>",
  "unless" => "<% unless a %>1<% else %>2<% end %>",
  "case" => "<% case a %><% when 1 %>x<% when 2, 3 %>y<% else %>z<% end %>",
  "case in" => "<% case a %><% in {b:} %>x<% in [1, *] %>y<% end %>",
  "loops" => "<% while a %>1<% end %><% until b %>2<% end %><% for c in d %>3<% end %>",
  "begin" => "<% begin %>1<% rescue A => e %>2<% else %>3<% ensure %>4<% end %>",
  "block output" => "<%= form_with(model: a) do |f| %>\n<%= f.text_field :b %>\n<% end %>",
  "yield" => "<html><body><%= yield :head %><%= yield %></body></html>",
  "doctype and comments" => "<!DOCTYPE html>\n<!-- a <%= b %> --><?xml version=\"1.0\"?><![CDATA[ x ]]>",
  "script and style" => "<script>if (a < b) { x('<%= y %>') }</script><style>a > b { c: d }</style>",
  "utf-8" => "<p title=\"日本語\">é <%= \"ü\" %> 漢字</p>",
  "strict locals" => "<%# locals: (a:, b: 1) %>\n<%= a %>",
  "render" => "<%= render partial: 'a/b', locals: { c: 1 } %><%= render 'x', y: 2 %>",
  "unclosed element" => "<div><p>a</div>",
  "unopened element" => "a</span>",
  "unclosed erb" => "<p><% a",
  "missing end" => "<% if a %><p>b</p>",
  "stray end" => "a<% end %>",
  "unclosed quote" => "<a href=\"b>c</a>",
  "ruby syntax error" => "<%= a( %><%= 1 + %>",
  "mismatched attribute" => "<a =b c==d>e</a>",
  "nested erb" => "<% a <% b %>",
  "deep" => "<div>" * 100 + "x" + "</div>" * 100
}
TEMPLATES["many"] = TEMPLATES.values_at("trim", "attributes", "if", "utf-8").join * 200

def digest(text)
  return text if text.size < 20000
  value = 7
  text.each_byte { |byte| value = (value * 131 + byte) % 1_000_003 }
  "#{text.bytesize} bytes, #{value}"
end

def show(label)
  text = begin
    yield
  rescue Exception => e
    "#{e.class}: #{e.message}"
  end
  puts "ok #{label}", digest(text)
end

TEMPLATES.each do |name, source|
  show("Herb.parse of #{name}") { Herb.parse(source).then { |result| "#{result.value.tree_inspect}\n#{result.errors.map(&:inspect).join("\n")}\n#{result.warnings.inspect}" } }
  show("Herb.lex of #{name}") { Herb.lex(source).value.map(&:inspect).join("\n") }
  show("Herb.extract_ruby of #{name}") { Herb.extract_ruby(source).inspect }
  show("Herb.extract_html of #{name}") { Herb.extract_html(source).inspect }
  show("Herb::Engine.new of #{name}") { Herb::Engine.new(source).src }
end

show("Herb.parse with track_whitespace") { Herb.parse("<a  b = 'c' >", track_whitespace: true).value.tree_inspect }
show("Herb.parse without strict") { Herb.parse("<div><p>a</div>", strict: false).value.tree_inspect }
show("Herb.parse with analyze: false") { Herb.parse("<% if a %>b<% end %>", analyze: false).value.tree_inspect }
show("Herb.parse with action_view_helpers") { Herb.parse(%(<%= link_to "a", "/b", class: "c" %><%= tag.div "x" %>), action_view_helpers: true).value.tree_inspect }
show("Herb.parse with prism_program") { Herb.parse("<%= a + 1 %>", prism_program: true, prism_nodes: true).value.prism_node.inspect }
show("Herb.parse with an unsupported ruby_version") { Herb.parse("a", ruby_version: "1.8").inspect }
show("Herb.parse options") { Herb.parse("a", strict: false).options.inspect }
show("Herb.parse of an Integer") { Herb.parse(1).inspect }
show("Herb.parse of nil") { Herb.parse(nil).value.tree_inspect }
show("Herb.lex with erb_openers of a wrong type") { Herb::Backend.lex("a", erb_openers: 1).inspect }
show("Herb.diff") { Herb.diff("<p>a</p>", "<p class='x'>b</p>").inspect }
show("Herb::Backend.parse without arguments") { Herb::Backend.parse.inspect }
show("Herb::Backend.default_erb_openings") { Herb::Backend.default_erb_openings.inspect }
show("Herb::Backend.version") { Herb::Backend.version }
check("Herb::AST encodings", ["UTF-8", "ASCII-8BIT"]) do
  value = Herb.parse("<p>é</p>").value.children.first.open_tag.tag_name.value
  [value.encoding.name, Herb.parse("<%= 1 %>", prism_program: true).value.instance_variable_get(:@prism_node).encoding.name]
end
check("Herb.parse keeps its results through garbage collection", true) do
  results = 20.times.map { |i| Herb.parse("<p><%= #{i} %></p>" * 50) }
  GC.start
  results.each_with_index.all? { |result, i| result.value.children.size == 50 && result.value.children.last.body.first.content.value == " #{i} " }
end

check_finish
