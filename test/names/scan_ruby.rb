require "prism"
require "set"
require_relative "scan_c"
require_relative "finding"
require_relative "literals"

class RubyFacts
  attr_reader :own, :methods, :passing, :modules

  def initialize(cruby)
    @cruby = cruby
    @own = Set.new
    @methods = {}
    @passing = Set.new
    @modules = {}
    @bodies = []
  end

  def read(node, nesting = [])
    case node
    when Prism::ClassNode, Prism::ModuleNode
      path = [*nesting, node.constant_path.slice.delete_prefix("::")]
      @own << path.join("::") unless @cruby.constant?(path.join("::"))
      return node.compact_child_nodes.each { |child| read(child, path) }
    when Prism::ConstantWriteNode
      [*nesting, node.name].join("::").then { |path| @own << path unless @cruby.constant?(path) }
    when Prism::DefNode
      @methods[node.name] = node
      (@modules[nesting.join("::")] ||= []) << node.name.to_s
      @bodies << node
    end
    node.compact_child_nodes.each { |child| read(child, nesting) }
  end

  def settle
    before = -1
    until before == @passing.size
      before = @passing.size
      @bodies.each { |body| @passing << body.name if passes?(body) }
    end
  end

  private

  def passes?(body)
    names = body.parameters&.compact_child_nodes.to_a.filter_map { |parameter| parameter.name if parameter.respond_to?(:name) }
    names.any? && calls(body.body).any? do |call|
      changed = @cruby.mutators.include?(call.name) ? [call.receiver] : []
      changed += call.arguments&.arguments.to_a if @passing.include?(call.name)
      changed.any? { |node| node.is_a?(Prism::LocalVariableReadNode) && names.include?(node.name) }
    end
  end

  def calls(node)
    return [] unless node

    [*(node if node.is_a?(Prism::CallNode)), *node.compact_child_nodes.flat_map { |child| calls(child) }]
  end
end

