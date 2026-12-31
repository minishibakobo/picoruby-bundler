class Region
  ROUND = /(?<round>\((?:[^()]|\g<round>)*\))/
  MARK = /\b\w*setjmp\s*#{ROUND}/
  LEAP = /(?<store>=\s*(?<state>\w+)\s*;\s*)\b\w*longjmp\s*\(\s*(?<place>#{ROUND})\s*,[^;]*;/

  def self.turned(text)
    return text unless text.match?(/\b\w*(?:set|long)jmp\s*\(/)

    owns = text.to_enum(:scan, MARK).filter_map { $~[:round][/\A[\s(]*(\w+)\s*\.\s*\w+[\s)]*\z/, 1] }.uniq
    text = owns.reduce(text) { |held, own| kept(held, own) }
    text = text.gsub(LEAP) { "#{$~[:store]}root_leap(#{$~[:place]}, #{$~[:state]});" }
    text.gsub(/\b(?:__builtin_|_)?longjmp\s*#{ROUND}/) { "absent(\"#{text[/\A[^({]*?(\w+)\s*\(/, 1]}\")" }
  end

  def self.kept(text, own)
    room = "#{own}_room"
    left = /\b\w+\s*->\s*\w+\s*=\s*#{own}\s*\.\s*\w+\s*;/
    held = /\bstruct\s+\w+\s+#{own}\s*;/
    raise "where #{own} begins and ends is not read in: #{text[/\A[^{]*/].strip}" unless text.match?(held) && text.match?(left)

    text = text.gsub(held) { "#{$&} long #{room}[64];" }.gsub(left) { "#{$&} root_region_end(#{room});" }
    text.gsub(MARK) { $~[:round].match?(/\A[\s(]*#{own}\b/) ? "root_region(#{room}, root_mark(root_region_begin(#{room}, #{$~[:round]})))" : $& }
  end
end
