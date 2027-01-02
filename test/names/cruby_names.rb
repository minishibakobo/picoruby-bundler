require "open3"
require "prism"
require "rbconfig"
require "set"
require "tempfile"

class CRubyNames
  WORD = /\A[[:alpha:]_][[:alnum:]_]*[?!=]?\z/
  QUALIFIED = /\A((?:::)?[A-Z]\w*(?:::[A-Z]\w*)*)(?:#|\.|::)([^\s:#.]+)\z/

  attr_reader :mutators, :comparers, :substituters, :leading, :rising, :finders, :equalities, :functions, :effects, :variables, :unloaded

  def initialize(rubygems: [])
    @rubygems = rubygems.to_set
    @unloaded, core, modules, constants, @instance, @singleton, @ancestors, mutators, comparers, substituters, leading, rising, finders, equalities = reflected
    @mutators, @comparers, @substituters, @leading, @rising, @finders, @equalities, @modules, @constants = [mutators, comparers, substituters, leading, rising, finders, equalities, modules, constants].map(&:to_set)
    @ordinary = Set.new
    @core = core.to_set(&:to_s)
    read_library
    @methods = [@instance, @singleton].flat_map { |table| table.values.flatten }.to_set(&:to_s)
    @constants.merge(@modules)
    @short = @constants.to_set { |name| name.split("::").last }
    @functions = Set.new
    @effects = Set.new
    @variables = Set.new
    read_headers
    read_symbols
    @functions.select! { |name| name.match?(/[[:alpha:]]/) }
  end

  def to_s = "#{@modules.size} classes and modules, #{@methods.size} methods, #{@constants.size} constants, #{@functions.size} functions of the C API"

  def constant?(path) = @constants.include?(path)

  def module?(path) = @modules.include?(path)

  def named_after_rubygem?(text)
    @folded ||= @rubygems.to_set { |name| fold(name) }
    !constant?(text) && !@ordinary.include?(text) && @folded.include?(fold(text))
  end

  def fold(text) = text.downcase.delete("-_")

  def rubygem?(text) = @rubygems.include?(text) && !@ordinary.include?(text)

  def function?(text) = @functions.include?(text)

  def table?(names, all = nil)
    strong = names.count { |name| strong?(name) }
    strong > 1 || (strong == 1 && names.size > 1 && names.size == all)
  end

  def name?(text) = constant_name?(text) || function?(text) || qualified?(text) || method_name?(text)

  def strong?(text)
    return true if function?(text) || qualified?(text) || (constant_name?(text) && text.match?(/[[:lower:]]/))
    return true if method_name?(text) && text.match?(/[?!=]\z/)

    (constant_name?(text) || @core.include?(text) || text.include?("_")) && name?(text) && !@ordinary.include?(text)
  end

  def qualified?(text)
    owner, method = text.match(QUALIFIED)&.captures
    !!owner && constant?(owner.delete_prefix("::")) && @methods.include?(method)
  end

  def everywhere?(method) = inherited("Object").include?(method.to_s)

  def overrides?(superclass, method) = !everywhere?(method) && inherited(superclass).include?(method.to_s)

  def on_class?(path, method) = (@singleton[path].to_a + @instance[path].to_a).include?(method)

  private

  def constant_name?(text) = (@short.include?(text) && word?(text)) || @constants.include?(text.delete_prefix("::"))

  def method_name?(text) = @methods.include?(text) && word?(text)

  def word?(text) = text.size > 1 && text.match?(WORD)

  def inherited(path)
    @inherited ||= {}
    @inherited[path] ||= @ancestors.fetch(path, [path]).flat_map { |ancestor| @instance[ancestor].to_a }.to_set(&:to_s)
  end

  def reflected
    Tempfile.create("names") do |file|
      system(RbConfig.ruby, "--disable-gems", File.join(__dir__, "reflect.rb"), file.path, exception: true)
      Marshal.load(File.binread(file.path))
    end
  end

  def read_library
    library = RbConfig::CONFIG.fetch("rubylibdir")
    Dir.glob("**/*.rb", base: library).sort.each do |file|
      tree = Prism.parse_file(File.join(library, file)).value
      collect(tree, [])
      notice(tree, nil)
    end
  end

  def notice(node, parent)
    case node
    when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::InstanceVariableWriteNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode
      @ordinary << node.name.to_s.delete_prefix("@")
    when Prism::StringNode, Prism::SymbolNode
      word = node.unescaped.scrub
      @ordinary << word if !passed?(parent) || word.match?(/\A[A-Z_\d]+\z/)
    end
    node.compact_child_nodes.each { |child| notice(child, node) }
  end

  def passed?(parent)
    case parent
    when Prism::CallNode, Prism::ArgumentsNode, Prism::BlockArgumentNode, Prism::AliasMethodNode, Prism::UndefNode then true
    else false
    end
  end

  def collect(node, nesting)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      path = [*nesting, node.constant_path.slice.delete_prefix("::")]
      path.size.times { |depth| @constants << path.take(depth + 1).join("::") }
      @modules << path.join("::")
      return node.compact_child_nodes.each { |child| collect(child, path) }
    when Prism::DefNode
      (node.receiver ? @singleton : @instance).then { |table| (table[owner(nesting)] ||= []) << node.name }
    when Prism::AliasMethodNode
      (@instance[owner(nesting)] ||= []) << node.new_name.unescaped.to_sym if node.new_name.is_a?(Prism::SymbolNode)
    when Prism::ConstantWriteNode
      @constants << [*nesting, node.name].join("::")
    when Prism::CallNode
      if node.receiver.nil? && @mutators.include?(node.name)
        node.arguments&.arguments.to_a.grep(Prism::SymbolNode).each { |symbol| (@instance[owner(nesting)] ||= []) << symbol.unescaped.to_sym }
      end
    end
    node.compact_child_nodes.each { |child| collect(child, nesting) }
  end

  def owner(nesting) = nesting.empty? ? "Object" : nesting.join("::")

  def read_headers
    config = RbConfig::CONFIG
    root = config.fetch("rubyhdrdir")
    directories = [root, config.fetch("rubyarchhdrdir")]
    ["ruby.h", *Dir.glob("ruby/*.h", base: root).sort].each do |header|
      text, = Open3.capture3(config.fetch("CC"), *directories.map { |directory| "-I#{directory}" }, "-E", "-dD", "-x", "c", "-", stdin_data: "#include <ruby.h>\n#include <#{header}>\n")
      read_declarations(text.scrub, directories)
    end
  end

  def read_declarations(text, directories)
    own = false
    body = +""
    text.each_line do |line|
      if (file = line[/\A# \d+ "([^"]*)"/, 1])
        own = directories.any? { |directory| file.start_with?(directory) }
      elsif own && (macro = line[/\A#define (\w+)\(/, 1])
        @functions << macro
      elsif own && !line.start_with?("#")
        body << line
      end
    end
    body.gsub!(/\b__\w+(?:\s*(\((?:[^()]|\g<1>)*\)))?/, " ")
    nil while body.gsub!(/\{[^{}]*\}/, ";")
    body.split(";").each do |declaration|
      next if declaration.match?(/\A\s*typedef\b/)

      variable = declaration[/\A\s*extern\b[^(]*?\b(\w+)\s*\z/, 1]
      @variables << variable if variable

      name = declaration[/\A[\s\w*]*?\b(\w+)\s*\(/, 1] or next
      @functions << name
      @effects << name if declaration.match?(/\bvoid\s+#{name}\s*\([^.]*\z/)
    end
  end

  def read_symbols
    config = RbConfig::CONFIG
    files = [RbConfig.ruby, File.join(config.fetch("libdir"), config.fetch("LIBRUBY_SO").to_s)].select { |file| File.file?(file) }
    files.each do |file|
      text, = Open3.capture3(config.fetch("NM").then { |tool| tool.empty? ? "nm" : tool }, "-D", "--defined-only", file)
      @functions.merge(text.scan(/ [TW] (\w+)(?:@.*)?$/).flatten.reject { |name| name.start_with?("_") })
    end
  end
end
