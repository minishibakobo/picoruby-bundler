require "open3"
require_relative "public_headers"
require_relative "scan_c"
require_relative "scan_fixed"
require_relative "scan_ruby"
require_relative "scan_text"
require_relative "system_headers"

class Repository
  RUBY = /\.(?:rb|rake|gemspec|ru|gembox)\z|(?:\A|\/)(?:Rakefile|Gemfile)\z/
  FIXED = %r{\Afixed/}
  ADDED = %r{\Amrbgems/[^/]+/}
  GIVEN = ["class or module reopened", "class or module changed", "constant defined", "method defined", "method overridden", "name compared", "name of C function", "name of class and method"].freeze
  BUILDER = "picoruby-bundler"
  C = /\.(?:c|h|cc|cpp|inc|y)\z/

  def initialize(directory, cruby, picoruby, public, system)
    @directory, @cruby, @picoruby, @public, @system = directory, cruby, picoruby, public, system
  end

  def files
    @files ||= begin
      output, status = Open3.capture2("git", "-C", @directory, "ls-files", "-z", "--cached", "--others")
      status.success? ? output.split("\0").uniq.select { |file| File.symlink?(path(file)) || File.exist?(path(file)) }.sort : raise("no repository in #{@directory}")
    end
  end

  def findings
    trees = files.to_h { |file| [file, tree(file)] }
    facts = RubyFacts.new(@cruby)
    trees.each_value { |tree| facts.read(tree) if tree }
    facts.settle
    files.flat_map { |file| scan(file, trees[file], facts) } + names_of_files
  end

  private

  def path(file) = File.join(@directory, file)

  def readable?(file) = File.file?(path(file)) && !File.symlink?(path(file)) && text(file).then { |text| text.valid_encoding? && !text.include?("\0") }

  def text(file) = File.binread(path(file)).force_encoding("UTF-8")

  def tree(file)
    return unless readable?(file) && !file.match?(C)

    tree = RubyScan.tree(text(file))
    tree if tree && (file.match?(RUBY) || text(file).match?(/\A#!.*ruby/) || code?(tree))
  end

  def code?(node)
    case node
    when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::BlockNode, Prism::HashNode, Prism::ArrayNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::LocalVariableWriteNode, Prism::MultiWriteNode then true
    else node.compact_child_nodes.any? { |child| code?(child) }
    end
  end

  def scan(file, tree, facts)
    return look(file, tree, facts) unless file.match?(ADDED) && readable?(file)

    look(file, tree, facts).reject { |one| GIVEN.include?(one.rule) } + strangers(file)
  end

  def strangers(file)
    text(file).each_line.with_index(1).flat_map do |line, number|
      names = line.scan(/[A-Za-z]\w*(?:-\w+)*/).select { |word| @cruby.named_after_rubygem?(word) }
      names.map { |word| Finding.new(file, number, "name of RubyGem", word) } + (line.include?(BUILDER) ? [Finding.new(file, number, "name of the builder", BUILDER)] : [])
    end
  end

  def look(file, tree, facts)
    return [Finding.new(file, 1, "file that the check cannot read", "")] unless readable?(file)

    common = { file: file, cruby: @cruby, picoruby: @picoruby }
    content = text(file)
    return RubyScan.new(tree, line: 1, facts: facts, **common).findings + data_of(content, common) if tree
    return [Finding.new(file, 1, "file that the check cannot read", "not Ruby")] if file.match?(RUBY)
    return FixedScan.new(content, line: 1, public: @public, **common).findings if file.match?(C) && file.match?(FIXED)
    return CScan.new(content, line: 1, system: @system, **common).findings if file.match?(C)

    TextScan.new(content, **common).findings + CScan.new(content, line: 1, **common).findings
  end

  def data_of(content, common)
    data = content[/^__END__\n(.*)\z/m, 1]
    [*data, *content.scan(/^Case\.\w+\("([^"]*)"/).flatten].flat_map { |text| TextScan.new(text, **common).findings }
  end

  def names_of_files
    files.group_by { |file| File.dirname(file) }.flat_map do |directory, list|
      names = list.map { |file| File.basename(file, ".*") }.uniq.select { |name| @cruby.strong?(name) }
      names.size > 1 ? [Finding.new(directory, 1, "table of names", names.join(" "))] : []
    end
  end
end
