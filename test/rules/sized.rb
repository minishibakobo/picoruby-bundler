require_relative "../../lib/generator/core"
require_relative "case"

Case.plain("the size of a content that is closed is known, and the content is not") do |name|
  kind = Core.closed.first
  unit = Unit.new(<<~C)
    struct #{kind} { long #{name}_head; union { int #{name}_more; char *#{name}_place; } as; };
    static int #{name}_size(int count) { return sizeof(struct #{kind}) + __builtin_offsetof(struct #{kind}, as.#{name}_place) + sizeof(struct #{kind} *) * count; }
    static long #{name}_read(struct #{kind} *own) { return own->#{name}_head; }
    int main(void) { return #{name}_size(1); }
  C
  unit.pieces.each do |piece|
    Core.shut(piece, [kind])
    piece.text = Core.sized(piece.text) if piece.kind == :function
  end
  whole = unit.text
  Dir.mktmpdir do |room|
    made = ->(text) { IO.popen(["gcc", "-w", "-x", "c", "-o", "#{room}/made", "-"], "w", err: File::NULL) { |io| io.write(text) } && $?.success? }
    Case.expect([false, true, 32], [made.(whole), made.(whole.sub(/^static long #{name}_read.*$/, "")), (system("#{room}/made"); $?.exitstatus)])
  end
end
