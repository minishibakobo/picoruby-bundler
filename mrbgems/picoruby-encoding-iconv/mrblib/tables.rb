module CRubyCoreTranscoder
  ICONV_NAMES = {
    "GB2312" => "EUC-CN", "TIS-620" => "TIS-620", "eucJP-ms" => "EUC-JP-MS", "macRoman" => "MACINTOSH", "macUkraine" => "MAC-UK", "macCyrillic" => "MAC-CYRILLIC"
  }.freeze
  CHARACTERS = {
    "Shift_JIS" => ["\\\\~—", "¥‾―"], "EUC-JP" => ["—", "―"], "ISO-2022-JP" => ["—", "―"], "GB2312" => ["·—", "・―"], "macRoman" => RUBY_PLATFORM.match?(/darwin/i) ? ["¤\u2126", "€\u03a9"] : ["¤\u2126\u2206", "€\u03a9\u0394"]
  }.freeze
  LEADS = {
    "Shift_JIS" => [0x81..0x9f, 0xe0..0xfc], "Windows-31J" => [0x81..0x9f, 0xe0..0xfc], "EUC-JP" => [0x8e..0x8f, 0xa1..0xfe], "eucJP-ms" => [0x8e..0x8f, 0xa1..0xfe], "CP51932" => [0x8e..0x8e, 0xa1..0xfe],
    "EUC-KR" => [0xa1..0xfe], "GB2312" => [0xa1..0xfe], "EUC-TW" => [0x8e..0x8e, 0xa1..0xfe], "CP949" => [0x81..0xfe], "GBK" => [0x81..0xfe], "GB18030" => [0x81..0xfe],
    "Big5" => [0x81..0xfe], "Big5-HKSCS" => [0x81..0xfe], "CP950" => [0x81..0xfe]
  }.freeze
  EUC = %w[EUC-JP eucJP-ms CP51932 EUC-KR GB2312 EUC-TW].freeze
  WIDTHS = {"UTF-16LE" => 2, "UTF-16BE" => 2, "UTF-32LE" => 4, "UTF-32BE" => 4}.freeze
  NEWLINES = %i[newline universal_newline crlf_newline cr_newline lf_newline].freeze
end
