class Recipe
  Part = Data.define(:name, :features, :brings, :runs)

  NAMES = %w[MRB_USE_ALL_SYMBOLS MRB_USE_DEBUG_HOOK].freeze
  LOADER = File.expand_path("../../fixed/loader", __dir__)

  def initialize(tree, library, names, flags, program = nil, built = nil, types = [])
    @tree, @library, @names, @flags, @program, @built, @types = tree, library, names, flags, program, built, types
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

        build.gem #{LOADER.dump}
        build.linker.flags << "-rdynamic" << #{@names.map { |name| "-Wl,-u,#{name}" }.join(" ").dump}
        at_exit do
          require "mruby/compile_commands"
          MRuby::CompileCommands.write
          File.write(#{@flags.dump}, Dir.chdir(MRUBY_ROOT) { [build.cc.command, *build.cc.all_flags].join(" ") })
        end
      end
    RUBY
  end

  def late
    return [] unless @built

    parts.select { |part| @library.clashes?(part.brings) || part.features.any? { |feature| @library.brings?(feature, part.brings.map(&:last)) } }.map(&:name)
  end

  def kinds
    return [] unless @built

    names = @types - brings(vm).map(&:last) - @built.machine.first.fields.filter_map { |name, type| name.delete_suffix("_class").capitalize if type == "struct RClass *" && name.end_with?("_class") }
    parts.select { |part| (part.brings.map(&:last) & names).any? }.map(&:name)
  end

  private

  def programs = parts.select { |part| part.runs && (@program.nil? || part.name.end_with?("-#{@program}")) }.map(&:name).uniq

  def vm = File.dirname(@built.machine.first.file, 2)

  def original = File.join(@tree, "build_config", "default.rb")

  def parts
    @parts ||= begin
      held = Dir.glob(File.join(@tree, "**", "mrbgem.rake")).sort.to_h { |file| [file, calls(Ruby::Prism.parse_file(file).value)] }
      words = held.transform_values { |list| list.filter_map { |call| string(call) } }
      names = words.keys.map { |file| File.basename(File.dirname(file)) }
      words.map do |file, list|
        name = File.basename(File.dirname(file))
        Part.new(name, [name[/-(.*)/, 1], *(list - names)].compact, brings(File.dirname(file)), held[file].any? { |call| call.name == :<< && call.receiver.is_a?(Ruby::Prism::CallNode) && call.receiver.name == :bins })
      end
    end
  end

  def brings(place)
    written = Dir.glob(File.join(place, "mrblib", "**", "*.rb")).sort.flat_map { |file| tops(Ruby::Prism.parse_file(file).value) }
    defined = @built ? @built.parts.select { |part| part.file.start_with?(File.join(place, "src", "")) }.flat_map(&:brings) : []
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
