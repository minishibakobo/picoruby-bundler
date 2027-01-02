require_relative "case"
require_relative "../../lib/generator/core"

Case.plain("who asks the seam in fixed/ is told from who only repeats what the C API gives") do |name|
  Dir.mktmpdir do |room|
    seam, file = File.join(room, "seam.h"), File.join(room, "one.c")
    File.write(seam, "#define #{name}_word(x) ((x) + 1)\nlong #{name}_door(long);\nvoid #{name}_gate(void (*)(long), long);\n")
    File.write(file, <<~C.gsub("NAME", name))
      #include "seam.h"
      long NAME_api(long);
      static long NAME_step(long one) { return NAME_door(one); }
      static long NAME_more(long one) { return one ? NAME_step(one) : 0; }
      long NAME_near(long one) { return NAME_door(one); }
      long NAME_far(long one) { return NAME_more(one) + 1; }
      long NAME_copy(long one) { return NAME_api(one); }
      long NAME_over(long one) { return NAME_near(one); }
      long NAME_word_only(long one) { return NAME_word(one); }
    C
    Case.expect(%w[far more near step], Core.seated([file], seam, ["-I#{room}"]).map { |one| one.delete_prefix("#{name}_") }.sort)
  end
end

Case.plain("what the source gives whole is found in fixed/, and what rests on something lost is not") do |name|
  unit = Unit.new("typedef unsigned long VALUE; VALUE NAME_lost(VALUE); VALUE (NAME_other)(VALUE one) { return NAME_lost(one); } VALUE NAME_low(VALUE one) { return one + 1; } VALUE NAME_whole(VALUE one) { return NAME_low(one); } VALUE NAME_part(VALUE one) { return NAME_other(one); } ".gsub("NAME", name))
  given = %w[whole part].map { |one| "#{name}_#{one}" }
  Case.expect(["#{name}_whole"], Core.allocate.send(:yielded, [["one.o", unit]], given, ["#{name}_lost"]))
end
