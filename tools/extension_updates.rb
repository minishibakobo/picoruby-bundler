require "json"
require "open-uri"
root = File.expand_path("../mrbgems", __dir__)
outdated = 0

Dir[File.join(root, "*-native/mrbgem.rake")].sort.each do |file|
  source = File.read(file)
  name = source[/CRubyExtension\.unpack\(spec, ['"]([^'"]+)['"]/, 1] or next
  built = source.scan(/version = ['"](\d[\d.]*)['"]|['"](\d[\d.]*)['"] => ['"]\h{64}['"]/).flatten.compact
  versions = JSON.parse(URI.open("https://rubygems.org/api/v1/versions/#{name}.json", &:read))
  latest = versions.reject { it["prerelease"] }.select { it["platform"] == "ruby" }.max_by { Gem::Version.new(it["number"]) }
  current = built.include?(latest["number"])
  outdated += 1 unless current
  puts "#{current ? "ok" : "OLD"} #{name} #{built.join(", ")}#{" -> #{latest["number"]} #{latest["sha"]}" unless current}"
end

exit(outdated == 0 ? 0 : 1)
