OUTPUT = File.expand_path("../mrbgems/picoruby-cruby-core/mrblib/grapheme_break.rb", __dir__)

PROPERTIES = {
  control: "Grapheme_Cluster_Break=Control",
  prepend: "Grapheme_Cluster_Break=Prepend",
  extend: "Grapheme_Cluster_Break=Extend",
  spacing_mark: "Grapheme_Cluster_Break=SpacingMark",
  l: "Grapheme_Cluster_Break=L",
  v: "Grapheme_Cluster_Break=V",
  t: "Grapheme_Cluster_Break=T",
  lv: "Grapheme_Cluster_Break=LV",
  lvt: "Grapheme_Cluster_Break=LVT",
  regional_indicator: "Regional_Indicator",
  extended_pictographic: "Extended_Pictographic",
  linker: "InCB=Linker",
  conjunct_extend: "InCB=Extend",
  consonant: "InCB=Consonant"
}.freeze

def code_points = (0..0x10FFFF).reject { (0xD800..0xDFFF).cover?(it) }

def members(property)
  pattern = Regexp.new("\\A\\p{#{property}}\\z")
  code_points.select { pattern.match?([it].pack("U")) }
end

def ranges(codes) = codes.chunk_while { |a, b| b == a + 1 }.map { [it.first, it.last] }

def escape(code) = code <= 0xFFFF ? format("\\u%04X", code) : format("\\u{%X}", code)

def body(codes) = ranges(codes).map { |first, last| first == last ? escape(first) : "#{escape(first)}-#{escape(last)}" }.join

def klass(codes) = "[#{body(codes)}]"

sets = PROPERTIES.to_h { |name, property| [name, members(property)] }
conjunct_tail = "#{klass(sets[:conjunct_extend])}*#{klass(sets[:consonant])}"
not_control = "[^#{body(sets[:control])}\\r\\n]"
zwj = "\\u200D"

hangul = "(?:#{klass(sets[:l])}*(?:#{klass(sets[:v])}+|#{klass(sets[:lv])}#{klass(sets[:v])}*|#{klass(sets[:lvt])})#{klass(sets[:t])}*|#{klass(sets[:l])}+|#{klass(sets[:t])}+)"
regional = "#{klass(sets[:regional_indicator])}#{klass(sets[:regional_indicator])}"
pictographic = "#{klass(sets[:extended_pictographic])}(?:#{klass(sets[:extend])}*#{zwj}#{klass(sets[:extended_pictographic])})*"
conjunct = "#{klass(sets[:linker])}#{conjunct_tail}"
conjunct_extension = "#{klass(sets[:linker] & sets[:extend])}#{conjunct_tail}"
core = "(?:#{hangul}|#{regional}|#{pictographic}|#{conjunct}|#{not_control})"
post_plain = "[#{body(sets[:extend] | sets[:spacing_mark] | [0x200D])}]"
cluster = "(?-i:(?>\\r\\n|[#{body(sets[:control])}\\r\\n]|#{klass(sets[:prepend])}*#{core}(?:#{conjunct_extension}|#{post_plain})*|(?m:.)))"

File.write(OUTPUT, "module CRubyCoreGraphemeBreak\n  SOURCE = #{cluster.inspect}.freeze\nend\n")
puts "wrote #{OUTPUT} (#{cluster.size} characters)"
