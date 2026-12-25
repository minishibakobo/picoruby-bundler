require_relative "check"
require "nokogiri"
require "stringio"

def show(label)
  result = begin
    yield
  rescue Exception => e
    "raised #{e.class}: #{e.message}"
  end
  result = result.to_s if result.respond_to?(:to_xml)
  puts "ok #{label}"
  puts "  #{result.inspect}"
end

XML = "<r xmlns:q='urn:q'><a id='1'>x</a><a id='2'>y<!-- c --></a><n>3.5</n><q:z q:k='v'/><![CDATA[<d>]]></r>"
HTML = "<!DOCTYPE html><html><head><title>t</title></head><body><p class='a b'>日本語 &amp; <b>é</b><br><img src=x></p>text</body></html>"

def xml_document = Nokogiri::XML(XML)
def html_document = Nokogiri::HTML(HTML)

show("Nokogiri::VERSION") { Nokogiri::VERSION }
show("Nokogiri::VERSION_INFO of libxml2 and libxslt") { info = Nokogiri::VERSION_INFO; [info["libxml"]["loaded"], info["libxslt"]["loaded"]] }
show("Nokogiri.XML") { xml_document.to_xml }
show("Nokogiri.HTML") { html_document.to_html }
show("Nokogiri.HTML4") { Nokogiri::HTML4(HTML).to_xhtml }
show("Nokogiri.HTML5") { Nokogiri::HTML5(HTML).to_html }
show("Nokogiri.HTML5 with errors") { Nokogiri::HTML5("<p></b>", max_errors: 5).errors.map(&:to_s) }
show("Nokogiri::HTML5.fragment") { Nokogiri::HTML5.fragment("<b>1</b> 2 <i>3").to_html }
show("Nokogiri::HTML4::DocumentFragment.parse") { Nokogiri::HTML4::DocumentFragment.parse("<li>a<li>b &lt; c").to_html }
show("Nokogiri::XML::DocumentFragment.parse") { Nokogiri::XML::DocumentFragment.parse("<a/>t<b>c</b>").children.map(&:name) }

show("Nokogiri::XML::Node#xpath") { xml_document.xpath("//a[@id='2']").map(&:text) }
show("Nokogiri::XML::Node#xpath with a namespace") { xml_document.xpath("//w:z/@w:k", "w" => "urn:q").map(&:value) }
show("Nokogiri::XML::Node#xpath of a number") { xml_document.xpath("sum(//n) + 0.25") }
show("Nokogiri::XML::Node#xpath of not a number") { xml_document.xpath("number('a')").nan? }
show("Nokogiri::XML::Node#xpath of a boolean") { xml_document.xpath("1 = 1") }
show("Nokogiri::XML::Node#xpath of a string") { xml_document.xpath("string(//a)") }
show("Nokogiri::XML::Node#xpath with a variable") { xml_document.xpath("//a[@id=$i]", nil, { "i" => "1" }).to_xml }
show("Nokogiri::XML::Node#xpath with a syntax error") { xml_document.xpath("//[") }
show("Nokogiri::XML::Node#xpath with a handler") { xml_document.xpath("//a[nokogiri:pick(.)]", Class.new { def pick(nodes) = nodes.select { |node| node["id"] == "2" } }.new).map(&:to_s) }
show("Nokogiri::XML::Node#xpath with a handler that raises") { xml_document.xpath("//a[nokogiri:pick(.)]", Class.new { def pick(nodes) = raise("boom") }.new) }
show("Nokogiri::XML::Node#css") { html_document.css("p.a > b, body img[src]").map(&:to_html) }
show("Nokogiri::CSS.xpath_for") { Nokogiri::CSS.xpath_for("a#b.c:nth-child(2n+1) ~ d") }
show("Nokogiri::CSS.xpath_for with an error at the end of the selector") { Nokogiri::CSS.xpath_for("a[") }

