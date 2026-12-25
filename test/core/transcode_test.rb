require_relative "check"
require "stringio"

SAMPLES = {
  "Shift_JIS" => "日本語—表\\~ｱ", "Windows-31J" => "①髙～－ｱ", "EUC-JP" => "日本語、ｱ", "CP51932" => "①髙ⅰ", "ISO-2022-JP" => "abc日本語abc", "CP50221" => "①ｶﾞabc", "CP50220" => "日本ｶﾞﾊﾟabc",
  "EUC-KR" => "한국어", "CP949" => "한국어 뷁", "GBK" => "简体中文", "GB18030" => "简体中文😀", "GB2312" => "简体", "Big5" => "繁體中文",
  "ISO-8859-1" => "é", "ISO-8859-2" => "ř", "ISO-8859-15" => "€", "Windows-1250" => "ř", "Windows-1251" => "Привет", "Windows-1252" => "€", "KOI8-R" => "Привет", "IBM437" => "é", "macRoman" => "é\u2206\u2126",
  "UTF-16LE" => "é日😀", "UTF-16BE" => "é日😀", "UTF-32LE" => "é日😀", "UTF-32BE" => "é日😀", "UTF-16" => "é日", "UTF-32" => "é日"
}

SAMPLES.each do |name, text|
  text = text.tr("―", "—")
  observe("String#encode to #{name}") { text.encode(name).then { [it.bytes, it.encoding.name, it.valid_encoding?] } }
  observe("String#encode from #{name}") { text.encode(name).encode("UTF-8") }
  observe("String#encode of forced bytes in #{name}") { text.encode(name).b.force_encoding(name).encode("UTF-8") }
end

def sjis(text = "あ") = text.encode("Shift_JIS")
def bytes_in(name, bytes) = bytes.b.force_encoding(name)

observe("String#encode of an undefined character") { "あ".encode("ISO-8859-1") }
observe("String#encode of an undefined character by way of UTF-8") { sjis.encode("ISO-8859-1") }
observe("String#encode of incomplete bytes") { bytes_in("Shift_JIS", "\x82").encode("UTF-8") }
observe("String#encode of invalid bytes") { bytes_in("Shift_JIS", "\x82 ").encode("UTF-8") }
observe("String#encode of undefined bytes") { bytes_in("Shift_JIS", "\x87\x40a").encode("UTF-8") }
observe("String#encode of a lone surrogate") { bytes_in("UTF-16LE", "\x00\xd8a\x00").encode("UTF-8") }
observe("String#encode of invalid UTF-8") { "あ\xff".encode("Shift_JIS") }
observe("String#encode to an unknown name") { "あ".encode("nope") }
observe("String#encode with replacements") { [bytes_in("Shift_JIS", "\x87\x40a\xff").encode("UTF-8", undef: :replace, invalid: :replace), "①あ".encode("Shift_JIS", undef: :replace).bytes, "①あ".encode("Shift_JIS", xml: :text).bytes, "①".encode("Shift_JIS", fallback: {"①" => "1"}), "a\n".encode("Shift_JIS", crlf_newline: true)] }
observe("Encoding::UndefinedConversionError#error_char") { "あ".encode("ISO-8859-1") rescue [$!.error_char, $!.source_encoding_name, $!.destination_encoding_name] }

observe("String#encode of ISO-2022-JP with undefined bytes") { bytes_in("ISO-2022-JP", "\e$B2q-!$*\e(Ba").encode("UTF-8", undef: :replace, invalid: :replace) }

check("the encoding of what is made from a String", %w[Shift_JIS] * 7) { text = sjis + ",b"; [text, text.dup, text[0, 2], text.split(",")[0], "a#{text}", "x".gsub("x") { text }, [text, text].join].map { it.encoding.name } }
check("String#b and String#replace", %w[ASCII-8BIT UTF-8 Shift_JIS]) { [sjis.b, sjis.replace("x"), (+"x").replace(sjis)].map { it.encoding.name } }
[["Shift_JIS and UTF-8", -> { sjis + "い" }], ["UTF-8 and Shift_JIS", -> { +"い" << sjis }], ["UTF-16LE and UTF-8", -> { "a".encode("UTF-16LE") + "a" }], ["BINARY (ASCII-8BIT) and Shift_JIS", -> { "\xff".b + sjis }]].each do |names, join|
  check_raises("a String of #{names}", Encoding::CompatibilityError, "incompatible character encodings: #{names}") { join.call }
