require "securerandom"
require_relative "inputs"

class Invented
  attr_reader :rubygem, :function

  def initialize(function: nil)
    @rubygem, @entry, @call = Array.new(3) { word }
    @holder = word.capitalize
    @function = function
  end

  def word = "q#{SecureRandom.alphanumeric(12, chars: [*"a".."z"])}"

  def build(directory, ruby: RbConfig.ruby)
    root = File.join(directory, @rubygem)
    files.each do |file, text|
      path = File.join(root, file)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
    end
    FileUtils.mkdir_p(File.join(directory, "files"))
    Inputs.shell(ruby, File.join(File.dirname(ruby), "gem"), "build", "#{@rubygem}.gemspec", "--output", "#{directory}/files/#{@rubygem}.gem", chdir: root)
    "#{directory}/files/#{@rubygem}.gem"
  end

  def program = "require #{@rubygem.dump}\nputs #{@holder}.#{@entry}(20)\nputs #{@holder}.#{@call}(21)\n"

  private

  def files
    {
      "#{@rubygem}.gemspec" => <<~TEXT,
        Gem::Specification.new do |spec|
          spec.name = #{@rubygem.dump}
          spec.version = "1.0.0"
          spec.summary = "made up by a test"
          spec.authors = ["test"]
          spec.files = Dir["{lib,ext}/**/*"].sort
          spec.extensions = ["ext/#{@rubygem}/extconf.rb"]
        end
      TEXT
      "lib/#{@rubygem}.rb" => <<~TEXT,
        require "#{@rubygem}/#{@rubygem}"

        module #{@holder}
          def self.#{@entry}(number) = "\#{number * 2} in Ruby"
        end
      TEXT
      "ext/#{@rubygem}/extconf.rb" => <<~TEXT,
        require "mkmf"

        create_makefile("#{@rubygem}/#{@rubygem}")
      TEXT
      "ext/#{@rubygem}/#{@rubygem}.c" => <<~TEXT
        #include <ruby.h>

        static VALUE
        #{@call}(VALUE self, VALUE number)
        {
            return #{@function ? "#{@function}(number)" : "LONG2NUM(NUM2LONG(number) + 1)"};
        }

        void
        Init_#{@rubygem}(void)
        {
            rb_define_singleton_method(rb_define_module("#{@holder}"), "#{@call}", #{@call}, 1);
        }
      TEXT
    }
  end
end
