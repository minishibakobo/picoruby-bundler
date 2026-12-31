require "prism"

class Library
  NATIVE = ".#{RbConfig::CONFIG.fetch("DLEXT")}"
  PREFIX = RbConfig::CONFIG.fetch("prefix")
  PLACES = %w[rubylibdir rubyarchdir].map { |name| RbConfig::CONFIG.fetch(name).delete_prefix("#{PREFIX}/") }

  def initialize(output) = @output = output

  def write
    PLACES.each { |place| copy(place) }
  end

  def extend(built)
    place = PLACES.last
    built.each do |file, from|
      next unless File.file?(File.join(PREFIX, place, file))

      to = File.join(@output, place, file)
      FileUtils.mkdir_p(File.dirname(to))
      FileUtils.cp(from, to)
      Library.lead(to)
    end
  end

  def self.lead(file)
    name = File.basename(file, NATIVE)
    text = "__load_extension(File.join(__dir__, #{"#{name}#{NATIVE}".dump}), #{"Init_#{name}".dump})\n"
    File.write("#{file}.rb", text)
    plain = file.delete_suffix(NATIVE) + ".rb"
    File.write(plain, text) unless File.exist?(plain)
  end

  def path(feature)
    PLACES.map { |place| File.join(PREFIX, place, "#{feature.delete_suffix(".rb")}.rb") }.find { |file| File.file?(file) }
  end

  def replaces?(feature, held)
    file = path(feature)
    !!file && adds?(feature) && complete?(file, held - [feature])
  end

  def features(file) = asked(Prism.parse_file(file).value, file)

  private

  def copy(place)
    Dir.glob("**/*", base: File.join(PREFIX, place)).sort.each do |file|
      from = File.join(PREFIX, place, file)
      next if !File.file?(from) || from.end_with?(NATIVE)

      to = File.join(@output, place, file)
      FileUtils.mkdir_p(File.dirname(to))
      FileUtils.cp(from, to)
    end
  end

  def adds?(feature)
    names = Prism.parse_file(path(feature)).value.statements.body.filter_map { |node| node.constant_path.slice if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) }
    program = "exit(ARGV.none? { |name| Object.const_defined?(name) })"
    names.any? && system(RbConfig.ruby, "--disable-gems", "-e", program, *names)
  end

  def complete?(start, held)
    waiting = [start]
    seen = {}
    while (file = waiting.shift)
      next if seen[file]

      seen[file] = true
      features(file).each do |feature|
        next if held.include?(feature)

        found = path(feature)
        return false if found.nil? && native?(feature)

        waiting << found if found
      end
    end
    true
  end

  def native?(feature)
    PLACES.any? { |place| File.file?(File.join(PREFIX, place, "#{feature.delete_suffix(NATIVE)}#{NATIVE}")) }
  end

  def asked(node, file)
    return [] if node.is_a?(Prism::DefNode)

    [*feature_of(node, file), *node.compact_child_nodes.flat_map { |child| asked(child, file) }]
  end

  def feature_of(node, file)
    return unless node.is_a?(Prism::CallNode) && node.receiver.nil? && node.arguments&.arguments&.one?

    word = node.arguments.arguments.first
    return unless word.is_a?(Prism::StringNode)

    [relative(File.expand_path(word.unescaped, File.dirname(file))), word.unescaped].find { |feature| path(feature) || native?(feature) }
  end

  def relative(path)
    place = PLACES.map { |name| "#{File.join(PREFIX, name)}/" }.find { |name| path.start_with?(name) }
    place ? path.delete_prefix(place) : path
  end
end