show("Nokogiri::XML::NodeSet#[]") { set = xml_document.css("a"); [set[0].text, set[-1].text, set[0..1].size, set[5], set[5..6]] }
show("Nokogiri::XML::NodeSet#|") { doc = xml_document; (doc.css("a") | doc.css("n")).map(&:name) }
show("Nokogiri::XML::NodeSet#dup") { xml_document.css("a").dup.length }
show("Nokogiri::XML::NodeSet#remove") { doc = xml_document; doc.css("a").remove; doc.root.to_xml }
show("Nokogiri::XML::Node#[]=") { node = xml_document.at("a"); node["z"] = "é\"<"; node.delete("id"); [node.to_xml, node.attributes.keys] }
show("Nokogiri::XML::Node#content=") { node = xml_document.at("a"); node.content = "<&>"; node.to_xml }
show("Nokogiri::XML::Node#inner_html=") { node = html_document.at("p"); node.inner_html = "<i>1</i>2"; node.to_html }
show("Nokogiri::XML::Node#replace") { doc = html_document; doc.at("b").replace("<u>3</u>"); doc.at("p").to_html }
show("Nokogiri::XML::Node#add_child of another document") { from = xml_document; to = Nokogiri::XML("<z><y/></z>"); to.root.add_child(from.at("a")); [to.to_xml, from.css("a").size] }
show("Nokogiri::XML::Node#add_child of its ancestor") { doc = xml_document; doc.at("a").add_child(doc.root) }
show("Nokogiri::XML::Node#wrap") { doc = xml_document; doc.at("n").wrap("<w/>"); doc.root.at("w").to_xml }
show("Nokogiri::XML::Node#traverse") { names = []; html_document.root.traverse { |node| names << node.name }; names }
show("Nokogiri::XML::Node#path") { [xml_document.css("a").last.path, xml_document.css("a").last.css_path, xml_document.css("a").last.line] }
show("Nokogiri::XML::Node#<=>") { xml_document.css("a").to_a.reverse.sort.map { |node| node["id"] } }
show("Nokogiri::XML::Node#dup") { xml_document.at("a").dup.to_xml }
show("Nokogiri::XML::Node#inspect") { xml_document.at("n").inspect.gsub(/0x\h+/, "0x") }
show("Nokogiri::XML::Node#pretty_print") { require "pp"; PP.pp(xml_document.at("n"), +"").gsub(/0x\h+/, "0x") }
show("Nokogiri::XML::Node#canonicalize") { xml_document.root.canonicalize }
show("Nokogiri::XML::Node#namespaces") { xml_document.root.namespaces }
show("Nokogiri::XML::Node.new") { doc = xml_document; node = Nokogiri::XML::Node.new("q", doc) { |made| made["z"] = "1" }; doc.root << node; doc.root.to_xml }
show("Nokogiri::XML::Node.new without a document") { Nokogiri::XML::Node.new("q") }
show("Nokogiri::XML::Document#dup") { xml_document.dup.to_xml == xml_document.to_xml }
show("Nokogiri::XML::Document#errors") { Nokogiri::XML("<a><b></a>").errors.map(&:to_s) }
show("Nokogiri::XML::Document#encoding") { [Nokogiri::HTML("<meta charset=ISO-8859-1><p>\xE9</p>".b).at("p").text, Nokogiri::HTML("<p>\xE9</p>".b, nil, "ISO-8859-1").encoding] }
show("Nokogiri::XML::Document.parse in strict mode") { Nokogiri::XML("<a><b></a>") { |config| config.strict } }
show("Nokogiri::XML::Document.parse of an IO") { Nokogiri::HTML(StringIO.new("<p>io</p>")).at("p").text }
show("Nokogiri::XML::Node#write_to") { io = StringIO.new; xml_document.write_to(io, indent: 2); io.string }

show("Nokogiri::XML::Builder") { Nokogiri::XML::Builder.new(encoding: "UTF-8") { |x| x.root("k" => 1) { x.a("t"); x.cdata("z"); x.comment("c") } }.to_xml }
show("Nokogiri::HTML4::Builder") { Nokogiri::HTML4::Builder.new { |x| x.html { x.body { x.div.main!("a") } } }.to_html }

class Events < Nokogiri::XML::SAX::Document
  attr_reader :log

  def initialize
    @log = []
  end

  def start_document = @log << :start
  def end_document = @log << :end
  def start_element(name, attributes = []) = @log << [name, attributes]
  def end_element(name) = @log << "/#{name}"
  def characters(text) = @log << text
  def comment(text) = @log << "##{text}"
  def cdata_block(text) = @log << "[#{text}"
  def error(message) = @log << "!#{message}"