end
check("String#valid_encoding?", [true, false, false]) { [sjis.valid_encoding?, bytes_in("EUC-JP", "\xff").valid_encoding?, bytes_in("US-ASCII", "\xff").valid_encoding?] }
check("String#ascii_only?", [true, false, false]) { [sjis("a").ascii_only?, "a".encode("UTF-16LE").ascii_only?, "あ".encode("ISO-2022-JP").ascii_only?] }
check("String#encode!", ["EUC-JP", [164, 162]]) { text = +"あ"; text.encode!("EUC-JP"); [text.encoding.name, text.bytes] }
check("Integer#chr", ["è", "あ", "Shift_JIS"]) { [0x8f.chr("macRoman").encode("UTF-8"), 0x82a0.chr("Shift_JIS").encode("UTF-8"), 65.chr("Shift_JIS").encoding.name] }
check("Marshal of a String in Shift_JIS", ["Shift_JIS", "あ"]) { text = Marshal.load(Marshal.dump(sjis)); [text.encoding.name, text.encode("UTF-8")] }
check("StringIO of a String in Shift_JIS", %w[Shift_JIS] * 4) { io = StringIO.new(sjis("あ\nい\n")); [io.external_encoding, io.gets.encoding, io.read.encoding, StringIO.new(sjis).each_line.first.encoding].map(&:name) }
check("Encoding::Converter#convert", ["", "あ", "", "EUC-JP"]) { converter = Encoding::Converter.new("Shift_JIS", "UTF-8"); [converter.convert("\x82"), converter.convert("\xa0"), converter.finish, Encoding::Converter.search_convpath("EUC-JP", "UTF-8")[0][0].name] }
check_raises("Encoding::Converter.search_convpath of an unknown name", Encoding::ConverterNotFoundError, "code converter not found (nope to UTF-8)") { Encoding::Converter.search_convpath("nope", "UTF-8") }

PATH = "/tmp/picoruby_transcode_#{Process.pid}"
LINES = "表,日本\n十,ｱ\n\n終"
File.binwrite(PATH, LINES.encode("Shift_JIS"))
check("File.read", [["Shift_JIS", LINES], ["UTF-8", LINES], ["UTF-8", LINES]]) { [File.read(PATH, encoding: "Shift_JIS"), File.read(PATH, encoding: "Shift_JIS:UTF-8"), File.read(PATH, mode: "r:cp932:utf-8")].map { |text| [text.encoding.name, text.encode("UTF-8")] } }
check("IO#gets with IO#getc, IO#ungetc and IO#readlines", ["表,日本\n", "十", "十,ｱ\n", ["\n", "終"], 4]) { File.open(PATH, "r:Shift_JIS:UTF-8") { |io| [io.gets, io.getc.tap { io.ungetc(it) }, io.gets, io.readlines, io.lineno] } }
check("IO#gets with a limit and IO#read with a length", ["表,", "日", [150, 123], "\n十,ｱ\n\n終"]) { File.open(PATH, "r:Shift_JIS:UTF-8") { |io| [io.gets(nil, 4), io.gets(3), io.read(2).bytes, io.read] } }
check("IO#each_char with File.foreach and File.readlines", [11, 4, "十,ｱ"]) { [File.open(PATH, "r:Shift_JIS:UTF-8") { it.each_char.to_a.size }, File.foreach(PATH, encoding: "Shift_JIS:UTF-8").to_a.size, File.readlines(PATH, encoding: "Shift_JIS:UTF-8", chomp: true)[1]] }
check("IO#write with IO#puts, IO#print and IO#<<", "日本\n語\nx表") { File.open(PATH, "w:Shift_JIS") { |io| io.write("日", ""); io.puts("本", ["語"]); io.print("x"); io << "表" }; File.binread(PATH).force_encoding("Shift_JIS").encode("UTF-8") }
check("IO#gets in UTF-16LE", ["あ\n", "い\n", nil]) { File.binwrite(PATH, "あ\nい\n".encode("UTF-16LE")); File.open(PATH, "rb:UTF-16LE:UTF-8") { |io| [io.gets, io.gets, io.gets] } }
check("IO#set_encoding", "é") { File.binwrite(PATH, "\xe9".b); File.open(PATH) { |io| io.set_encoding("ISO-8859-1:UTF-8"); io.read } }
File.delete(PATH)

check_finish
