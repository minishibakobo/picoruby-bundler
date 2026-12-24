class CRubyCoreArgf
  include Enumerable

  attr_accessor :lineno

  def initialize
    @lineno = 0
    @file = nil
    @name = "-"
    @started = false
  end

  def argv = ARGV

  def file
    __open unless @file
    @file || $stdin
  end

  def filename
    file
    @name
  end
  alias path filename

  def gets(*args, chomp: false)
    line = nil
    line = @file.gets(*args, chomp:) || (__close && nil) while line.nil? && (@file || __open)
    $. = @lineno += 1 if line
    $_ = line
  end

  def readline(*args, chomp: false) = gets(*args, chomp:) || raise(EOFError, "end of file reached")

  def each_line(*args, chomp: false)
    return enum_for(:each_line, *args, chomp:) unless block_given?
    while (line = gets(*args, chomp:))
      yield line
    end
    self
  end
  alias each each_line

  def readlines(*args, chomp: false) = each_line(*args, chomp:).to_a
  alias to_a readlines

  def read(length = nil)
    text = +""
    while (@file || __open) && (length.nil? || text.bytesize < length)
      text << (@file.read(length && length - text.bytesize) || "")
      __close if length.nil? || text.bytesize < length
    end
    length && length > 0 && text.empty? ? nil : text
  end

  def eof?
    raise IOError, "ARGF is not opened for reading" unless @file
    @file.eof?
  end
  alias eof eof?

  def skip
    __close if @file
    self
  end

  def close
    file
    __close
    self
  end

  def to_s = "ARGF"
  alias inspect to_s

  private

  def __open
    return if @started && ARGV.empty?
    @name = @started || !ARGV.empty? ? ARGV.shift : "-"
    @started = true
    @file = @name == "-" ? $stdin : File.open(@name)
  end

  def __close
    @file.close unless @file.equal?($stdin)
    @file = nil
    true
  end
end

ARGF = CRubyCoreArgf.new