end

show("Nokogiri::XML::SAX::Parser") { events = Events.new; Nokogiri::XML::SAX::Parser.new(events).parse(XML); events.log }
show("Nokogiri::XML::SAX::Parser with an error") { events = Events.new; Nokogiri::XML::SAX::Parser.new(events).parse("<a>x<c></a>"); events.log }
show("Nokogiri::HTML4::SAX::Parser") { events = Events.new; Nokogiri::HTML4::SAX::Parser.new(events).parse("<p a=1>x<br>y"); events.log }
show("Nokogiri::XML::SAX::PushParser") { events = Events.new; push = Nokogiri::XML::SAX::PushParser.new(events); push << "<a>"; push << "x</a>"; push.finish; events.log }
show("Nokogiri::XML::Reader") { Nokogiri::XML::Reader(XML).map { |node| [node.name, node.depth, node.value, node.attributes] } }
show("Nokogiri::XSLT") do
  sheet = %(<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:param name="p"/><xsl:template match="/"><o><xsl:value-of select="$p"/><xsl:value-of select="count(//a)"/></o></xsl:template></xsl:stylesheet>)
  Nokogiri::XSLT(sheet).transform(xml_document, ["p", "'v'"]).to_xml
end
show("Nokogiri::XML::Schema") { Nokogiri::XML::Schema(%(<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema"><xs:element name="r" type="xs:integer"/></xs:schema>)).validate(Nokogiri::XML("<r>x</r>")).map(&:message) }
show("Nokogiri::XML::RelaxNG") { Nokogiri::XML::RelaxNG(%(<element name="r" xmlns="http://relaxng.org/ns/structure/1.0"><text/></element>)).valid?(Nokogiri::XML("<r>x</r>")) }
show("Nokogiri::HTML4::ElementDescription") { description = Nokogiri::HTML4::ElementDescription["br"]; [description.empty?, description.inline?, description.description] }
show("Nokogiri::HTML4::NamedCharacters") { Nokogiri::HTML4::NamedCharacters["nbsp"] }

GC.start
lists = Array.new(100) { |i| Nokogiri::HTML("<ul>#{"<li>#{i}</li>" * 10}</ul>").css("li") }
GC.start
show("Nokogiri::XML::Node keeps its document over GC") { lists.each_with_index.all? { |set, i| set.size == 10 && set.all? { |node| node.text == i.to_s && node.document.root } } }

require "loofah"
require "rails-html-sanitizer"
UNSAFE = %(<p onclick="x()">a<script>alert(1)</script><b>é</b> <a href="javascript:x">l</a><a href="/ok">k</a><img src=x onerror=y></p>\n\nb & c)
show("Rails::HTML::SafeListSanitizer") { [Rails::HTML4::SafeListSanitizer, Rails::HTML5::SafeListSanitizer].map { |klass| klass.new.sanitize(UNSAFE) } }
show("Rails::HTML::FullSanitizer") { [Rails::HTML4::FullSanitizer, Rails::HTML5::FullSanitizer].map { |klass| klass.new.sanitize(UNSAFE) } }
show("Rails::HTML::LinkSanitizer") { [Rails::HTML4::LinkSanitizer, Rails::HTML5::LinkSanitizer].map { |klass| klass.new.sanitize(UNSAFE) } }
show("Rails::HTML::SafeListSanitizer#sanitize_css") { Rails::HTML5::SafeListSanitizer.new.sanitize_css("color:red;background:url(x)") }
check("Nokogiri::HTML4::Builder(tag named like a Kernel method)", "<html><body><p>a</p></body></html>") { Nokogiri::HTML4::Builder.new { |x| x.html { x.body { x.p "a" } } }.doc.root.to_html(save_with: 0) }

check("Nokogiri::HTML.parse of Shift_JIS and #to_html in ISO-8859-1", ["表示", "Shift_JIS", "<p>\xE9</p>", "ISO-8859-1"]) { page = Nokogiri::HTML("<html><head><meta charset='Shift_JIS'><title>表示</title></head></html>".encode("Shift_JIS")); part = Nokogiri::HTML("<p>é</p>").at("p").to_html(encoding: "ISO-8859-1"); [page.title, page.encoding, part.b.force_encoding("UTF-8"), part.encoding.name] }

check_finish
