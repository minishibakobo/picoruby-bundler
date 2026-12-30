require "ox"
document = Ox.parse("<?xml version=\"1.0\"?><top name=\"sample\"><middle>text &amp; more</middle><empty/></top>")
p document.class, document.root.name, document.root[:name], document.root.nodes.map(&:value), document.locate("top/middle/^String")
puts Ox.dump(document)
element = Ox::Element.new("a")
element[:k] = "v"
element << "t" << Ox::Element.new("b")
puts Ox.dump(element)
p Ox.load("<a><b>1</b><b>2</b></a>", mode: :hash)
Item = Struct.new(:name)
class Thing
  attr_accessor :size, :list
end
thing = Thing.new
thing.size = 3
thing.list = [1, "x", nil, :s]
again = Ox.parse_obj(Ox.dump(thing, mode: :object))
p again.size, again.list
class Handler < Ox::Sax
  def start_element(name) = p([:start, name])
  def attr(name, value) = p([name, value])
  def text(value) = p(value)
  def end_element(name) = p([:end, name])
end
Ox.sax_parse(Handler.new, "<a k=\"1\"><b>t</b></a>")
begin
  Ox.parse("<a><b></a>")
rescue Ox::ParseError => error
  p error.class
end
