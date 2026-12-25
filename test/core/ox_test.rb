require_relative "check"
require "ox"
require "stringio"

class OxPoint
  attr_accessor :x, :name
end

class OxEvents < Ox::Sax
  attr_reader :events

  def initialize = @events = []
  def start_element(name) = @events << [:start, name]
  def end_element(name) = @events << [:end, name]
  def attr(name, value) = @events << [:attr, name, value]
  def text(value) = @events << [:text, value]
end

XML = %(<?xml version="1.0" encoding="UTF-8"?><a b="1"><c>日本語 &amp; x</c><c/></a>)

observe("Ox.parse") { document = Ox.parse(XML); [document.root.name, document.root.attributes, document.locate("a/c/^Text")] }
observe("Ox.dump of a document") { Ox.dump(Ox.parse(XML)) }
observe("Ox.load as a hash") { Ox.load(XML, mode: :hash) }
check("Ox.load as an object", ["Object", 1]) { object = Ox.load('<o c="Object"><i a="@a">1</i></o>', mode: :object); [object.class.name, object.instance_variable_get(:@a)] }
check("Ox.load as an object of a class", [OxPoint, 3, "é"]) { point = OxPoint.new; point.x = 3; point.name = "é"; copy = Ox.parse_obj(Ox.dump(point, with_xml: true, encoding: "UTF-8")); [copy.class, copy.x, copy.name] }
check("Ox.load of an exception", ["Some Error", ["a.rb:1"]]) { error = StandardError.new("Some Error"); error.set_backtrace(["a.rb:1"]); copy = Ox.parse_obj(Ox.dump(error)); [copy.message, copy.backtrace] }
check("Ox.load of a string whose end was cut off", "abc") { Ox.parse_obj("<s>abc</s>\n, and more text than fits into a short string".split("\n").first) }
check("Ox.load without an encoding", ["ASCII-8BIT", "UTF-8"]) { ["<s>abc</s>".b, "<s>abc</s>"].map { Ox.load(it, mode: :object).encoding.name } }
check("Ox.sax_parse", [[:start, :a], [:attr, :b, "1"], [:start, :c], [:text, "é"], [:end, :c], [:end, :a]]) { handler = OxEvents.new; Ox.sax_parse(handler, StringIO.new('<a b="1"><c>é</c></a>')); handler.events }
check("Ox::Builder.new", "<a x=\"1\">\n  <b>t</b>\n</a>") { builder = Ox::Builder.new(indent: 2); builder.element("a", x: "1") { builder.element("b") { builder.text("t") } }; builder.to_s.strip }
check_raises("Ox.parse of broken XML", Ox::ParseError) { Ox.parse("<a><b></a>") }

check_finish
