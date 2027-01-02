require "fileutils"
require "rbconfig"

class Zone
  PASSED = %w[PATH TMPDIR].freeze

  attr_reader :work, :output

  def initialize(work, output)
    @work, @output = work, output
  end

  def source = File.join(@work, "source")

  def cruby = File.join(@work, "cruby")

  def picoruby = File.join(@work, "picoruby")

  def core = File.join(@work, "core")

  def published = File.join(@work, "published")

  def built(name) = File.join(@work, "built", name)

  def enter
    home = File.join(@work, "home")
    FileUtils.mkdir_p(home)
    held = ENV.to_h.slice(*PASSED)
    path = [File.dirname(RbConfig.ruby), held["PATH"]].compact.join(File::PATH_SEPARATOR)
    ENV.replace(held.merge("PATH" => path, "HOME" => home, "LANG" => "C.UTF-8", "SOURCE_DATE_EPOCH" => "0", "LD_PRELOAD" => clock, "GIT_CEILING_DIRECTORIES" => File.dirname(File.realpath(@work))))
    Encoding.default_external = Encoding::UTF_8
  end

  def clock
    File.join(@work, "clock.so").tap { |made| system("gcc", "-w", "-shared", "-fPIC", "-o", made, File.join(__dir__, "clock.c"), exception: true) }
  end

  def rubygem(room, compiler)
    ENV.update("GEM_HOME" => room, "GEM_PATH" => published, "MAKE" => "make CC=#{compiler}")
  end
end
