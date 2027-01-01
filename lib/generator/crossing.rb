class Crossing
  HERE = /^(?!static\b|typedef\b|else\b)((?:__attribute__\(\(\w+\)\)\s*)?\w[\w *]*?[\s*])(\w+)(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\))\s*\{/
  SEAMS, NEAR = "crossing.h", "entrance.h"
  WORDS = %w[void char int long double unsigned const enum struct word size_t ptrdiff_t uintptr_t uint8_t uint32_t].freeze
  LIKE = { "VALUE" => "unsigned long", "ID" => "unsigned long", "size_t" => "unsigned long" }.freeze
  PLAIN = [*%w[void char int long unsigned const], *LIKE.keys].freeze

  def self.write(place, fixed)
    near, far, seam = %w[cruby.c picoruby.c seam.h].map { |name| File.read(File.join(fixed, name)) }
    far += Dir.glob(File.join(fixed, "*.h")).sort.map { |file| File.read(file) }.join
    words = WORDS + seam.scan(/^(?:enum|struct) (\w+) \{/).flatten
    File.write(File.join(place, SEAMS), "#{told(near + far, words).join("\n")}\n")
    File.write(File.join(place, NEAR), "#{told(near, PLAIN).map { |text| text.gsub(/\b(?:#{LIKE.keys.join("|")})\b/, LIKE) }.join("\n")}\n")
  end

  def self.told(source, words)
    source.scan(HERE).filter_map do |head, name, list|
      next if name.start_with?("rb_", "ruby_") || (head.sub(/\A\w+\(\(.*\)\)/, "").scan(/\w+/) - words).any?

      given = list[1..-2].scan(/(?:[^(),]|\((?:[^()]|\([^()]*\))*\))+/).map { |item| item.include?("(") ? item.gsub(/\(\*\w*\)/, " ") : item.sub(/\b\w+\s*\z/) { item.strip == "void" ? $& : "" } }
      "#{head.gsub(/\s+/, " ")}#{name}#{list};" if (given.join(" ").scan(/\w+/) - words).empty?
    end.uniq
  end
end
