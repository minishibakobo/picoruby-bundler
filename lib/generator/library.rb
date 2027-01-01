class Library
  NATIVE = ".#{RbConfig::CONFIG.fetch("DLEXT")}"
  OTHER = "-picoruby"
  PREFIX = RbConfig::CONFIG.fetch("prefix")
  PLACES = %w[rubylibdir rubyarchdir].map { |name| RbConfig::CONFIG.fetch(name).delete_prefix("#{PREFIX}/") }

  def initialize(output, published = nil) = (@output, @published = output, published)

  def write
    PLACES.each { |place| copy(place) }
    File.write(File.join(@output, PLACES.last, "rbconfig.rb"), "\nRbConfig::CONFIG[\"arch\"] += #{OTHER.dump}\n", mode: "a")
  end

  def extend(built)
    place = PLACES.last
    built.each do |file, from|
      next unless File.file?(File.join(PREFIX, place, file))

      to = File.join(@output, place, file)
      FileUtils.mkdir_p(File.dirname(to))
      FileUtils.cp(from, to)
    end
  end

  def path(feature)
    PLACES.map { |place| File.join(PREFIX, place, "#{feature.delete_suffix(".rb")}.rb") }.find { |file| File.file?(file) }
  end

  def clashes?(brought) = brought.any? { |kind, name| kind && core[name] && core[name] != kind }

  def brings?(feature, names)
    names = names.reject { |name| core.key?(name) }
    return false if names.empty?

    published?(feature) || ((path(feature) || native?(feature)) && asks?("require ARGV.shift; exit(ARGV.any? { |name| Object.const_defined?(name) })", feature, *names))
  end

  def answers = @answers || {}

  def holds?(answers) = answers.all? { |feature, answer| there?(feature) == answer }

  def features(file) = asked(Ruby::Prism.parse_file(file).value, file)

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

  def published?(feature) = @published && (@answers ||= {}).store(feature, there?(feature))

  def there?(feature) = Dir.glob(File.join(@published, "gems", "*", "lib", "#{feature}.rb")).any?

  def core
    @core ||= IO.popen([RbConfig.ruby, "--disable-gems", "-e", "Object.constants.each { |name| puts [name, Object.const_get(name).class.name.downcase].join(' ') }"], &:read).lines.to_h(&:split)
  end

  def asks?(program, *words) = system(RbConfig.ruby, "--disable-gems", "-e", program, *words, out: File::NULL, err: File::NULL)

  def native?(feature)
    PLACES.any? { |place| File.file?(File.join(PREFIX, place, "#{feature.delete_suffix(NATIVE)}#{NATIVE}")) }
  end

  def asked(node, file)
    return [] if node.is_a?(Ruby::Prism::DefNode)

    [*feature_of(node, file), *node.compact_child_nodes.flat_map { |child| asked(child, file) }]
  end

  def feature_of(node, file)
    return unless node.is_a?(Ruby::Prism::CallNode) && node.receiver.nil? && node.arguments&.arguments&.one?

    word = node.arguments.arguments.first
    return unless word.is_a?(Ruby::Prism::StringNode)

    [relative(File.expand_path(word.unescaped, File.dirname(file))), word.unescaped].find { |feature| path(feature) || native?(feature) }
  end

  def relative(path)
    place = PLACES.map { |name| "#{File.join(PREFIX, name)}/" }.find { |name| path.start_with?(name) }
    place ? path.delete_prefix(place) : path
  end
end