class RubyScan
  Scope = Data.define(:nesting, :path, :kind, :superclass)
  HIDDEN = "Zqx0"
  IMPLICIT = :Zqx1

  def self.tree(text)
    result = Prism.parse(text)
    result.value if result.success?
  end

  def initialize(tree, file:, line:, cruby:, picoruby:, facts:)
    @tree, @file, @line, @cruby, @picoruby, @facts = tree, file, line - 1, cruby, picoruby, facts
    @findings = []
    @held = Set.new
    @gathered = {}
    @literals = Literals.new(tree)
  end

  def findings
    hold(@tree, [])
    visit(@tree, Scope.new([], "Object", :top, nil))
    report_gathered
    @findings.uniq
  end

  private

  def add(node, rule, detail) = @findings << Finding.new(@file, node.location.start_line + @line, rule, detail.to_s.gsub(/\s+/, " ")[0, 160])

  def visit(node, scope)
    case node
    when Prism::ClassNode, Prism::ModuleNode then return enter(node, scope)
    when Prism::SingletonClassNode then return enter_singleton(node, scope)
    when Prism::DefNode then define(node, scope)
    when Prism::AliasMethodNode then named(node, node.new_name, scope)
    when Prism::UndefNode then node.names.each { |name| named(node, name, scope) }
    when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode then constant(node, node.name, scope)
    when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then constant_path(node, node.target, scope)
    when Prism::ConstantPathTargetNode then constant_path(node, node, scope)
    when Prism::ArrayNode, Prism::HashNode then collection(node, scope) and return
    when Prism::CaseNode, Prism::CaseMatchNode then branches(node)
    when Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode then alternation(node)
    when Prism::StringNode, Prism::SymbolNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::XStringNode, Prism::InterpolatedXStringNode then text(node, scope)
    when Prism::CallNode then call(node, scope) and return
    when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode then gather(node, [:index, node.receiver&.slice], node.arguments&.arguments.to_a.first(1))
    end
    node.compact_child_nodes.each { |child| visit(child, scope) }
  end

  def enter(node, scope)
    path = resolve(node.constant_path.slice, scope.nesting, defining: true)
    known = @cruby.constant?(path)
    add(node, "class or module reopened", path) if known
    superclass = node.superclass if node.is_a?(Prism::ClassNode)
    parent = superclass && constant_of(superclass, scope.nesting)
    inner = Scope.new([*scope.nesting, node.constant_path.slice.delete_prefix("::")], path, known ? :cruby : :own, parent)
    visit(superclass, scope) if superclass
    visit(node.body, inner) if node.body
  end

  def enter_singleton(node, scope)
    path = constant_of(node.expression, scope.nesting)
    add(node, "class or module reopened", path) if path
    kind = path ? :cruby : :singleton
    kind = scope.kind if node.expression.is_a?(Prism::SelfNode) && scope.kind == :cruby
    visit(node.body, scope.with(kind: kind, superclass: nil)) if node.body
  end

  def define(node, scope)
    if node.receiver && !node.receiver.is_a?(Prism::SelfNode)
      path = constant_of(node.receiver, scope.nesting)
      add(node, "method defined", "#{path}.#{node.name}") if path
    else
      owned(node, node.name, scope)
    end
  end

  def named(node, name, scope)
    value = @literals.value(name)
    owned(node, value, scope) unless value == Literals::UNKNOWN
  end

  def owned(node, name, scope)
    case scope.kind
    when :cruby then add(node, "method defined", "#{scope.path}##{name}")
    when :top then add(node, "method defined", "Object##{name}") if @cruby.everywhere?(name)
    when :own then add(node, "method overridden", "#{scope.superclass}##{name}") if scope.superclass && @cruby.overrides?(scope.superclass, name)
    end
  end

  def constant(node, name, scope)
    path = [*scope.nesting, name].join("::")
    add(node, "constant defined", path) if @cruby.constant?(path) || scope.kind == :cruby
  end

  def constant_path(node, target, scope)
    parent = target.parent
    path = parent ? constant_of(parent, scope.nesting) : target.name.to_s
    add(node, "constant defined", target.slice) if path && (parent || @cruby.constant?(path))
  end

  def resolve(text, nesting, defining: false)
    return text.delete_prefix("::") if text.start_with?("::")

    candidates = nesting.size.downto(0).map { |depth| [*nesting.take(depth), text].join("::") }
    return candidates.first if defining && !text.include?("::")

    candidates.find { |path| @facts.own.include?(path) || @cruby.constant?(path) } || text
  end

  def constant_of(node, nesting)
    case node
    when Prism::ConstantReadNode, Prism::ConstantPathNode
      return node.slice if node.is_a?(Prism::ConstantReadNode) && @held.include?(node.name)

      path = resolve(node.slice, nesting)
      path if @cruby.module?(path) && !@facts.own.include?(path)
    when Prism::ParenthesesNode, Prism::StatementsNode
      constant_of(node.compact_child_nodes.last, nesting)
    when Prism::SelfNode, nil
      nil
    when Prism::CallNode
      leads = @cruby.leading.include?(node.name) && node.arguments.nil?
      return node.slice if node.receiver && literal_object?(node.receiver) && @cruby.rising.include?(node.name)

      return node.slice if node.receiver && constant_of(node.receiver, nesting) && node.arguments&.arguments.to_a.any? { |argument| held?(argument) }

      found = node.arguments&.arguments.to_a.map { |argument| @literals.value(argument) }.find { |value| value != Literals::UNKNOWN && value.respond_to?(:to_sym) && @cruby.constant?(value.to_s) }
      return found.to_s if found && node.receiver && constant_of(node.receiver, nesting)

      constant_of(node.receiver, nesting) if leads
    else
      node.slice if held?(node)
    end
  end

  def held?(node)
    return @held.include?(IMPLICIT) if node.is_a?(Prism::ItLocalVariableReadNode)

    node.respond_to?(:name) && !node.is_a?(Prism::DefNode) && !node.is_a?(Prism::CallNode) && @held.include?(node.name)
  end

  def literal_object?(node)
    case node
    when Prism::StringNode, Prism::ArrayNode, Prism::HashNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RangeNode, Prism::RegularExpressionNode then true
    when Prism::CallNode then node.arguments.nil? && @cruby.leading.include?(node.name) && !!node.receiver && literal_object?(node.receiver)
    else false
    end
  end

  def hold(node, nesting)
    nesting = [*nesting, node.constant_path.slice.delete_prefix("::")] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
    if node.respond_to?(:value) && node.respond_to?(:name) && !node.is_a?(Prism::ConstantPathWriteNode)
      @held << node.name if constant_of(node.value, nesting)
    end
    if node.is_a?(Prism::MultiWriteNode) && node.value.is_a?(Prism::ArrayNode)
      node.lefts.zip(node.value.elements).each { |left, value| @held << left.name if left.respond_to?(:name) && value && constant_of(value, nesting) }
    end
    if node.is_a?(Prism::CallNode) && node.receiver && node.block.is_a?(Prism::BlockNode) && mentions?(node.receiver, nesting)
      parameters(node.block).each { |name| @held << name }
    end
    node.compact_child_nodes.each { |child| hold(child, nesting) }
  end

  def parameters(block)
    return [IMPLICIT] if block.parameters.is_a?(Prism::ItParametersNode)
    return [:_1] if block.parameters.is_a?(Prism::NumberedParametersNode)
    return [] unless block.parameters.is_a?(Prism::BlockParametersNode)

    block.parameters.parameters&.compact_child_nodes.to_a.filter_map { |parameter| parameter.name if parameter.respond_to?(:name) }
  end

  def mentions?(node, nesting)
    case node
    when Prism::ArrayNode, Prism::HashNode, Prism::AssocNode, Prism::KeywordHashNode then node.compact_child_nodes.any? { |child| constant_of(child, nesting) || named_module?(child) || mentions?(child, nesting) }
    when Prism::CallNode then !!node.receiver && mentions?(node.receiver, nesting)
    else false
    end
  end

  def named_module?(node)
    value = @literals.value(node)
    (value.is_a?(String) || value.is_a?(Symbol)) && @cruby.module?(value.to_s)
  end

  def call(node, scope)
    arguments = node.arguments&.arguments.to_a
    values = arguments.map { |argument| @literals.value(argument) }
    changed = [node.name, *values].find { |value| value.is_a?(Symbol) && @cruby.mutators.include?(value) }
    change(node, changed, arguments, values, scope) if changed
    if @facts.passing.include?(node.name) && (path = arguments.filter_map { |argument| constant_of(argument, scope.nesting) }.first)
      add(node, "class or module changed", "#{node.name} #{path}")
    end
    compared(node, arguments, scope)
    replaced(node, arguments, values)
    dispatched(node, arguments)
    folded(node)
    subclassed(node, arguments, scope)
  end

  def subclassed(node, arguments, scope)
    parent = arguments.filter_map { |argument| constant_of(argument, scope.nesting) }.first
    return if parent.nil? || !node.block.is_a?(Prism::BlockNode)

    node.compact_child_nodes.each { |child| visit(child, child.equal?(node.block) ? scope.with(kind: :own, superclass: parent) : scope) }
    true
  end

  def change(node, changed, arguments, values, scope)
    receiver = constant_of(node.receiver, scope.nesting)
    modules = arguments.map { |argument| constant_of(argument, scope.nesting) }.compact
    names = values.select { |value| value != changed && (value.is_a?(Symbol) || value.is_a?(String)) }.map(&:to_s)
    if receiver
      add(node, "class or module changed", "#{receiver}.#{changed} #{names.join(" ")}")
    elsif node.block && modules.any?
      add(node, "class or module changed", "#{changed} #{modules.first}")
    elsif node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      names.each { |name| owned(node, name, scope) } unless scope.kind == :own && scope.superclass.nil?
      included(arguments, scope).each { |name| owned(node, name, scope) } if scope.kind == :top
    else
      (names + included(arguments, scope)).select { |name| @cruby.name?(name) }.then { |found| add(node, "method defined", "#{changed} #{found.join(" ")}") if found.any? }
    end
  end

  def included(arguments, scope) = arguments.grep(Prism::ConstantReadNode).flat_map { |argument| @facts.modules[resolve(argument.slice, scope.nesting)].to_a }

  def compared(node, arguments, scope)
    return unless @cruby.comparers.include?(node.name) && node.receiver

    pair = [node.receiver, *arguments]
    literals = pair.select { |part| @literals.known?(part) && !part.is_a?(Prism::ArrayNode) }
    return if literals.size == pair.size

    if @cruby.equalities.include?(node.name)
      pair.filter_map { |part| part.slice if (part.is_a?(Prism::ConstantReadNode) || part.is_a?(Prism::ConstantPathNode)) && @cruby.module?(resolve(part.slice, scope.nesting)) && !@facts.own.include?(resolve(part.slice, scope.nesting)) }.each { |name| add(node, "name compared", name) }
    end

    words(literals).select { |word| @cruby.strong?(word) }.each { |word| add(node, "name compared", word) }
    words(literals).select { |word| @cruby.rubygem?(word) }.each { |word| add(node, "name of RubyGem", word) }
    gather(node, [:compare, (pair - literals).map(&:slice)], literals)
  end

  def replaced(node, arguments, values)
    lines = locates?(node) ? values.grep(String).select { |value| @picoruby.part?(value) } : []
    patterns = arguments.grep(Prism::RegularExpressionNode).map(&:unescaped).select { |pattern| @cruby.substituters.include?(node.name) && @picoruby.matched?(pattern) }
    (lines + patterns).each { |text| add(node, "line of PicoRuby named", text) }
  end

  def locates?(node) = [@cruby.substituters, @cruby.comparers, @cruby.finders].any? { |names| names.include?(node.name) }

  def rewritten(node)
    list = calls(node)
    changing = list.select { |item| changing?(item) }
    return if changing.empty?

    changed = changing.map(&:receiver).grep(Prism::LocalVariableReadNode).map(&:name)
    changed += assignments(node).select { |item| calls(item).any? { |call| changing?(call) } }.map(&:name)
    files = list.select { |item| item.receiver.is_a?(Prism::ConstantReadNode) && item.arguments }.group_by { |item| [item.receiver.slice, item.arguments.arguments.first.slice] }
    files.each_value do |items|
      readers, writers = items.partition { |item| item.arguments.arguments.one? }
      next if readers.empty?

      writers.select { |item| item.arguments.arguments.drop(1).any? { |argument| carries?(argument, changed) } }.each { |item| add(item, "line of a file replaced", item.slice) }
    end
  end

  def changing?(item)
    pattern = item.arguments&.arguments.to_a.first
    @cruby.substituters.include?(item.name) && !!pattern && (@literals.known?(pattern) || pattern.is_a?(Prism::RegularExpressionNode))
  end

  def carries?(node, changed)
    (node.is_a?(Prism::LocalVariableReadNode) && changed.include?(node.name)) || (node.is_a?(Prism::CallNode) && changing?(node)) || node.compact_child_nodes.any? { |child| carries?(child, changed) }
  end

  def assignments(node) = [*(node if node.is_a?(Prism::LocalVariableWriteNode)), *node.compact_child_nodes.flat_map { |child| assignments(child) }]

  def calls(node) = [*(node if node.is_a?(Prism::CallNode)), *node.compact_child_nodes.reject { |child| child.is_a?(Prism::DefNode) }.flat_map { |child| calls(child) }]

  def dispatched(node, arguments)
    gather(node, [:index, node.receiver&.slice], arguments.first(1)) if @cruby.substituters.include?(node.name) && node.name.to_s.start_with?("[")
    definition = @facts.methods[node.name] or return
    return if node.receiver.is_a?(Prism::ConstantReadNode) && resolve(node.receiver.slice, []).then { |path| @cruby.constant?(path) }

    declared = definition.parameters&.keywords.to_a.map(&:name)
    arguments.each_with_index do |argument, index|
      if argument.is_a?(Prism::KeywordHashNode)
        keys = argument.elements.grep(Prism::AssocNode).map(&:key).reject { |key| key.is_a?(Prism::SymbolNode) && declared.include?(key.unescaped.to_sym) }
        gather(node, [:keywords, node.name], keys)
      else
        gather(node, [:argument, node.name, definition.parameters&.rest ? :rest : index], [argument])
      end
    end
  end

  def folded(node)
    value = @literals.value(node)
    case value
    when Literals::UNKNOWN then nil
    when Array then tabular(node, value.flatten.map(&:to_s))
    else single(node, value.to_s)
    end
  end

  def words(nodes) = nodes.map { |node| @literals.value(node) }.flatten.select { |value| value != Literals::UNKNOWN && (value.is_a?(Symbol) || value.is_a?(String)) }.map(&:to_s)

  def gather(node, key, literals)
    entry = @gathered[key] ||= { node: node, words: [], least: key.include?(:rest) ? 2 : 3, labels: key.include?(:keywords) }
    found = words(literals)
    entry[:words].concat(found)
  end

  def report_gathered
    @gathered.each_value do |entry|
      names = entry[:words].uniq.select { |word| @cruby.name?(word) }
      strong = names.count { |name| @cruby.strong?(name) }
      add(entry[:node], "table of names", names.join(" ")) if strong > 1 || (strong == 1 && !entry[:labels] && names.size >= entry[:least] && names.size == entry[:words].uniq.size)
    end
    prefixes(@tree)
  end

  def prefixes(node)
    if (node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)) && node.parts.first.is_a?(Prism::StringNode)
      prefix = node.parts.first.unescaped
      names = @facts.methods.keys.map(&:to_s).select { |name| prefix.end_with?("_") && name.start_with?(prefix) && @cruby.name?(name.delete_prefix(prefix)) }
      add(node, "table of names", names.join(" ")) if names.any?
    end
    rewritten(node) if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ProgramNode)
    node.compact_child_nodes.each { |child| prefixes(child) }
  end

  def collection(node, scope)
    found = [*lists(node, scope)].any? { |names, labels| tabular(node, names, labels: labels) }
    keys = node.is_a?(Prism::HashNode) ? words(node.elements.grep(Prism::AssocNode).map(&:key)) : []
    keys.select { |key| @picoruby.line?(key) }.each { |line| add(node, "line of PicoRuby named", line) }
    items = node.is_a?(Prism::ArrayNode) ? words(node.elements) : keys
    items.select { |key| @cruby.rubygem?(key) }.each { |key| add(node, "name of RubyGem", key) }
    node.compact_child_nodes.each { |child| visit(child, scope) } unless found
    true
  end

  def lists(node, scope)
    return [[node.elements.flat_map { |part| entries(part, scope) }, false]] unless node.is_a?(Prism::HashNode)

    pairs = node.elements.grep(Prism::AssocNode)
    labels = pairs.all? { |pair| pair.operator_loc.nil? }
    [[pairs.flat_map { |pair| entries(pair.key, scope) }, labels], [pairs.flat_map { |pair| entries(pair.value, scope) }, false]]
  end

  def entries(node, scope)
    case node
    when Prism::ArrayNode, Prism::HashNode then node.elements.flat_map { |part| entries(part, scope) }
    when Prism::AssocNode then entries(node.key, scope) + entries(node.value, scope)
    when Prism::ConstantPathNode then [constant_of(node, scope.nesting)].compact
    else
      path = constant_of(node, scope.nesting) if node.is_a?(Prism::ConstantReadNode)
      return [path] if path

      @literals.value(node).then { |value| value == Literals::UNKNOWN || value.is_a?(Integer) ? [] : [value].flatten.map(&:to_s) }
    end
  end

  def tabular(node, texts, labels: false)
    names = texts.uniq.select { |text| @cruby.name?(text) }
    found = @cruby.table?(names, labels ? nil : texts.uniq.size)
    add(node, "table of names", names.join(" ")) if found
    found
  end

  def branches(node)
    literals = node.conditions.flat_map { |condition| condition.is_a?(Prism::WhenNode) ? condition.conditions : pattern_literals(condition.pattern) }
    found = words(literals)
    found.select { |word| @cruby.rubygem?(word) }.each { |word| add(node, "name of RubyGem", word) }
    tabular(node, found) || found.select { |word| @cruby.strong?(word) }.each { |word| add(node, "name compared", word) }
  end

  def pattern_literals(node)
    @literals.known?(node) ? [node] : node.compact_child_nodes.flat_map { |child| pattern_literals(child) }
  end

  def alternation(node)
    source = node.is_a?(Prism::RegularExpressionNode) ? node.unescaped.scrub : node.parts.map { |part| part.is_a?(Prism::StringNode) ? part.unescaped.scrub : HIDDEN }.join
    choices = source.gsub(/\\[AzZbBG]|\(\?[^:)]*:|[()^$]/, "").split("|").map { |choice| choice.gsub(/\\(\W)/, "\\1") }
    choices.select { |choice| @cruby.rubygem?(choice) }.each { |choice| add(node, "name of RubyGem", choice) }
    names = choices.uniq.select { |choice| @cruby.name?(choice) }
    add(node, "table of names", names.join(" ")) if @cruby.table?(names, choices.uniq.size) && names.size * 2 > choices.size
    source.scan(/\w+/).select { |word| @cruby.function?(word) && word.include?("_") }.each { |word| add(node, "name compared", word) }
  end

  def text(node, scope)
    value = node.respond_to?(:parts) ? node.parts.map { |part| part.is_a?(Prism::StringNode) ? part.unescaped.scrub : HIDDEN }.join : node.unescaped.scrub
    single(node, value)
    listed(node, value)
    code(node, value, scope) if value.match?(/\s/)
  end

  def single(node, value)
    add(node, "name of C function", value) if @cruby.function?(value) || @picoruby.functions.include?(value)
    add(node, "name of class and method", value) if @cruby.qualified?(value)
  end

  def listed(node, value)
    words = value.strip.split(/[\s,|;:]+/).uniq
    names = words.select { |word| @cruby.name?(word) }
    least = value.strip.match?(/[\n,|;]/) ? 2 : 3
    add(node, "table of names", names.join(" ")) if names.size == words.size && names.count { |name| @cruby.strong?(name) } >= least
  end

  def code(node, value, _scope)
    line = node.location.start_line + @line
    if (tree = RubyScan.tree(value)) && !tree.statements.body.empty?
      facts = RubyFacts.new(@cruby).tap { |list| list.read(tree) }
      @findings.concat(RubyScan.new(tree, file: @file, line: line, cruby: @cruby, picoruby: @picoruby, facts: facts).findings) if value.match?(/[^\w\s,.]/)
    end
    @findings.concat(CScan.new(value, file: @file, line: line, cruby: @cruby, picoruby: @picoruby).findings) if value.match?(/[({]/)
  end
end
