require "json"
require "tmpdir"
require_relative "core"

class Extension
  def initialize(words, kept)
    @words, @kept = words, kept
    @place = words.index("-o")
  end

  def run
    source = @words.find { |word| word.end_with?(".c") }
    return exec(*@words) if source.nil? || !@words.include?("-c") || @words.include?("-DRUBY_EXPORT")

    unit = Unit.preprocess(source, plain - ["-c", source] + ["-I#{Core::FIXED}", "-include", Core::PRELUDE])
    turn(unit)
    unit.trim([@words.first])
    Dir.mktmpdir do |work|
      file = File.join(work, "unit.c")
      File.binwrite(file, unit.text)
      exit(1) unless system(*(plain - [source]), "-w", "-fno-strict-aliasing", "-ftrivial-auto-var-init=zero", "-o", object(source), file)
    end
  end

  private

  def plain = @plain ||= @place ? @words[0...@place] + @words[(@place + 2)..] : @words

  def object(source) = @place ? @words[@place + 1] : "#{File.basename(source, ".c")}.o"

  def turn(unit)
    casts = Casts.new(Casts.tags([unit], Core.base) - Core.closed)
    unit.pieces.each do |piece|
      Half.narrow(piece, @kept) if piece.kind == :tag
      Core.shut(piece, Core.closed)
      next unless piece.kind == :function

      unit.segment(piece)
      Core.open(piece, casts) unless piece.origin == Core::PRELUDE
      unit.assemble(piece)
    end
  end
end

Extension.new(ARGV.drop(1), JSON.parse(File.read(ARGV.first))).run if $PROGRAM_NAME == __FILE__
