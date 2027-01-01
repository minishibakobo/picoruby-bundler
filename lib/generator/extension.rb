require "json"
require "tmpdir"
require_relative "core"

class Extension
  def initialize(words, held)
    @words, @kept, @noted, @place = words, *held.values_at("kept", "noted", "place")
    @at = words.index("-o")
  end

  def run
    source = @words.find { |word| word.end_with?(".c") }
    return exec(*@words) if source.nil? || !@words.include?("-c") || @words.include?("-DRUBY_EXPORT")

    unit = Unit.preprocess(source, plain - ["-c", source] + Core.window(@place))
    types = Types.new([unit])
    return exec(*@words) unless types.records[Core.base]

    turn(unit, types)
    unit.trim([@words.first])
    Dir.mktmpdir do |work|
      file = File.join(work, "unit.c")
      File.binwrite(file, unit.text)
      exit(1) unless system(*(plain - [source]), "-w", "-fno-strict-aliasing", "-ftrivial-auto-var-init=zero", "-o", object(source), file)
    end
  end

  private

  def plain = @plain ||= @at ? @words[0...@at] + @words[(@at + 2)..] : @words

  def object(source) = @at ? @words[@at + 1] : "#{File.basename(source, ".c")}.o"

  def turn(unit, types)
    casts = Casts.new(Casts.tags(types, [Core.base]) - Core.closed, @noted)
    unit.pieces.each do |piece|
      Half.narrow(piece, @kept) if piece.record
      Core.shut(piece, Core.closed)
      next unless piece.kind == :function

      unit.segment(piece)
      unit.rewrite(piece, Pen.new(piece.tree).tap { |pen| casts.rewrite(piece, pen) }) unless Core.window?(piece.origin)
      unit.assemble(piece)
    end
  end
end

Extension.new(ARGV.drop(1), JSON.parse(File.read(ARGV.first))).run if $PROGRAM_NAME == __FILE__
