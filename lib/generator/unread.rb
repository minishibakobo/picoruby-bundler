require_relative "answer"

class Unread
  FUNCTION = /^(?:[\w* ]+\n?)\(?\b(?<name>\w+)\)?\((?<list>[^;{}()]*(?:\([^()]*\)[^;{}()]*)*)\)\s*(?<body>\{(?:[^{}]|\g<body>)*\})/
  GIVEN = /\A\(*(?:[1-9]\d*|true)\)*\z/

  def initialize(text)
    @places = text.to_enum(:scan, FUNCTION).to_h do
      name, list, body = $~[:name], $~[:list], $~[:body]
      words = Answer.parameters("#{name}(#{list})").map(&:first)
      [name, words.each_index.select { |place| words[place] && !body.match?(/\b#{words[place]}\b/) }]
    end
  end

  def asked?(source) = Answer.calls(source[/\{.*/m].to_s).any? { |name, words| @places.fetch(name, []).any? { |place| words[place]&.strip&.match?(GIVEN) } }
end
