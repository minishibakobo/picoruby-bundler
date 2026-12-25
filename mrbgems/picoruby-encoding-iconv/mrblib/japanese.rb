module CRubyCoreTranscoder
  module Japanese
    WIDE_KANA = "。「」、・ヲァィゥェォャュョッーアイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワン゛゜"
    private_constant :WIDE_KANA

    module_function

    def widened(text)
      return text unless text.match?(/[｡-ﾟ]/)
      text.gsub(/([ｶ-ﾄﾊ-ﾎｳ])ﾞ|([ﾊ-ﾎ])ﾟ/) { $1 == "ｳ" ? "ヴ" : (($1 || $2).tr("｡-ﾟ", WIDE_KANA).ord + ($1 ? 1 : 2)).chr("UTF-8") }.tr("｡-ﾟ", WIDE_KANA)
    end

    def shifted(lead, trail)
      first = (lead - 0x21) / 2 + 0x81
      first += 0x40 if first > 0x9f
      return [first, trail + 0x7e] if lead.even?
      [first, trail + (trail >= 0x60 ? 0x20 : 0x1f)]
    end

    def unshifted(first, second)
      first -= 0x40 if first >= 0xe0
      lead = (first - 0x81) * 2 + 0x21
      return [lead + 1, second - 0x7e] if second >= 0x9f
      [lead, second - (second >= 0x80 ? 0x20 : 0x1f)]
    end

    def extensions
      @extensions ||= (0xed..0xee).each_with_object({}) do |first, found|
        [*0x40..0x7e, *0x80..0xfc].each do |second|
          bytes = [first, second].pack("CC")
          text = Encoding.__iconv(bytes, "UTF-8", "CP932") { ["", 2, true] }
          usual = Encoding.__iconv(text, "CP932", "UTF-8") { ["", 1, true] }
          found[usual] = bytes if usual.getbyte(0).to_i >= 0xfa
        end
      end
    end

    def from_iso2022(bytes)
      mode = nil
      bytes.b.split(/(\e\$[@B]|\e\([BJI])/n).each_with_object("".b) do |part, result|
        if part.start_with?("\e")
          mode = {"$" => :kanji, "(I" => :kana}.find { |mark, _| part[1..].start_with?(mark) }&.last
        elsif mode == :kanji
          codes = part.unpack("C*")
          while codes.size > 1
            codes.shift && result << "\n" and next if codes[0] == 10
            result << shifted(codes.shift, codes.shift).pack("CC")
          end
          result << codes.pack("C*")
        else
          result << (mode == :kana ? part.unpack("C*").map { it | 0x80 }.pack("C*") : part)
        end
      end
    end

    def from_euc(bytes)
      codes = bytes.unpack("C*")
      result = []
      until codes.empty?
        code = codes.shift
        if code == 0x8e && codes[0] then result << codes.shift
        elsif code >= 0xa1 && codes[0].to_i >= 0xa1 then result.concat(shifted(code & 0x7f, codes.shift & 0x7f))
        else result << (code < 0x80 ? code : 0xff)
        end
      end
      result.pack("C*")
    end

    def each_code(bytes)
      codes = bytes.unpack("C*")
      until codes.empty?
        code = codes.shift
        next yield(:ascii, [code]) if code < 0x80
        next yield(:kana, [code & 0x7f]) if (0xa1..0xdf).include?(code)
        pair = [code, codes.shift]
        pair = extensions[pair.pack("CC")]&.unpack("C*") || pair if code >= 0xfa
        yield(:kanji, unshifted(*pair))
      end
    end

    def to_iso2022(bytes)
      mode = :ascii
      result = "".b
      each_code(bytes) do |kind, codes|
        result << {ascii: "\e(B", kana: "\e(I", kanji: "\e$B"}[kind] unless mode == kind
        mode = kind
        result << codes.pack("C*")
      end
      mode == :ascii ? result : result << "\e(B"
    end

    def to_euc(bytes)
      result = "".b
      each_code(bytes) do |kind, codes|
        result << "\x8e".b if kind == :kana
        result << (kind == :ascii ? codes : codes.map { it | 0x80 }).pack("C*")
      end
      result
    end
  end
end
