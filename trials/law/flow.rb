# flow.rb : a small reader of LLVM IR. Nothing of CRuby is named here.
module Flow
  Step = Struct.new(:out, :op, :callee, :args, :text, :block)
  Fn = Struct.new(:name, :file, :internal, :ret, :params, :steps, :inline)
  def self.split(text)
    level = 0; part = +""; list = []
    text.each_char { |c| level += 1 if "([{<".include?(c); level -= 1 if ")]}>".include?(c); if c == "," && level.zero? then list << part.strip; part = +"" else part << c end }
    list << part.strip unless part.strip.empty?; list
  end
  def self.round(text, at)
    level = 0; i = at
    loop { c = text[i] or return; level += 1 if c == "("; level -= 1 if c == ")"; return text[at + 1...i] if level.zero?; i += 1 }
  end
  def self.word(arg) = arg[/(%[\w.]+|@[\w.$]+|@"[^"]+")\s*\z/, 1] || arg[/(?:\s|\A)(-?\d+|null|true|false|undef|poison)\z/, 1] || arg[/@([\w.$]+)/, 0] || arg
  def self.read(path)
    fns = []; fn = nil; block = nil
    File.foreach(path, chomp: true) do |line|
      if line.start_with?("define ")
        name = line[/@([\w.$]+)\(/, 1] or next; at = line.index("@#{name}(") + name.size + 1
        params = split(round(line, at)).map { |p| p == "..." ? "..." : word(p) }
        fn = Fn.new(name, File.basename(path, ".ll"), line.match?(/\b(?:internal|available_externally)\b/), line[/(\S+) @/, 1], params, [], line.include?("linkonce"))
        block = "entry"
      elsif line == "}" then fns << fn if fn; fn = nil
      elsif fn && (b = line[/\A([\w.]+):/, 1]) then block = b
      elsif fn && line.start_with?("  ")
        out = line[/\A\s+(%[\w.]+) = /, 1]; body = line.strip.sub(/\A%[\w.]+ = /, ""); body = body.sub(/\A(?:tail |musttail |notail )/, "")
        op = body[/\A\w+/]
        if op == "call" && (m = body.match(/(@[\w.$]+|%[\w.]+)\(/)) && !body.include?(" asm ")
          args = split(round(body, m.end(0) - 1) || "").map { |a| word(a) }
          next if m[1].start_with?("@llvm.lifetime", "@llvm.assume", "@llvm.dbg")
          fn.steps << Step.new(out, "call", m[1].delete_prefix("@"), args, body, block)
        else
          fn.steps << Step.new(out, op, nil, body.sub(/, !.*\z/, "").gsub(/%(?:struct|union)\.[\w.]+/, "").scan(/%[\w.]+|@[\w.$]+|(?<=[ ,\[])-?\d+(?=[,\s\]]|\z)|\bnull\b|\btrue\b|\bfalse\b/), body, block)
        end
      end
    end
    fns
  end
  def self.all(place) = Dir["#{place}/ir/*.ll"].sort.flat_map { |f| read(f) }
end
