require "fileutils"
require "open3"
require "rbconfig"

module Rules
  PLACE = File.expand_path("../rules", __dir__)
  PINNED = File.join(PLACE, "lean.pin")
  BELIEVED = %w[propext Quot.sound Classical.choice].freeze

  def self.build(work)
    return if respond_to?(:rule_start)

    version, commit = File.read(PINNED).split.last(2)
    told = begin
      Open3.capture2e("lean", "--version").first
    rescue SystemCallError => error
      error.message
    end
    told.include?("version #{version}") && told.include?(commit) or abort("the rules need Lean #{version} #{commit}, and lean says: #{told}")
    home = Open3.capture2("lean", "--print-prefix").first.strip
    place = File.join(work, "rules")
    FileUtils.mkdir_p(place)
    sources = Dir.glob(File.join(PLACE, "*.lean")).sort.map { |file| prove(file, place) }
    headers = RbConfig::CONFIG.values_at("rubyhdrdir", "rubyarchhdrdir") << File.join(home, "include")
    library = File.join(home, "lib", "lean")
    made = File.join(place, "rules.so")
    done = system("gcc", "-O1", "-w", "-fPIC", "-shared", *headers.map { |path| "-I#{path}" }, "-o", made, File.join(PLACE, "door.c"), *sources, "-L#{library}", "-lleanshared", "-Wl,-rpath,#{library}")
    abort("the rules do not build") unless done
    require made
  end

  def self.prove(file, place)
    made = File.join(place, "#{File.basename(file, ".lean")}.c")
    told, status = Open3.capture2e("lean", "-R", PLACE, "-c", made, file)
    told.force_encoding(Encoding::UTF_8)
    abort("#{file} is not proven\n#{told}") unless status.success?
    others = told.scan(/depends on axioms: \[([^\]]*)\]/).flatten.flat_map { |list| list.split(/,\s*/) }.uniq - BELIEVED
    abort("#{file} rests on #{others.join(" ")}") if others.any?
    asked, shown = File.read(file, encoding: "UTF-8").scan(/^theorem (\S+)/).flatten, told.scan(/^'(\S+)' (?:depends|does not)/).flatten
    abort("#{file} does not show what #{(asked - shown).join(" ")} rests on") if (asked - shown).any?
    made
  end
end
