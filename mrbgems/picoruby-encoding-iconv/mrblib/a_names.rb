module Encoding
  NAMES = {
    "ASCII-8BIT" => ["ASCII-8BIT", "BINARY"],
    "UTF-8" => ["UTF-8", "CP65001"],
    "US-ASCII" => ["US-ASCII", "ASCII", "ANSI_X3.4-1968", "646"],
    "UTF-16BE" => ["UTF-16BE", "UCS-2BE"],
    "UTF-16LE" => ["UTF-16LE"],
    "UTF-32BE" => ["UTF-32BE", "UCS-4BE"],
    "UTF-32LE" => ["UTF-32LE", "UCS-4LE"],
    "UTF-16" => ["UTF-16"],
    "UTF-32" => ["UTF-32"],
    "UTF8-MAC" => ["UTF8-MAC", "UTF-8-MAC", "UTF-8-HFS"],
    "EUC-JP" => ["EUC-JP", "eucJP"],
    "Windows-31J" => ["Windows-31J", "CP932", "csWindows31J", "SJIS", "PCK"],
    "Big5" => ["Big5"],
    "Big5-HKSCS" => ["Big5-HKSCS", "Big5-HKSCS:2008"],
    "Big5-UAO" => ["Big5-UAO"],
    "CESU-8" => ["CESU-8"],
    "CP949" => ["CP949"],
    "Emacs-Mule" => ["Emacs-Mule"],
    "EUC-KR" => ["EUC-KR", "eucKR"],
    "EUC-TW" => ["EUC-TW", "eucTW"],
    "GB18030" => ["GB18030"],
    "GBK" => ["GBK", "CP936"],
    "ISO-8859-1" => ["ISO-8859-1", "ISO8859-1"],
    "ISO-8859-2" => ["ISO-8859-2", "ISO8859-2"],
    "ISO-8859-3" => ["ISO-8859-3", "ISO8859-3"],
    "ISO-8859-4" => ["ISO-8859-4", "ISO8859-4"],
    "ISO-8859-5" => ["ISO-8859-5", "ISO8859-5"],
    "ISO-8859-6" => ["ISO-8859-6", "ISO8859-6"],
    "ISO-8859-7" => ["ISO-8859-7", "ISO8859-7"],
    "ISO-8859-8" => ["ISO-8859-8", "ISO8859-8"],
    "ISO-8859-9" => ["ISO-8859-9", "ISO8859-9"],
    "ISO-8859-10" => ["ISO-8859-10", "ISO8859-10"],
    "ISO-8859-11" => ["ISO-8859-11", "ISO8859-11"],
    "ISO-8859-13" => ["ISO-8859-13", "ISO8859-13"],
    "ISO-8859-14" => ["ISO-8859-14", "ISO8859-14"],
    "ISO-8859-15" => ["ISO-8859-15", "ISO8859-15"],
    "ISO-8859-16" => ["ISO-8859-16", "ISO8859-16"],
    "KOI8-R" => ["KOI8-R", "CP878"],
    "KOI8-U" => ["KOI8-U"],
    "Shift_JIS" => ["Shift_JIS"],
    "Windows-1250" => ["Windows-1250", "CP1250"],
    "Windows-1251" => ["Windows-1251", "CP1251"],
    "Windows-1252" => ["Windows-1252", "CP1252"],
    "Windows-1253" => ["Windows-1253", "CP1253"],
    "Windows-1254" => ["Windows-1254", "CP1254"],
    "Windows-1257" => ["Windows-1257", "CP1257"],
    "IBM437" => ["IBM437", "CP437"],
    "IBM720" => ["IBM720", "CP720"],
    "IBM737" => ["IBM737", "CP737"],
    "IBM775" => ["IBM775", "CP775"],
    "CP850" => ["CP850", "IBM850"],
    "IBM852" => ["IBM852"],
    "CP852" => ["CP852"],
    "IBM855" => ["IBM855"],
    "CP855" => ["CP855"],
    "IBM857" => ["IBM857", "CP857"],
    "IBM860" => ["IBM860", "CP860"],
    "IBM861" => ["IBM861", "CP861"],
    "IBM862" => ["IBM862", "CP862"],
    "IBM863" => ["IBM863", "CP863"],
    "IBM864" => ["IBM864", "CP864"],
    "IBM865" => ["IBM865", "CP865"],
    "IBM866" => ["IBM866", "CP866"],
    "IBM869" => ["IBM869", "CP869"],
    "Windows-1258" => ["Windows-1258", "CP1258"],
    "GB1988" => ["GB1988"],
    "macCentEuro" => ["macCentEuro"],
    "macCroatian" => ["macCroatian"],
    "macCyrillic" => ["macCyrillic"],
    "macGreek" => ["macGreek"],
    "macIceland" => ["macIceland"],
    "macRoman" => ["macRoman"],
    "macRomania" => ["macRomania"],
    "macThai" => ["macThai"],
    "macTurkish" => ["macTurkish"],
    "macUkraine" => ["macUkraine"],
    "CP950" => ["CP950"],
    "CP951" => ["CP951"],
    "IBM037" => ["IBM037", "ebcdic-cp-us"],
    "stateless-ISO-2022-JP" => ["stateless-ISO-2022-JP"],
    "eucJP-ms" => ["eucJP-ms", "euc-jp-ms"],
    "CP51932" => ["CP51932"],
    "EUC-JIS-2004" => ["EUC-JIS-2004", "EUC-JISX0213"],
    "GB2312" => ["GB2312", "EUC-CN", "eucCN"],
    "GB12345" => ["GB12345"],
    "ISO-2022-JP" => ["ISO-2022-JP", "ISO2022-JP"],
    "ISO-2022-JP-2" => ["ISO-2022-JP-2", "ISO2022-JP2"],
    "CP50220" => ["CP50220"],
    "CP50221" => ["CP50221"],
    "Windows-1256" => ["Windows-1256", "CP1256"],
    "Windows-1255" => ["Windows-1255", "CP1255"],
    "TIS-620" => ["TIS-620"],
    "Windows-874" => ["Windows-874", "CP874"],
    "MacJapanese" => ["MacJapanese", "MacJapan"],
    "UTF-7" => ["UTF-7", "CP65000"],
    "UTF8-DoCoMo" => ["UTF8-DoCoMo"],
    "SJIS-DoCoMo" => ["SJIS-DoCoMo"],
    "UTF8-KDDI" => ["UTF8-KDDI"],
    "SJIS-KDDI" => ["SJIS-KDDI"],
    "ISO-2022-JP-KDDI" => ["ISO-2022-JP-KDDI"],
    "stateless-ISO-2022-JP-KDDI" => ["stateless-ISO-2022-JP-KDDI"],
    "UTF8-SoftBank" => ["UTF8-SoftBank"],
    "SJIS-SoftBank" => ["SJIS-SoftBank"],
  }.freeze

  value = const_defined?(:GB18030) ? GB18030 : Name.new("GB18030").freeze
  const_set(:GB18030, value) unless const_defined?(:GB18030)
  value = const_defined?(:GBK) ? GBK : const_defined?(:CP936) ? CP936 : Name.new("GBK").freeze
  const_set(:GBK, value) unless const_defined?(:GBK)
  const_set(:CP936, value) unless const_defined?(:CP936)
  value = const_defined?(:ISO_8859_1) ? ISO_8859_1 : const_defined?(:ISO8859_1) ? ISO8859_1 : Name.new("ISO-8859-1").freeze
  const_set(:ISO_8859_1, value) unless const_defined?(:ISO_8859_1)
  const_set(:ISO8859_1, value) unless const_defined?(:ISO8859_1)
  value = const_defined?(:ISO_8859_2) ? ISO_8859_2 : const_defined?(:ISO8859_2) ? ISO8859_2 : Name.new("ISO-8859-2").freeze
  const_set(:ISO_8859_2, value) unless const_defined?(:ISO_8859_2)
  const_set(:ISO8859_2, value) unless const_defined?(:ISO8859_2)
  value = const_defined?(:ISO_8859_3) ? ISO_8859_3 : const_defined?(:ISO8859_3) ? ISO8859_3 : Name.new("ISO-8859-3").freeze
  const_set(:ISO_8859_3, value) unless const_defined?(:ISO_8859_3)
  const_set(:ISO8859_3, value) unless const_defined?(:ISO8859_3)
  value = const_defined?(:ISO_8859_4) ? ISO_8859_4 : const_defined?(:ISO8859_4) ? ISO8859_4 : Name.new("ISO-8859-4").freeze
  const_set(:ISO_8859_4, value) unless const_defined?(:ISO_8859_4)
  const_set(:ISO8859_4, value) unless const_defined?(:ISO8859_4)
  value = const_defined?(:ISO_8859_5) ? ISO_8859_5 : const_defined?(:ISO8859_5) ? ISO8859_5 : Name.new("ISO-8859-5").freeze
  const_set(:ISO_8859_5, value) unless const_defined?(:ISO_8859_5)
  const_set(:ISO8859_5, value) unless const_defined?(:ISO8859_5)
  value = const_defined?(:ISO_8859_6) ? ISO_8859_6 : const_defined?(:ISO8859_6) ? ISO8859_6 : Name.new("ISO-8859-6").freeze
  const_set(:ISO_8859_6, value) unless const_defined?(:ISO_8859_6)
  const_set(:ISO8859_6, value) unless const_defined?(:ISO8859_6)
  value = const_defined?(:ISO_8859_7) ? ISO_8859_7 : const_defined?(:ISO8859_7) ? ISO8859_7 : Name.new("ISO-8859-7").freeze
  const_set(:ISO_8859_7, value) unless const_defined?(:ISO_8859_7)
  const_set(:ISO8859_7, value) unless const_defined?(:ISO8859_7)
  value = const_defined?(:ISO_8859_8) ? ISO_8859_8 : const_defined?(:ISO8859_8) ? ISO8859_8 : Name.new("ISO-8859-8").freeze
  const_set(:ISO_8859_8, value) unless const_defined?(:ISO_8859_8)
  const_set(:ISO8859_8, value) unless const_defined?(:ISO8859_8)
  value = const_defined?(:ISO_8859_9) ? ISO_8859_9 : const_defined?(:ISO8859_9) ? ISO8859_9 : Name.new("ISO-8859-9").freeze
  const_set(:ISO_8859_9, value) unless const_defined?(:ISO_8859_9)
  const_set(:ISO8859_9, value) unless const_defined?(:ISO8859_9)
  value = const_defined?(:ISO_8859_10) ? ISO_8859_10 : const_defined?(:ISO8859_10) ? ISO8859_10 : Name.new("ISO-8859-10").freeze
  const_set(:ISO_8859_10, value) unless const_defined?(:ISO_8859_10)
  const_set(:ISO8859_10, value) unless const_defined?(:ISO8859_10)
  value = const_defined?(:ISO_8859_11) ? ISO_8859_11 : const_defined?(:ISO8859_11) ? ISO8859_11 : Name.new("ISO-8859-11").freeze
  const_set(:ISO_8859_11, value) unless const_defined?(:ISO_8859_11)
  const_set(:ISO8859_11, value) unless const_defined?(:ISO8859_11)
  value = const_defined?(:ISO_8859_13) ? ISO_8859_13 : const_defined?(:ISO8859_13) ? ISO8859_13 : Name.new("ISO-8859-13").freeze
  const_set(:ISO_8859_13, value) unless const_defined?(:ISO_8859_13)
  const_set(:ISO8859_13, value) unless const_defined?(:ISO8859_13)
  value = const_defined?(:ISO_8859_14) ? ISO_8859_14 : const_defined?(:ISO8859_14) ? ISO8859_14 : Name.new("ISO-8859-14").freeze
  const_set(:ISO_8859_14, value) unless const_defined?(:ISO_8859_14)
  const_set(:ISO8859_14, value) unless const_defined?(:ISO8859_14)
  value = const_defined?(:ISO_8859_15) ? ISO_8859_15 : const_defined?(:ISO8859_15) ? ISO8859_15 : Name.new("ISO-8859-15").freeze
  const_set(:ISO_8859_15, value) unless const_defined?(:ISO_8859_15)
  const_set(:ISO8859_15, value) unless const_defined?(:ISO8859_15)
  value = const_defined?(:ISO_8859_16) ? ISO_8859_16 : const_defined?(:ISO8859_16) ? ISO8859_16 : Name.new("ISO-8859-16").freeze
  const_set(:ISO_8859_16, value) unless const_defined?(:ISO_8859_16)
  const_set(:ISO8859_16, value) unless const_defined?(:ISO8859_16)
  value = const_defined?(:KOI8_R) ? KOI8_R : const_defined?(:CP878) ? CP878 : Name.new("KOI8-R").freeze
  const_set(:KOI8_R, value) unless const_defined?(:KOI8_R)
  const_set(:CP878, value) unless const_defined?(:CP878)
  value = const_defined?(:KOI8_U) ? KOI8_U : Name.new("KOI8-U").freeze
  const_set(:KOI8_U, value) unless const_defined?(:KOI8_U)
  value = const_defined?(:Shift_JIS) ? Shift_JIS : const_defined?(:SHIFT_JIS) ? SHIFT_JIS : Name.new("Shift_JIS").freeze
  const_set(:Shift_JIS, value) unless const_defined?(:Shift_JIS)
  const_set(:SHIFT_JIS, value) unless const_defined?(:SHIFT_JIS)
  value = const_defined?(:UTF_16BE) ? UTF_16BE : const_defined?(:UCS_2BE) ? UCS_2BE : Name.new("UTF-16BE").freeze
  const_set(:UTF_16BE, value) unless const_defined?(:UTF_16BE)
  const_set(:UCS_2BE, value) unless const_defined?(:UCS_2BE)
  value = const_defined?(:UTF_16LE) ? UTF_16LE : Name.new("UTF-16LE").freeze
  const_set(:UTF_16LE, value) unless const_defined?(:UTF_16LE)
  value = const_defined?(:UTF_32BE) ? UTF_32BE : const_defined?(:UCS_4BE) ? UCS_4BE : Name.new("UTF-32BE").freeze
  const_set(:UTF_32BE, value) unless const_defined?(:UTF_32BE)
  const_set(:UCS_4BE, value) unless const_defined?(:UCS_4BE)
  value = const_defined?(:UTF_32LE) ? UTF_32LE : const_defined?(:UCS_4LE) ? UCS_4LE : Name.new("UTF-32LE").freeze
  const_set(:UTF_32LE, value) unless const_defined?(:UTF_32LE)
  const_set(:UCS_4LE, value) unless const_defined?(:UCS_4LE)
  value = const_defined?(:Windows_31J) ? Windows_31J : const_defined?(:WINDOWS_31J) ? WINDOWS_31J : const_defined?(:CsWindows31J) ? CsWindows31J : const_defined?(:CP932) ? CP932 : const_defined?(:SJIS) ? SJIS : const_defined?(:CSWINDOWS31J) ? CSWINDOWS31J : const_defined?(:PCK) ? PCK : Name.new("Windows-31J").freeze
  const_set(:Windows_31J, value) unless const_defined?(:Windows_31J)
  const_set(:WINDOWS_31J, value) unless const_defined?(:WINDOWS_31J)
  const_set(:CsWindows31J, value) unless const_defined?(:CsWindows31J)
  const_set(:CP932, value) unless const_defined?(:CP932)
  const_set(:SJIS, value) unless const_defined?(:SJIS)
  const_set(:CSWINDOWS31J, value) unless const_defined?(:CSWINDOWS31J)
  const_set(:PCK, value) unless const_defined?(:PCK)
  value = const_defined?(:Windows_1250) ? Windows_1250 : const_defined?(:WINDOWS_1250) ? WINDOWS_1250 : const_defined?(:CP1250) ? CP1250 : Name.new("Windows-1250").freeze
  const_set(:Windows_1250, value) unless const_defined?(:Windows_1250)
  const_set(:WINDOWS_1250, value) unless const_defined?(:WINDOWS_1250)
  const_set(:CP1250, value) unless const_defined?(:CP1250)
  value = const_defined?(:Windows_1251) ? Windows_1251 : const_defined?(:WINDOWS_1251) ? WINDOWS_1251 : const_defined?(:CP1251) ? CP1251 : Name.new("Windows-1251").freeze
  const_set(:Windows_1251, value) unless const_defined?(:Windows_1251)
  const_set(:WINDOWS_1251, value) unless const_defined?(:WINDOWS_1251)
  const_set(:CP1251, value) unless const_defined?(:CP1251)
  value = const_defined?(:Windows_1252) ? Windows_1252 : const_defined?(:WINDOWS_1252) ? WINDOWS_1252 : const_defined?(:CP1252) ? CP1252 : Name.new("Windows-1252").freeze
  const_set(:Windows_1252, value) unless const_defined?(:Windows_1252)
  const_set(:WINDOWS_1252, value) unless const_defined?(:WINDOWS_1252)
  const_set(:CP1252, value) unless const_defined?(:CP1252)
  value = const_defined?(:Windows_1253) ? Windows_1253 : const_defined?(:WINDOWS_1253) ? WINDOWS_1253 : const_defined?(:CP1253) ? CP1253 : Name.new("Windows-1253").freeze
  const_set(:Windows_1253, value) unless const_defined?(:Windows_1253)
  const_set(:WINDOWS_1253, value) unless const_defined?(:WINDOWS_1253)
  const_set(:CP1253, value) unless const_defined?(:CP1253)
  value = const_defined?(:Windows_1254) ? Windows_1254 : const_defined?(:WINDOWS_1254) ? WINDOWS_1254 : const_defined?(:CP1254) ? CP1254 : Name.new("Windows-1254").freeze
  const_set(:Windows_1254, value) unless const_defined?(:Windows_1254)
  const_set(:WINDOWS_1254, value) unless const_defined?(:WINDOWS_1254)
  const_set(:CP1254, value) unless const_defined?(:CP1254)
  value = const_defined?(:Windows_1257) ? Windows_1257 : const_defined?(:WINDOWS_1257) ? WINDOWS_1257 : const_defined?(:CP1257) ? CP1257 : Name.new("Windows-1257").freeze
  const_set(:Windows_1257, value) unless const_defined?(:Windows_1257)
  const_set(:WINDOWS_1257, value) unless const_defined?(:WINDOWS_1257)
  const_set(:CP1257, value) unless const_defined?(:CP1257)
  value = const_defined?(:IBM437) ? IBM437 : const_defined?(:CP437) ? CP437 : Name.new("IBM437").freeze
  const_set(:IBM437, value) unless const_defined?(:IBM437)
  const_set(:CP437, value) unless const_defined?(:CP437)
  value = const_defined?(:IBM720) ? IBM720 : const_defined?(:CP720) ? CP720 : Name.new("IBM720").freeze
  const_set(:IBM720, value) unless const_defined?(:IBM720)
  const_set(:CP720, value) unless const_defined?(:CP720)
  value = const_defined?(:IBM737) ? IBM737 : const_defined?(:CP737) ? CP737 : Name.new("IBM737").freeze
  const_set(:IBM737, value) unless const_defined?(:IBM737)
  const_set(:CP737, value) unless const_defined?(:CP737)
  value = const_defined?(:IBM775) ? IBM775 : const_defined?(:CP775) ? CP775 : Name.new("IBM775").freeze
  const_set(:IBM775, value) unless const_defined?(:IBM775)
  const_set(:CP775, value) unless const_defined?(:CP775)
  value = const_defined?(:CP850) ? CP850 : const_defined?(:IBM850) ? IBM850 : Name.new("CP850").freeze
  const_set(:CP850, value) unless const_defined?(:CP850)
  const_set(:IBM850, value) unless const_defined?(:IBM850)
  value = const_defined?(:IBM852) ? IBM852 : Name.new("IBM852").freeze
  const_set(:IBM852, value) unless const_defined?(:IBM852)
  value = const_defined?(:CP852) ? CP852 : Name.new("CP852").freeze
  const_set(:CP852, value) unless const_defined?(:CP852)
  value = const_defined?(:IBM855) ? IBM855 : Name.new("IBM855").freeze
  const_set(:IBM855, value) unless const_defined?(:IBM855)
  value = const_defined?(:CP855) ? CP855 : Name.new("CP855").freeze
  const_set(:CP855, value) unless const_defined?(:CP855)
  value = const_defined?(:IBM857) ? IBM857 : const_defined?(:CP857) ? CP857 : Name.new("IBM857").freeze
  const_set(:IBM857, value) unless const_defined?(:IBM857)
  const_set(:CP857, value) unless const_defined?(:CP857)
  value = const_defined?(:IBM860) ? IBM860 : const_defined?(:CP860) ? CP860 : Name.new("IBM860").freeze
  const_set(:IBM860, value) unless const_defined?(:IBM860)
  const_set(:CP860, value) unless const_defined?(:CP860)
  value = const_defined?(:IBM861) ? IBM861 : const_defined?(:CP861) ? CP861 : Name.new("IBM861").freeze
  const_set(:IBM861, value) unless const_defined?(:IBM861)
  const_set(:CP861, value) unless const_defined?(:CP861)
  value = const_defined?(:IBM862) ? IBM862 : const_defined?(:CP862) ? CP862 : Name.new("IBM862").freeze
  const_set(:IBM862, value) unless const_defined?(:IBM862)
  const_set(:CP862, value) unless const_defined?(:CP862)
  value = const_defined?(:IBM863) ? IBM863 : const_defined?(:CP863) ? CP863 : Name.new("IBM863").freeze
  const_set(:IBM863, value) unless const_defined?(:IBM863)
  const_set(:CP863, value) unless const_defined?(:CP863)
  value = const_defined?(:IBM864) ? IBM864 : const_defined?(:CP864) ? CP864 : Name.new("IBM864").freeze
  const_set(:IBM864, value) unless const_defined?(:IBM864)
  const_set(:CP864, value) unless const_defined?(:CP864)
  value = const_defined?(:IBM865) ? IBM865 : const_defined?(:CP865) ? CP865 : Name.new("IBM865").freeze
  const_set(:IBM865, value) unless const_defined?(:IBM865)
  const_set(:CP865, value) unless const_defined?(:CP865)
  value = const_defined?(:IBM866) ? IBM866 : const_defined?(:CP866) ? CP866 : Name.new("IBM866").freeze
  const_set(:IBM866, value) unless const_defined?(:IBM866)
  const_set(:CP866, value) unless const_defined?(:CP866)
  value = const_defined?(:IBM869) ? IBM869 : const_defined?(:CP869) ? CP869 : Name.new("IBM869").freeze
  const_set(:IBM869, value) unless const_defined?(:IBM869)
  const_set(:CP869, value) unless const_defined?(:CP869)
  value = const_defined?(:Windows_1258) ? Windows_1258 : const_defined?(:WINDOWS_1258) ? WINDOWS_1258 : const_defined?(:CP1258) ? CP1258 : Name.new("Windows-1258").freeze
  const_set(:Windows_1258, value) unless const_defined?(:Windows_1258)
  const_set(:WINDOWS_1258, value) unless const_defined?(:WINDOWS_1258)
  const_set(:CP1258, value) unless const_defined?(:CP1258)
  value = const_defined?(:MacCentEuro) ? MacCentEuro : const_defined?(:MACCENTEURO) ? MACCENTEURO : Name.new("macCentEuro").freeze
  const_set(:MacCentEuro, value) unless const_defined?(:MacCentEuro)
  const_set(:MACCENTEURO, value) unless const_defined?(:MACCENTEURO)
  value = const_defined?(:GB1988) ? GB1988 : Name.new("GB1988").freeze
  const_set(:GB1988, value) unless const_defined?(:GB1988)
  value = const_defined?(:MacCroatian) ? MacCroatian : const_defined?(:MACCROATIAN) ? MACCROATIAN : Name.new("macCroatian").freeze
  const_set(:MacCroatian, value) unless const_defined?(:MacCroatian)
  const_set(:MACCROATIAN, value) unless const_defined?(:MACCROATIAN)
  value = const_defined?(:MacCyrillic) ? MacCyrillic : const_defined?(:MACCYRILLIC) ? MACCYRILLIC : Name.new("macCyrillic").freeze
  const_set(:MacCyrillic, value) unless const_defined?(:MacCyrillic)
  const_set(:MACCYRILLIC, value) unless const_defined?(:MACCYRILLIC)
  value = const_defined?(:MacGreek) ? MacGreek : const_defined?(:MACGREEK) ? MACGREEK : Name.new("macGreek").freeze
  const_set(:MacGreek, value) unless const_defined?(:MacGreek)
  const_set(:MACGREEK, value) unless const_defined?(:MACGREEK)
  value = const_defined?(:MacIceland) ? MacIceland : const_defined?(:MACICELAND) ? MACICELAND : Name.new("macIceland").freeze
  const_set(:MacIceland, value) unless const_defined?(:MacIceland)
  const_set(:MACICELAND, value) unless const_defined?(:MACICELAND)
  value = const_defined?(:MacRoman) ? MacRoman : const_defined?(:MACROMAN) ? MACROMAN : Name.new("macRoman").freeze
  const_set(:MacRoman, value) unless const_defined?(:MacRoman)
  const_set(:MACROMAN, value) unless const_defined?(:MACROMAN)
  value = const_defined?(:MacRomania) ? MacRomania : const_defined?(:MACROMANIA) ? MACROMANIA : Name.new("macRomania").freeze
  const_set(:MacRomania, value) unless const_defined?(:MacRomania)
  const_set(:MACROMANIA, value) unless const_defined?(:MACROMANIA)
  value = const_defined?(:MacThai) ? MacThai : const_defined?(:MACTHAI) ? MACTHAI : Name.new("macThai").freeze
  const_set(:MacThai, value) unless const_defined?(:MacThai)
  const_set(:MACTHAI, value) unless const_defined?(:MACTHAI)
  value = const_defined?(:MacTurkish) ? MacTurkish : const_defined?(:MACTURKISH) ? MACTURKISH : Name.new("macTurkish").freeze
  const_set(:MacTurkish, value) unless const_defined?(:MacTurkish)
  const_set(:MACTURKISH, value) unless const_defined?(:MACTURKISH)
  value = const_defined?(:MacUkraine) ? MacUkraine : const_defined?(:MACUKRAINE) ? MACUKRAINE : Name.new("macUkraine").freeze
  const_set(:MacUkraine, value) unless const_defined?(:MacUkraine)
  const_set(:MACUKRAINE, value) unless const_defined?(:MACUKRAINE)
  value = const_defined?(:CP950) ? CP950 : Name.new("CP950").freeze
  const_set(:CP950, value) unless const_defined?(:CP950)
  value = const_defined?(:Big5_HKSCS_2008) ? Big5_HKSCS_2008 : const_defined?(:BIG5_HKSCS_2008) ? BIG5_HKSCS_2008 : const_defined?(:Big5_HKSCS) ? Big5_HKSCS : const_defined?(:BIG5_HKSCS) ? BIG5_HKSCS : Name.new("Big5-HKSCS").freeze
  const_set(:Big5_HKSCS_2008, value) unless const_defined?(:Big5_HKSCS_2008)
  const_set(:BIG5_HKSCS_2008, value) unless const_defined?(:BIG5_HKSCS_2008)
  const_set(:Big5_HKSCS, value) unless const_defined?(:Big5_HKSCS)
  const_set(:BIG5_HKSCS, value) unless const_defined?(:BIG5_HKSCS)
  value = const_defined?(:IBM037) ? IBM037 : const_defined?(:EBCDIC_CP_US) ? EBCDIC_CP_US : Name.new("IBM037").freeze
  const_set(:IBM037, value) unless const_defined?(:IBM037)
  const_set(:EBCDIC_CP_US, value) unless const_defined?(:EBCDIC_CP_US)
  value = const_defined?(:CP951) ? CP951 : Name.new("CP951").freeze
  const_set(:CP951, value) unless const_defined?(:CP951)
  value = const_defined?(:Stateless_ISO_2022_JP) ? Stateless_ISO_2022_JP : const_defined?(:STATELESS_ISO_2022_JP) ? STATELESS_ISO_2022_JP : Name.new("stateless-ISO-2022-JP").freeze
  const_set(:Stateless_ISO_2022_JP, value) unless const_defined?(:Stateless_ISO_2022_JP)
  const_set(:STATELESS_ISO_2022_JP, value) unless const_defined?(:STATELESS_ISO_2022_JP)
  value = const_defined?(:EucJP) ? EucJP : const_defined?(:EUCJP) ? EUCJP : const_defined?(:EUC_JP) ? EUC_JP : Name.new("EUC-JP").freeze
  const_set(:EucJP, value) unless const_defined?(:EucJP)
  const_set(:EUCJP, value) unless const_defined?(:EUCJP)
  const_set(:EUC_JP, value) unless const_defined?(:EUC_JP)
  value = const_defined?(:EucJP_ms) ? EucJP_ms : const_defined?(:EUC_JP_MS) ? EUC_JP_MS : const_defined?(:EUCJP_MS) ? EUCJP_MS : Name.new("eucJP-ms").freeze
  const_set(:EucJP_ms, value) unless const_defined?(:EucJP_ms)
  const_set(:EUC_JP_MS, value) unless const_defined?(:EUC_JP_MS)
  const_set(:EUCJP_MS, value) unless const_defined?(:EUCJP_MS)
  value = const_defined?(:CP51932) ? CP51932 : Name.new("CP51932").freeze
  const_set(:CP51932, value) unless const_defined?(:CP51932)
  value = const_defined?(:EUC_JIS_2004) ? EUC_JIS_2004 : const_defined?(:EUC_JISX0213) ? EUC_JISX0213 : Name.new("EUC-JIS-2004").freeze
  const_set(:EUC_JIS_2004, value) unless const_defined?(:EUC_JIS_2004)
  const_set(:EUC_JISX0213, value) unless const_defined?(:EUC_JISX0213)
  value = const_defined?(:EucKR) ? EucKR : const_defined?(:EUCKR) ? EUCKR : const_defined?(:EUC_KR) ? EUC_KR : Name.new("EUC-KR").freeze
  const_set(:EucKR, value) unless const_defined?(:EucKR)
  const_set(:EUCKR, value) unless const_defined?(:EUCKR)
  const_set(:EUC_KR, value) unless const_defined?(:EUC_KR)
  value = const_defined?(:EucTW) ? EucTW : const_defined?(:EUCTW) ? EUCTW : const_defined?(:EUC_TW) ? EUC_TW : Name.new("EUC-TW").freeze
  const_set(:EucTW, value) unless const_defined?(:EucTW)
  const_set(:EUCTW, value) unless const_defined?(:EUCTW)
  const_set(:EUC_TW, value) unless const_defined?(:EUC_TW)
  value = const_defined?(:GB2312) ? GB2312 : const_defined?(:EUC_CN) ? EUC_CN : const_defined?(:EucCN) ? EucCN : const_defined?(:EUCCN) ? EUCCN : Name.new("GB2312").freeze
  const_set(:GB2312, value) unless const_defined?(:GB2312)
  const_set(:EUC_CN, value) unless const_defined?(:EUC_CN)
  const_set(:EucCN, value) unless const_defined?(:EucCN)
  const_set(:EUCCN, value) unless const_defined?(:EUCCN)
  value = const_defined?(:GB12345) ? GB12345 : Name.new("GB12345").freeze
  const_set(:GB12345, value) unless const_defined?(:GB12345)
  value = const_defined?(:ISO_2022_JP) ? ISO_2022_JP : const_defined?(:ISO2022_JP) ? ISO2022_JP : Name.new("ISO-2022-JP").freeze
  const_set(:ISO_2022_JP, value) unless const_defined?(:ISO_2022_JP)
  const_set(:ISO2022_JP, value) unless const_defined?(:ISO2022_JP)
  value = const_defined?(:ISO_2022_JP_2) ? ISO_2022_JP_2 : const_defined?(:ISO2022_JP2) ? ISO2022_JP2 : Name.new("ISO-2022-JP-2").freeze
  const_set(:ISO_2022_JP_2, value) unless const_defined?(:ISO_2022_JP_2)
  const_set(:ISO2022_JP2, value) unless const_defined?(:ISO2022_JP2)
  value = const_defined?(:CP50220) ? CP50220 : Name.new("CP50220").freeze
  const_set(:CP50220, value) unless const_defined?(:CP50220)
  value = const_defined?(:CP50221) ? CP50221 : Name.new("CP50221").freeze
  const_set(:CP50221, value) unless const_defined?(:CP50221)
  value = const_defined?(:Windows_1256) ? Windows_1256 : const_defined?(:CP1256) ? CP1256 : const_defined?(:WINDOWS_1256) ? WINDOWS_1256 : Name.new("Windows-1256").freeze
  const_set(:Windows_1256, value) unless const_defined?(:Windows_1256)
  const_set(:CP1256, value) unless const_defined?(:CP1256)
  const_set(:WINDOWS_1256, value) unless const_defined?(:WINDOWS_1256)
  value = const_defined?(:WINDOWS_1255) ? WINDOWS_1255 : const_defined?(:CP1255) ? CP1255 : const_defined?(:Windows_1255) ? Windows_1255 : Name.new("Windows-1255").freeze
  const_set(:WINDOWS_1255, value) unless const_defined?(:WINDOWS_1255)
  const_set(:CP1255, value) unless const_defined?(:CP1255)
  const_set(:Windows_1255, value) unless const_defined?(:Windows_1255)
  value = const_defined?(:TIS_620) ? TIS_620 : Name.new("TIS-620").freeze
  const_set(:TIS_620, value) unless const_defined?(:TIS_620)
  value = const_defined?(:Windows_874) ? Windows_874 : const_defined?(:CP874) ? CP874 : const_defined?(:WINDOWS_874) ? WINDOWS_874 : Name.new("Windows-874").freeze
  const_set(:Windows_874, value) unless const_defined?(:Windows_874)
  const_set(:CP874, value) unless const_defined?(:CP874)
  const_set(:WINDOWS_874, value) unless const_defined?(:WINDOWS_874)
  value = const_defined?(:MacJapanese) ? MacJapanese : const_defined?(:MacJapan) ? MacJapan : const_defined?(:MACJAPANESE) ? MACJAPANESE : const_defined?(:MACJAPAN) ? MACJAPAN : Name.new("MacJapanese").freeze
  const_set(:MacJapanese, value) unless const_defined?(:MacJapanese)
  const_set(:MacJapan, value) unless const_defined?(:MacJapan)
  const_set(:MACJAPANESE, value) unless const_defined?(:MACJAPANESE)
  const_set(:MACJAPAN, value) unless const_defined?(:MACJAPAN)
  value = const_defined?(:ASCII) ? ASCII : const_defined?(:ANSI_X3_4_1968) ? ANSI_X3_4_1968 : const_defined?(:US_ASCII) ? US_ASCII : Name.new("US-ASCII").freeze
  const_set(:ASCII, value) unless const_defined?(:ASCII)
  const_set(:ANSI_X3_4_1968, value) unless const_defined?(:ANSI_X3_4_1968)
  const_set(:US_ASCII, value) unless const_defined?(:US_ASCII)
  value = const_defined?(:UTF_7) ? UTF_7 : const_defined?(:CP65000) ? CP65000 : Name.new("UTF-7").freeze
  const_set(:UTF_7, value) unless const_defined?(:UTF_7)
  const_set(:CP65000, value) unless const_defined?(:CP65000)
  value = const_defined?(:CP65001) ? CP65001 : const_defined?(:UTF_8) ? UTF_8 : Name.new("UTF-8").freeze
  const_set(:CP65001, value) unless const_defined?(:CP65001)
  const_set(:UTF_8, value) unless const_defined?(:UTF_8)
  value = const_defined?(:UTF_8_MAC) ? UTF_8_MAC : const_defined?(:UTF8_MAC) ? UTF8_MAC : const_defined?(:UTF_8_HFS) ? UTF_8_HFS : Name.new("UTF8-MAC").freeze
  const_set(:UTF_8_MAC, value) unless const_defined?(:UTF_8_MAC)
  const_set(:UTF8_MAC, value) unless const_defined?(:UTF8_MAC)
  const_set(:UTF_8_HFS, value) unless const_defined?(:UTF_8_HFS)
  value = const_defined?(:UTF_16) ? UTF_16 : Name.new("UTF-16").freeze
  const_set(:UTF_16, value) unless const_defined?(:UTF_16)
  value = const_defined?(:UTF_32) ? UTF_32 : Name.new("UTF-32").freeze
  const_set(:UTF_32, value) unless const_defined?(:UTF_32)
  value = const_defined?(:UTF8_DoCoMo) ? UTF8_DoCoMo : const_defined?(:UTF8_DOCOMO) ? UTF8_DOCOMO : Name.new("UTF8-DoCoMo").freeze
  const_set(:UTF8_DoCoMo, value) unless const_defined?(:UTF8_DoCoMo)
  const_set(:UTF8_DOCOMO, value) unless const_defined?(:UTF8_DOCOMO)
  value = const_defined?(:SJIS_DoCoMo) ? SJIS_DoCoMo : const_defined?(:SJIS_DOCOMO) ? SJIS_DOCOMO : Name.new("SJIS-DoCoMo").freeze
  const_set(:SJIS_DoCoMo, value) unless const_defined?(:SJIS_DoCoMo)
  const_set(:SJIS_DOCOMO, value) unless const_defined?(:SJIS_DOCOMO)
  value = const_defined?(:UTF8_KDDI) ? UTF8_KDDI : Name.new("UTF8-KDDI").freeze
  const_set(:UTF8_KDDI, value) unless const_defined?(:UTF8_KDDI)
  value = const_defined?(:ISO_2022_JP_KDDI) ? ISO_2022_JP_KDDI : Name.new("ISO-2022-JP-KDDI").freeze
  const_set(:ISO_2022_JP_KDDI, value) unless const_defined?(:ISO_2022_JP_KDDI)
  value = const_defined?(:SJIS_KDDI) ? SJIS_KDDI : Name.new("SJIS-KDDI").freeze
  const_set(:SJIS_KDDI, value) unless const_defined?(:SJIS_KDDI)
  value = const_defined?(:STATELESS_ISO_2022_JP_KDDI) ? STATELESS_ISO_2022_JP_KDDI : const_defined?(:Stateless_ISO_2022_JP_KDDI) ? Stateless_ISO_2022_JP_KDDI : Name.new("stateless-ISO-2022-JP-KDDI").freeze
  const_set(:STATELESS_ISO_2022_JP_KDDI, value) unless const_defined?(:STATELESS_ISO_2022_JP_KDDI)
  const_set(:Stateless_ISO_2022_JP_KDDI, value) unless const_defined?(:Stateless_ISO_2022_JP_KDDI)
  value = const_defined?(:UTF8_SOFTBANK) ? UTF8_SOFTBANK : const_defined?(:UTF8_SoftBank) ? UTF8_SoftBank : Name.new("UTF8-SoftBank").freeze
  const_set(:UTF8_SOFTBANK, value) unless const_defined?(:UTF8_SOFTBANK)
  const_set(:UTF8_SoftBank, value) unless const_defined?(:UTF8_SoftBank)
  value = const_defined?(:SJIS_SOFTBANK) ? SJIS_SOFTBANK : const_defined?(:SJIS_SoftBank) ? SJIS_SoftBank : Name.new("SJIS-SoftBank").freeze
  const_set(:SJIS_SOFTBANK, value) unless const_defined?(:SJIS_SOFTBANK)
  const_set(:SJIS_SoftBank, value) unless const_defined?(:SJIS_SoftBank)
  value = const_defined?(:BINARY) ? BINARY : const_defined?(:ASCII_8BIT) ? ASCII_8BIT : Name.new("ASCII-8BIT").freeze
  const_set(:BINARY, value) unless const_defined?(:BINARY)
  const_set(:ASCII_8BIT, value) unless const_defined?(:ASCII_8BIT)
  value = const_defined?(:BIG5) ? BIG5 : const_defined?(:Big5) ? Big5 : Name.new("Big5").freeze
  const_set(:BIG5, value) unless const_defined?(:BIG5)
  const_set(:Big5, value) unless const_defined?(:Big5)
  value = const_defined?(:BIG5_UAO) ? BIG5_UAO : const_defined?(:Big5_UAO) ? Big5_UAO : Name.new("Big5-UAO").freeze
  const_set(:BIG5_UAO, value) unless const_defined?(:BIG5_UAO)
  const_set(:Big5_UAO, value) unless const_defined?(:Big5_UAO)
  value = const_defined?(:CESU_8) ? CESU_8 : Name.new("CESU-8").freeze
  const_set(:CESU_8, value) unless const_defined?(:CESU_8)
  value = const_defined?(:Emacs_Mule) ? Emacs_Mule : const_defined?(:EMACS_MULE) ? EMACS_MULE : Name.new("Emacs-Mule").freeze
  const_set(:Emacs_Mule, value) unless const_defined?(:Emacs_Mule)
  const_set(:EMACS_MULE, value) unless const_defined?(:EMACS_MULE)
  value = const_defined?(:CP949) ? CP949 : Name.new("CP949").freeze
  const_set(:CP949, value) unless const_defined?(:CP949)
end
