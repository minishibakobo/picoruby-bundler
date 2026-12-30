require "oga"
xml = Oga.parse_xml("<people><person id=\"1\"><name>Alice &amp; Bob</name></person><person id=\"2\"/><!-- c --></people>")
p xml.xpath("people/person").map { |node| node.get("id") }, xml.at_xpath("people/person/name").text, xml.xpath("count(people/person)")
puts xml.to_xml
html = Oga.parse_html("<ul class=\"list\"><li>One<li>Two</ul>")
p html.css("ul.list li").map(&:text)
puts html.to_xml
html.at_css("li").set("data-x", "1")
puts html.at_css("li").to_xml
begin
  Oga.parse_xml("<a", strict: true)
rescue LL::ParserError => error
  p error.class
end
