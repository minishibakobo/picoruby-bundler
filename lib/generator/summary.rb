require "open3"
require "tmpdir"

class Summary
  Road = Struct.new(:known, :steps, :told, :ended)
  Call = Struct.new(:id, :name, :list)

  BLOCK = /^;;   basic block (\d+),[^\n]*\n(.*?)^;;    succ:(.*?)(?=^;;   basic block|\z)/m
  MOST = 256

  def self.taken(file, flags)
    Dir.mktmpdir do |place|
      text, status = Open3.capture2e(*flags, "-w", "-O1", "-g0", "-fno-inline", "-fdump-tree-optimized-blocks=#{place}/told", "-c", "-o", "#{place}/made", file)
      abort("#{file} is not summed up\n#{text}") unless status.success?
      File.file?("#{place}/told") ? read(File.read("#{place}/told")) : {}
    end
  end

  def self.read(text)
    text.split(/^;; Function /).drop(1).to_h { |part| [part[/\A[\w.]+/], part] }
  end

  def self.made(name, part)
    head, body = part.match(/^(\S[^\n]*\b#{Regexp.escape(name)} \([^\n]*\))\n\{\n(.*?)^\}/m)&.captures
    Summary.new(name, head, body) if body
  end

  attr_reader :name, :head

  def initialize(name, head, body)
    @name, @head = name, head
    @blocks, @after, @labels = {}, {}, {}
    @locals = body[/\A.*?(?=^;;   basic block)/m].to_s.lines.reject { |line| line.match?(/\bstatic\b/) }.filter_map { |line| line[/\A  \S.*?\b(\w+)(?:\[[^\]]*\])*(?:\)\s*\(.*\))?;\s*\z/, 1] }.to_h { |name| [name, true] }
    body.scan(BLOCK) { |number, text, after| text.scan(/^\s*<?(L\d+|\w+)>?:\s*$/) { |label,| @labels[label] = number.to_i }; @blocks[number.to_i], @after[number.to_i] = lines(text), after.scan(/\d+/).map(&:to_i) }
    list = Summary.split(head[/#{Regexp.escape(name)} \((.*)\)\z/, 1].to_s)
    @places = list.each_with_index.to_h { |item, index| [item[/(\w+)\)? *(?:\(.*\))?\z/, 1], index] }
    @kinds = list.map { |item| item.sub(/\s*\b\w+\z/, "") }
  end

  attr_reader :places, :kinds

  def result = head[/\A(.*?)\s*\b#{Regexp.escape(name)} \(/, 1]

  def self.split(text) = (@split ||= {})[text] ||= parted(text).freeze

  def self.parted(text)
    level, quoted = 0, false
    parts = [+""]
    text.scan(/"(?:\\.|[^"\\])*"|\\?./m) do |mark|
      level += 1 if mark.match?(/\A[(\[{]/)
      level -= 1 if mark.match?(/\A[)\]}]/)
      mark == "," && level.zero? ? parts << +"" : parts.last << mark
    end
    parts.map(&:strip).reject(&:empty?)
  end

  def roads
    @roads ||= begin
      @found, @count, @passed = [], 0, 0
      return @found.tap { @unread = true } if @blocks.empty?

      walk(@blocks.keys.first, nil, {}, @places.to_h { |name, index| [name, [:given, index]] }, [], [], [])
      @found
    end
  end

  def whole? = (roads; @count < MOST && @passed <= MOST * 16 && !@unread)

  private

  def lines(text)
    text.gsub(/\s*\[(?:local count|\d+\.\d+%)[^\]]*\]/, "").gsub(/; \[(?:tail call|must tail call)\]$/, ";").gsub(" ={v} ", " = ").lines.map(&:strip).reject { |line| line.empty? || line.start_with?(";;") || line.end_with?(":") }
  end

  def walk(at, from, held, room, known, steps, seen)
    return if @count >= MOST || (@passed += 1) > MOST * 16
    return if seen.count(at) > 1

    seen += [at]
    held, room, known, steps = held.dup, room.dup, known.dup, steps.dup
    rest = @blocks.fetch(at).dup
    phis = rest.take_while { |line| line.start_with?("#") }
    phis.map { |line| line.match(/\A# (\S+) = PHI <(.*)>\z/) }.compact.map do |found|
      told = Summary.split(found[2]).map { |item| item.match(/\A(.*)\((\d+)\)\z/) }.find { |item| item[2].to_i == from }
      [found[1], told ? read(told[1], held, room) : [:unknown]]
    end.each { |name, told| held[name] = told }
    rest = rest.drop(phis.size)
    until rest.empty?
      line = rest.shift
      case line
      when /\Aif \((.*)\)\z/
        told = compared($1, held, room)
        yes = rest.shift[/<bb (\d+)>/, 1].to_i
        rest.shift
        no = rest.shift[/<bb (\d+)>/, 1].to_i
        walk(yes, at, held, room, known + [[told, true]], steps, seen)
        walk(no, at, held, room, known + [[told, false]], steps, seen)
        return
      when /\Aswitch \((\S+)\) <(.*)>\z/
        told = read($1, held, room)
        Summary.split($2).each do |item|
          mark, to = item.match(/\A(?:case )?([^:]*): <(.*)>\z/)&.captures
          to = to && (to[/\Abb (\d+)\z/, 1]&.to_i || @labels[to])
          next @unread = true unless to

          walk(to, at, held, room, known + [[told, mark]], steps, seen)
        end
        return
      when /\Agoto <bb (\d+)>;/
        return walk($1.to_i, at, held, room, known, steps, seen)
      when /\Areturn(?: (.*))?;\z/
        @count += 1
        @found << Road.new(known, steps, $1 && read($1, held, room), true)
        return
      else
        take(line.delete_suffix(";"), held, room, steps)
      end
    end
    return walk(@after[at].first, at, held, room, known, steps, seen) if @after[at].any?

    @count += 1
    @found << Road.new(known, steps, nil, false)
  end

  def take(line, held, room, steps)
    return if line.match?(/\{CLOBBER|\A__asm__ (?:__volatile__)?\(""/)

    to, from = line.match(/\A(\S+|MEM\s*\[.*?\]\S*|\S.*?) = (.*)\z/m)&.captures
    from ||= line
    told = given(from, held, room, steps)
    return @unread ||= !(told.is_a?(Array) && told[0] == :call) unless to

    if to.match?(/\A\w[\w.]*_\d+(?:\(D\))?\z|\A_\d+\z/) then held[to] = told
    elsif to.match?(/\A[A-Za-z_][\w.]*\z/)
      room[to] = told
      steps << [:put, [@locals[to[/\A\w+/]] ? :local : :name, to], told]
    else
      place = read(to, held, room)
      room[place] = told
      steps << [:put, place, told]
    end
  end

  def given(text, held, room, steps)
    if (found = text.match(/\A((?:[A-Za-z_][\w.]*|\S+)) \((.*)\)(?: \[[^\]]*\])*\z/m)) && !text.start_with?("(")
      list = Summary.split(found[2]).map { |item| read(item, held, room) }
      name = found[1].match?(/\A[A-Za-z_]/) && !found[1].match?(/_\d+(?:\(D\))?\z/) ? found[1] : read(found[1], held, room)
      call = [:call, steps.size, name, *list]
      steps << call
      Summary.split(found[2]).each_with_index { |item, index| room[$1] = [:out, steps.size - 1, index, room[$1]] if item =~ /\A&([A-Za-z_][\w.]*)\z/ && !item.match?(/_\d+\z/) }
      return call
    end
    compared(text, held, room)
  end

  def compared(text, held, room)
    case text
    when /\A\((?:[^()]|\([^()]*\))*\) (\S+)\z/ then read($1, held, room)
    when /\A(\S+) (==|!=|<=|>=|<|>|\+|-|\*|\/|%|&|\||\^|<<|>>) (\S+)\z/ then [:op, $2, read($1, held, room), read($3, held, room)]
    when /\A([~!-])(\w\S*)\z/ then $2.match?(/\A\d/) ? read(text, held, room) : [:op, $1, read($2, held, room)]
    else read(text, held, room)
    end
  end

  def read(text, held, room)
    case text
    when /\A(\w+)_\d+\(D\)\z/ then @places.key?($1) ? [:given, @places[$1]] : [:unknown]
    when /\A-?\d+B?\z/ then text.to_i
    when /\A(?:_\d+|[\w.]+_\d+)\z/ then held.fetch(text) { [:unknown, text] }
    when /\A"/ then [:text, text]
    when /\A&([A-Za-z_][\w.]*)\z/ then [:at, $1, room[$1]]
    when /\A&(\S*(?:->|\.)\S+)\z/ then [:place, read($1, held, {})]
    when /\A[A-Za-z_][\w.]*\z/ then room[text] || [:name, text]
    when /\A\*(\S+)\z/ then inside([:load, read($1, held, room), 0], room)
    when /\AMEM\s*\[\((.*?)\)(\S+)(?: \+ (-?\d+)B)?\](.*)\z/ then inside([:load, read($2, held, room), $3.to_i, *($4.empty? ? [] : [$4])], room)
    when /\A(\(\*\S+?\)|[\w.]*_\d+(?:\(D\))?|\w+)(?:->|\.)(\S+)\z/ then inside([:field, read($1.start_with?("(") ? $1[1..-2] : $1, held, room), $2], room)
    else [:unknown, text]
    end
  end

  def inside(place, room) = room.fetch(place, place)
end

class Summaries
  def initialize(places)
    @places = places
    @made = {}
    @first = {}
    places.each_with_index { |list, place| list.each_key { |name| @first[name] ||= place } }
  end

  def of(place, name)
    place = @first[name] unless place && @places[place].key?(name)
    place && (@made[[place, name]] ||= Summary.made(name, @places[place][name]))
  end

  def names = @first.keys

  def each = @places.each_with_index { |list, place| list.each_key { |name| (found = of(place, name)) && yield(found) } }

  def place(name) = @first[name]
end
