require "nokogiri"
xml = Nokogiri::XML("<root xmlns:x=\"urn:x\"><item id=\"1\">One</item><x:item id=\"2\">Two &lt;</x:item><!-- c --></root>")
p xml.errors.size, xml.xpath("//item").map(&:text), xml.xpath("//y:item/@id", "y" => "urn:x").map(&:value), xml.root.children.map(&:name)
node = xml.at_css("item")
node["class"] = "a b"
node.add_next_sibling("<item id=\"3\"/>")
node.content = "日本語 & more"
puts xml.to_xml
p node.classes, node.path, node.next_element["id"], node.attributes.keys
html = Nokogiri::HTML4("<html><head><title>T</title></head><body><p class=\"x\">a<br>b</p><p>c</body></html>")
p html.title, html.css("p.x, p").map(&:inner_html), html.at("p").text
puts html.to_html
puts Nokogiri::HTML5("<!DOCTYPE html><table><tr><td>1").to_html, Nokogiri::HTML5.fragment("<div>a<p>b").to_html, Nokogiri::HTML4.fragment("<b>x</b> y").to_html
puts Nokogiri::XML::Builder.new { |builder| builder.a(k: 1) { builder.b "t"; builder.cdata "<c>" } }.to_xml
class Names < Nokogiri::XML::SAX::Document
  def start_element(name, attributes = []) = puts("#{name} #{attributes.inspect}")
  def characters(text) = p(text)
end
Nokogiri::XML::SAX::Parser.new(Names.new).parse("<a k='v'><b>t</b></a>")
Nokogiri::XML::Reader("<a><b/></a>").each { |read| p [read.name, read.depth] }
style = Nokogiri::XSLT("<xsl:stylesheet version=\"1.0\" xmlns:xsl=\"http://www.w3.org/1999/XSL/Transform\"><xsl:output omit-xml-declaration=\"yes\"/><xsl:template match=\"/\"><n><xsl:value-of select=\"count(//item)\"/></n></xsl:template></xsl:stylesheet>")
puts style.transform(xml)
schema = Nokogiri::XML::Schema("<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"n\" type=\"xs:int\"/></xs:schema>")
p schema.valid?(Nokogiri::XML("<n>1</n>")), schema.validate(Nokogiri::XML("<n>x</n>")).size
begin
  Nokogiri::XML("<a><b></a>") { |config| config.strict }
rescue Nokogiri::XML::SyntaxError => error
  p error.class, error.line
end
begin
  xml.xpath("//[")
rescue Nokogiri::XML::XPath::SyntaxError => error
  p error.class
end
copy = xml.dup
copy.root.remove
p copy.root, xml.root.name
