require "open3"

class Values
  Use = Data.define(:constant, :method, :word, :first)
  FOUND = "found "
  SAME = "same"

  def self.uses(tree)
    Dir.glob(File.join(tree, "**", "mrblib", "**", "*.rb")).sort.flat_map { |file| read(Ruby::Prism.parse_file(file).value) }.uniq
  end

  def self.read(node)
    found = case node
            when Ruby::Prism::CallNode then use(node.receiver, node.name, node.arguments&.arguments.to_a)
            when Ruby::Prism::CaseNode then node.conditions.flat_map(&:conditions).flat_map { |word| use(word, :===, [node.predicate]) }
            else []
            end
    found + node.compact_child_nodes.flat_map { |child| read(child) }
  end

  def self.use(receiver, method, arguments)
    pair = [receiver, *arguments]
    constant = pair.find { |part| part.is_a?(Ruby::Prism::ConstantReadNode) }
    word = pair.find { |part| part.respond_to?(:unescaped) || part.respond_to?(:value) }
    return [] unless pair.size == 2 && constant && word

    [Use.new(constant.name, method, word.respond_to?(:unescaped) ? word.unescaped : word.value, constant.equal?(receiver))]
  end

  def initialize(program, uses)
    @program = program
    @uses = uses.group_by(&:constant)
  end

  def text
    wanted = given
    lines = wanted.zip(ask(wanted)).filter_map do |(owner, name, value), held|
      "#{owner}::#{name} = #{value}.freeze" if held.empty? || (held != SAME && harmless?(name, held, value))
    end
    "#{lines.join("\n")}\n"
  end

  private

  def harmless?(name, held, value)
    @uses.fetch(name, []).all? { |use| [held, value].map { |text| result(use, eval(text)) }.uniq.size == 1 }
  end

  def result(use, value)
    receiver, argument = use.first ? [value, use.word] : [use.word, value]
    receiver.dup.public_send(use.method, argument)
  rescue StandardError => error
    error.class
  end

  def given
    program = <<~'RUBY'
      same = lambda do |value|
        eval(value.inspect) == value
      rescue StandardError, SyntaxError
        false
      end
      list = ObjectSpace.each_object(Module).select(&:name).sort_by(&:name).flat_map do |mod|
        mod.constants(false).sort.filter_map do |name|
          next if mod.autoload?(name, false)

          value = mod.const_get(name, false)
          [mod.name, name, value.inspect] if value.frozen? && same.(value)
        end
      end
      $stdout.binmode.write(Marshal.dump(list))
    RUBY
    output, status = Open3.capture2(RbConfig.ruby, "--disable-gems", "-W0", "-e", program, binmode: true)
    abort("CRuby does not list its constants") unless status.success?

    Marshal.load(output).reject { |_, _, text| named?(Ruby::Prism.parse(text).value) }
  end

  def named?(node) = node.is_a?(Ruby::Prism::ConstantReadNode) || node.compact_child_nodes.any? { |child| named?(child) }

  def ask(wanted)
    Dir.mktmpdir do |work|
      file = File.join(work, "ask.rb")
      File.write(file, "ask = ->(&read) { begin; read.call; rescue NameError; puts \"#{FOUND}#{SAME}\"; end }\n#{wanted.map { |owner, name, value| question(owner, name, value) }.join}")
      output, = Open3.capture2(@program, file)
      states = output.lines(chomp: true).select { |line| line.start_with?(FOUND) }.map { |line| line.delete_prefix(FOUND) }
      states.size == wanted.size ? states : abort("PicoRuby answers #{states.size} of #{wanted.size} constants")
    end
  end

  def question(owner, name, value)
    "ask.() { puts \"#{FOUND}\#{#{owner}.constants(false).include?(:#{name}) ? (#{owner}::#{name} == #{value} ? \"#{SAME}\" : #{owner}::#{name}.inspect) : \"\"}\" }\n"
  end
end
