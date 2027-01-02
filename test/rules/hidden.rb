require "prism"
require_relative "case"

module Hidden
  ROOT = File.expand_path("../..", __dir__)

  def self.found(text)
    found = []
    queue = [Prism.parse(text).value]
    while (node = queue.shift)
      queue.concat(node.compact_child_nodes)
      next unless node.is_a?(Prism::StatementsNode)

      found.concat(node.body[...-1].grep(Prism::LocalVariableReadNode).map { |read| [read.name.to_s, read.location.start_line] })
    end
    found
  end
end

Case.plain("a step that a parameter of the same name hides is seen") do |name|
  wanted = [["#{name}_one", 2]]
  Case.expect(wanted, Hidden.found("def #{name}(#{name}_one)\n  #{name}_one\n  #{name}_two\n  #{name}_three\nend\n"))
end

Case.plain("no step of the generator is hidden by a variable of the same name") do |_|
  files = Dir.glob("{lib,bin}/**/*", base: Hidden::ROOT).sort.select { |file| file.end_with?(".rb") || file == "bin/generate" }
  Case.expect({}, files.to_h { |file| [file, Hidden.found(File.read(File.join(Hidden::ROOT, file)))] }.reject { |_, list| list.empty? })
end
