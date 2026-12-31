class Passing
  BITS = /\bstruct\s+\w+\s*\{(?<fields>(?:\s*(?:bool|unsigned int|_Bool)\s+\w+\s*:\s*1\s*;)+)/
  HEAD = /^(?:static\s+)?VALUE\n(?<name>\w+)\([^;{}()]*\)\n\{\n.*?^\}/m
  ENTER = /\b(?<way>rb_define_(?:\w+_)?method)\(\s*(?<home>\w+)\s*,\s*(?<word>"[^"]*")\s*,\s*(?<name>\w+)\s*,\s*(?<count>-?\d+)\s*\)/

  Place = Data.define(:way, :home, :word, :count)

  def self.bit(bodies)
    set = bodies.filter_map { |body| body.delete(" ")[/\)->\w+\.flags\|=([A-Za-z_]\w*);/, 1] }
    asked = bodies.filter_map { |body| body.delete(" ")[/\)->\w+\.flags&([A-Za-z_]\w*)\)\?/, 1] }
    set & asked
  end

  def initialize(root)
    @root = root
  end

  def text
    list = places
    abort("the source of CRuby does not show which method marks a method that gives its keywords on") if list.empty?
    <<~C
      extern unsigned long #{list.map(&:home).uniq.join(", ")};
      extern unsigned long root_pass_each(), root_pass_own();
      #{list.map(&:way).uniq.map { |way| "extern void #{way}(unsigned long, const char *, void *, int);" }.join("\n")}
      void root_passes(void) { #{list.map { |place| "#{place.way}(#{place.home}, #{place.word}, #{place.count.to_i.negative? ? "root_pass_each" : "root_pass_own"}, #{place.count});" }.join(" ")} }
    C
  end

  private

  def places
    texts = Dir.glob(File.join(@root, "*.c")).sort.map { |file| File.binread(file) }
    fields = Dir.glob(File.join(@root, "*.h")).sort.flat_map { |file| File.binread(file).gsub(%r{/\*.*?\*/|//[^\n]*}m, " ").to_enum(:scan, BITS).map { $~[:fields].scan(/(\w+)\s*:/).flatten } }
    marks = texts.flat_map { |text| text.to_enum(:scan, HEAD).filter_map { $~[:name] if marks?($~[0], fields) } }.to_h { |name| [name, true] }
    texts.flat_map { |text| text.to_enum(:scan, ENTER).filter_map { Place.new($~[:way], $~[:home], $~[:word], $~[:count]) if marks[$~[:name]] } }.uniq
  end

  def marks?(body, fields)
    set = body.scan(/\)->(\w+) = true;/).flatten.uniq
    set.any? && fields.any? { |list| (set - list).empty? && list.count { |name| body.match?(/\.#{name}\b/) } > 1 }
  end
end
