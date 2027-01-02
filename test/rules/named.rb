require_relative "case"
require_relative "../../lib/generator/unit"

Case.plain("a function has the name that C gives it, whatever is put around it") do |name|
  forms = {
    "long #{name}(int one) { return one; }" => true,
    "long (#{name})(int one, ...) { return one; }" => true,
    "static long (*#{name}(int one))(int, long (*)()) { return 0; }" => true,
    "long *#{name}(long (*one)(int)) { return 0; }" => true,
    "long (#{name}b)(int one);\nlong #{name}(void) { return 0; }" => true
  }
  Case.expect(forms.transform_values { name }, forms.to_h { |text, _| [text, Unit.new(text).functions.last&.name] })
end
