class Frameless
  CURLY = /(?<curly>\{(?:[^{}]|\g<curly>)*\}){0}/

  def initialize(names)
    @start = /(?<=[;{}])(?<head>\s*(?:const\s+)?(?:struct\s+)?(?:#{names.join("|")})\s*\*\s*(?:const\s+)?)(?<name>\w+)\s*(?:=(?!=)[^;]*)?;/ if names.any?
  end

  def fold(text)
    return text unless @start && text.match?(@start)

    text.scan(@start).map(&:last).uniq.reduce(text) { |line, name| without(line, name) || line }
  end

  private

  def without(text, name)
    left = text.sub(/#{@start}/) { $~[:name] == name ? "" : $~[0] }
    left = text.gsub(@start) { $~[:name] == name ? "" : $~[0] } if left == text
    nil while left.gsub!(/(?<=[;{}])\s*#{name}\s*=(?!=)[^;{}]*;/, "")
    nil while left.sub!(/#{CURLY}\bif\s*\(\s*#{name}\s*(?:&&(?:(?!\|\|)[^{};])*)?\)\s*(?<gone>\g<curly>)(?:\s*else\s*(?<other>\g<curly>))?/) do
      return if $~[:gone].match?(/\breturn\b/)

      $~[:other] || ";"
    end
    nil while left.sub!(/#{CURLY}\bif\s*\(\s*!\s*#{name}\s*(?:\|\|(?:(?!&&)[^{};])*)?\)\s*(?<own>\g<curly>)(?:\s*else\s*(?<gone>\g<curly>))?/) do
      return if $~[:gone]&.match?(/\breturn\b/)

      $~[:own]
    end
    left unless left.match?(/\b#{name}\b/)
  end
end
