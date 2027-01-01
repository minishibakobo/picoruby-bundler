class Literals
  STEP = /\b(?<place>\w+) = new_sym\(\w+, \w+\((?<name>\w+)\)\);|\bOP_(?<kind>GETMCNST|SEND), cursp\(\), (?<held>\w+)/

  def self.found(compilers)
    found = compilers.flat_map { |text| text.split(/^\s*case \w+_NODE:/).drop(1) }.filter_map { |part| called(part) unless part.match?(/\bcodegen\(/) }.uniq
    found.empty? ? abort("the compiler of PicoRuby shows no literal that it makes with a call") : found
  end

  def self.called(part)
    places, home = {}, nil
    part.scan(STEP) do
      found = $~
      next places[found[:place]] = found[:name] if found[:place]
      next home = places[found[:held]] if found[:kind] == "GETMCNST"

      return [home, places[found[:held]]] if home && places[found[:held]]
    end
    nil
  end
  private_class_method :called
end
