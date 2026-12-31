class Region
  OPEN = /\bstruct\s+\w+\s+(?<own>\w+)\s*;(?<set>(?:\s*(?:\k<own>\s*\.[^;=]*=[^;]*|\w+\s*\(\s*&\s*\k<own>\s*\.\s*\w+\s*\)|\s*);)+)/

  def self.turned(text)
    return text unless text.match?(/setjmp\s*\(/)

    text.scan(OPEN).map(&:first).uniq.reduce(text) { |held, own| closed(held, own) || held }
  end

  def self.closed(text, own)
    mark = /\(\s*__builtin_expect\s*\(\s*!!\s*\(\s*\w*setjmp\s*(?<round>\((?:[^()]|\g<round>)*\))\s*\)\s*,\s*0\s*\)\s*\)/
    taken = /\(\s*#{mark}\s*\?\s*\w+\s*\((?:[^()]|\([^()]*\))*\)\s*:\s*\(\s*\(void\)\s*\([^()]*&\s*#{own}\s*\)\s*,\s*0\s*\)\s*\)/
    left = /\b\w+\s*->\s*\w+\s*=\s*#{own}\s*\.\s*\w+\s*;\s*(?:\w+\s*\(\s*&\s*#{own}\s*\.\s*\w+\s*\)\s*;)?/
    return unless text.match?(taken) && text.match?(left)

    text.gsub(OPEN) { $~[:own] == own ? "long #{own}[64];" : $& }.gsub(taken) { "root_region(#{own}, root_mark(root_region_begin(#{own})))" }.gsub(left) { "root_region_end(#{own});" }
  end
end
