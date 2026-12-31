require "fileutils"
require "rbconfig"
require "tmpdir"
require_relative "generator/interpreter"
require_relative "generator/library"
require_relative "generator/packages"
require_relative "generator/recipe"
require_relative "generator/values"

class Generator
  def initialize(rubygems, cruby, picoruby, _revision, output)
    @rubygems, @cruby, @picoruby, @output = [rubygems, cruby, picoruby, output].map { |path| File.expand_path(path) }
  end

  def run
    FileUtils.mkdir_p(@output)
    library = Library.new(@output)
    library.write
    Packages.new(@rubygems, @output).write
    Interpreter.new(@picoruby, @cruby, library, @output).write
  end
end
