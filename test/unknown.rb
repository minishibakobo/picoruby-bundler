require_relative "names/gate"
require "etc"
require "tmpdir"
require_relative "inputs"
require_relative "invented"
require_relative "marked_picoruby"

class ChangedCRuby
  STARTER = /^\s*[A-Z]+\(\w+\);\n/
  EXISTING = /^RUBY_EXTERN VALUE (rb_c\w+);/
  CONSTANT = /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/

  attr_reader :source, :ruby, :function

  def initialize(work)
    @work = work
    @source = File.join(work, "source")
    @factor = SecureRandom.random_number(1000..9999)
    invented = Invented.new
    @function, @starter, @added, @library, @entry = Array.new(5) { invented.word }
    @holder, @other = Array.new(2) { invented.word.capitalize }
  end

  def prepare
    original = Inputs.cruby_source
    FileUtils.cp_r(original, @source)
    declare(original)
    start(original)
    File.write(File.join(@source, "lib", "#{@library}.rb"), "class #{@other}\n  def #{@entry}(number) = \"\#{number * #{@factor}} from the library\"\nend\n")
    build
    @existing = Inputs.shell(@ruby, "--disable-gems", "-e", "puts ObjectSpace.each_object(Module).select { |mod| mod.singleton_methods(false).include?(:#{@added}) }.map(&:name)").lines(chomp: true).grep(CONSTANT).sample
  end

  def program
    <<~TEXT
      puts #{@holder}.new.#{@entry}(2)
      puts #{@existing}.#{@added}(3)
      require #{@library.dump}
      puts #{@other}.new.#{@entry}(4)
    TEXT
  end

  def to_s = "added #{@holder}##{@entry}, #{@existing}.#{@added}, #{@other}##{@entry} and the C function #{@function}"

  private

  def declare(original)
    header = File.join("include", "ruby", "ruby.h")
    lines = File.readlines(File.join(original, header))
    lines.insert(lines.rindex { |line| line.start_with?("#include") } + 1, "VALUE #{@function}(VALUE) __attribute__((visibility(\"default\")));\n")
    File.write(File.join(@source, header), lines.join)
  end

  def start(original)
    file = Dir.glob("*.c", base: original).max_by { |name| File.binread(File.join(original, name)).scan(STARTER).size }
    lines = File.readlines(File.join(original, file))
    lines.insert(lines.rindex { |line| line.match?(STARTER) } + 1, "    #{@starter}();\n")
    lines.insert(lines.rindex { |line| line.start_with?("#include") } + 1, "void #{@starter}(void);\n")
    File.write(File.join(@source, file), "#{lines.join}\n#{definitions(original)}")
  end

  def definitions(original)
    existing = Dir.glob("ruby/**/*.h", base: File.join(original, "include")).sort.flat_map { |file| File.read(File.join(original, "include", file)).scan(EXISTING).flatten.map { |name| [file, name] } }.uniq(&:last).sample(2)
    <<~TEXT
      #include "ruby/ruby.h"
      #{existing.map { |header, _| "#include \"#{header}\"" }.join("\n")}

      VALUE
      #{@function}(VALUE number)
      {
          return LONG2NUM(NUM2LONG(number) * #{@factor} + 7);
      }

      static VALUE
      #{@entry}(VALUE self, VALUE number)
      {
          return LONG2NUM(NUM2LONG(number) * #{@factor});
      }

      void
      #{@starter}(void)
      {
          rb_define_method(rb_define_class("#{@holder}", rb_cObject), "#{@entry}", #{@entry}, 1);
          #{existing.map { |_, name| "rb_define_singleton_method(#{name}, \"#{@added}\", #{@entry}, 1);" }.join("\n    ")}
      }
    TEXT
  end

  def build
    objects = File.join(@work, "objects")
    prefix = File.join(@work, "cruby")
    FileUtils.mkdir_p([objects, Inputs::CACHE])
    Inputs.shell(File.join(@source, "configure"), "--prefix=#{prefix}", "--disable-install-doc", chdir: objects, log: File.join(Inputs::CACHE, "unknown-configure.log"))
    Inputs.shell("make", "-j#{Etc.nprocessors}", chdir: objects, log: File.join(Inputs::CACHE, "unknown-make.log"))
    Inputs.shell("make", "install", chdir: objects, log: File.join(Inputs::CACHE, "unknown-install.log"))
    @ruby = File.join(prefix, "bin", "ruby")
  end
end

Inputs.judged("check C") do
  Dir.mktmpdir do |work|
    changed = ChangedCRuby.new(work)
    changed.prepare
    invented = Invented.new(function: changed.function)
    rubygem = invented.build(work, ruby: changed.ruby)
    program = changed.program + invented.program
    file = File.join(work, "program.rb")
    File.write(file, program)

    home = File.join(work, "home")
    Inputs.shell(changed.ruby, File.join(File.dirname(changed.ruby), "gem"), "install", "--local", "--install-dir", home, rubygem)
    expected, _, status = Inputs.watched({ "GEM_HOME" => home }, changed.ruby, file)
    raise Inputs::Failure, "CRuby itself does not run what was added\n#{expected}" unless expected.lines.size == 5 && status.success?

    puts changed, "CRuby:", expected
    marked = MarkedPicoRuby.new(work)
    puts marked
    bin = Inputs.generate(rubygem, File.join(work, "output"), ruby: changed.ruby, source: changed.source, picoruby: marked.source)
    environment = { "PATH" => "#{bin}:#{Inputs.without_ruby(ENV.fetch("PATH"))}" }
    ruby = File.join(bin, "ruby")
    puts "an empty program:"
    marked.prove(environment, ruby)
    puts "the program that uses what was added:"
    actual = marked.prove(environment, ruby, program)
    raise Inputs::Failure, "PicoRuby:\n#{actual}" unless actual == expected
  end
end
