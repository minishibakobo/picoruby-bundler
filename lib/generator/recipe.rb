class Recipe
  Part = Data.define(:name, :features, :brings, :runs)

  DEFINED = /\bmrb_define_(class|module)(?:_id)?\s*\(\s*\w+\s*,\s*(?:MRB_SYM\(\s*(\w+)\s*\)|"(\w+)")/
  PROGRAMS = "picoruby-bundler"
  NAMES = %w[MRB_USE_ALL_SYMBOLS MRB_USE_DEBUG_HOOK].freeze
  LOADER = File.expand_path("../../fixed/loader", __dir__)
  ADDED = File.expand_path("../../mrbgems/*/mrbgem.rake", __dir__)

  def initialize(tree, cruby, library, names, flags, program = nil)
    @tree, @cruby, @library, @names, @flags, @program = tree, cruby, library, names, flags, program
  end

  def text
    <<~RUBY
      load #{original.dump}

      MRuby.each_target do |build|
        next unless build.name == "host"

        build.compilers.each { |compiler| compiler.defines.push(*#{NAMES.inspect}) }
        build.gems.each(&:setup)
        build.gems.setup_dependencies(build)
        needed = #{programs.sort.inspect}
        while (more = build.gems.select { |part| needed.include?(part.name) }.flat_map { |part| part.dependencies.map { |need| need[:gem] } }.uniq - needed).any?
          needed += more
        end
        late = #{late.sort.inspect} | (#{kinds.sort.inspect} - needed)
        while (more = build.gems.reject { |part| late.include?(part.name) || part.dependencies.none? { |need| late.include?(need[:gem]) } }).any?
          late += more.map(&:name)
        end
        build.gems.each { |part| part.lazy_init = true if late.include?(part.name) }

        Rake::Task.define_task(#{PROGRAMS.dump} => [*build.bins, *build.gems.flat_map(&:bins)].uniq.map { |name| build.exefile(File.join(build.build_dir, "bin", name)) })
        #{[LOADER, *added].map { |place| "build.gem #{place.dump}" }.join("\n        ")}
        build.linker.flags << "-rdynamic" << #{@names.map { |name| "-Wl,-u,#{name}" }.join(" ").dump}
        at_exit { File.write(#{@flags.dump}, Dir.chdir(MRUBY_ROOT) { [build.cc.command, *build.cc.all_flags].join(" ") }) }
      end
    RUBY
  end

  def late
    parts.select { |part| @library.clashes?(part.brings) || part.features.any? { |feature| @library.brings?(feature, part.brings.map(&:last)) } }.map(&:name)
  end

  def kinds
    table = Dir.glob(File.join(@cruby, "*.c")).sort.filter_map { |file| File.binread(file)[/\bchar \w+\[\]\[\d+\] = \{(.*?)\};/m, 1] }.map { |text| text.scan(/"(\w+)"/).flatten }.find { |words| (words & %w[nil true false]).size == 3 } || []
    names = table - brings(vm).map(&:last) - File.read(File.join(vm, "include", "mruby.h")).scan(/\bstruct RClass \*(\w+)_class;/).flatten.map(&:capitalize)
    parts.select { |part| (part.brings.map(&:last) & names).any? }.map(&:name)
  end

  private

  def programs = parts.select { |part| part.runs && (@program.nil? || part.name.end_with?("-#{@program}")) }.map(&:name).uniq

  def added = Dir.glob(ADDED).sort.map { |file| File.dirname(file) }

  def vm = Dir.glob(File.join(@tree, "**", "include", "mruby.h")).sort.first.then { |file| File.dirname(file, 2) }

  def original = File.join(@tree, "build_config", "default.rb")

  def parts
    @parts ||= begin
      words = Dir.glob(File.join(@tree, "**", "mrbgem.rake")).sort.to_h { |file| [file, calls(Ruby::Prism.parse_file(file).value).filter_map { |call| string(call) }] }
      names = words.keys.map { |file| File.basename(File.dirname(file)) }
      words.map do |file, list|
        name = File.basename(File.dirname(file))
        Part.new(name, [name[/-(.*)/, 1], *(list - names)].compact, brings(File.dirname(file)), File.read(file).match?(/\bbins\s*<</))
      end
    end
  end

  def brings(place)
    written = Dir.glob(File.join(place, "mrblib", "**", "*.rb")).sort.flat_map { |file| tops(Ruby::Prism.parse_file(file).value) }
    defined = Dir.glob(File.join(place, "src", "**", "*.c")).sort.flat_map { |file| File.binread(file).scan(DEFINED).map { |kind, *words| [kind, words.compact.first] } }
    (written + defined).uniq
  end

  def tops(node)
    return [[node.constant_path.is_a?(Ruby::Prism::ConstantReadNode) ? node.class.name[/(\w+)Node/, 1].downcase : nil, node.constant_path.slice[/[A-Z]\w*/]]] if node.is_a?(Ruby::Prism::ClassNode) || node.is_a?(Ruby::Prism::ModuleNode)

    node.compact_child_nodes.flat_map { |child| tops(child) }
  end

  def calls(node) = [*(node if node.is_a?(Ruby::Prism::CallNode)), *node.compact_child_nodes.flat_map { |child| calls(child) }]

  def string(call)
    word = call.arguments&.arguments&.first
    word.unescaped if word.is_a?(Ruby::Prism::StringNode)
  end
end
