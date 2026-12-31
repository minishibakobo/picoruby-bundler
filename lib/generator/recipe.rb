require "prism"

class Recipe
  Part = Data.define(:name, :features, :needs)

  LOADER = File.expand_path("../../fixed/loader", __dir__)

  def initialize(tree, library, names, flags)
    @tree, @library, @names, @flags = tree, library, names, flags
  end

  def text
    <<~RUBY
      load #{original.dump}

      MRuby.each_target do |build|
        build.gems.each { |part| part.lazy_init = true if #{late.sort.inspect}.include?(part.name) }
        next unless build.name == "host"

        build.gem #{LOADER.dump}
        build.linker.flags << "-rdynamic" << #{@names.map { |name| "-Wl,-u,#{name}" }.join(" ").dump}
        at_exit { File.write(#{@flags.dump}, Dir.chdir(MRUBY_ROOT) { [build.cc.command, *build.cc.all_flags].join(" ") }) }
      end
    RUBY
  end

  def late
    held = parts.flat_map(&:features)
    found = parts.select { |part| part.features.any? { |feature| @library.replaces?(feature, held) } }.map(&:name)
    loop do
      more = parts.select { |part| part.needs.intersect?(found) }.map(&:name) - found
      return found if more.empty?

      found += more
    end
  end

  private

  def original = File.join(@tree, "build_config", "default.rb")

  def parts
    @parts ||= begin
      words = Dir.glob(File.join(@tree, "**", "mrbgem.rake")).sort.to_h { |file| [file, calls(Prism.parse_file(file).value).filter_map { |call| string(call) }] }
      names = words.keys.map { |file| File.basename(File.dirname(file)) }
      words.map do |file, list|
        name = File.basename(File.dirname(file))
        Part.new(name, [name[/-(.*)/, 1], *(list - names)].compact, (list & names) - [name])
      end
    end
  end

  def calls(node) = [*(node if node.is_a?(Prism::CallNode)), *node.compact_child_nodes.flat_map { |child| calls(child) }]

  def string(call)
    word = call.arguments&.arguments&.first
    word.unescaped if word.is_a?(Prism::StringNode)
  end
end
