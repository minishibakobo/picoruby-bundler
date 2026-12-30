class File
  def chmod(mode)
    raise IOError, "closed stream" if closed?
    File.chmod(mode, path)
    0
  end
end

class Dir
  def self.home = ENV.fetch("HOME")
end
