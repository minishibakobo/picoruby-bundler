class File
  class << self
    def link(old, new) = PosixNative.link(CRubyCoreStat.path(old), CRubyCoreStat.path(new))

    def mkfifo(path, mode = 0o666) = PosixNative.mkfifo(CRubyCoreStat.path(path), mode)

    def chown(owner, group, *paths) = __each_path(paths) { PosixNative.chown(it, owner || -1, group || -1, true) }

    def lchown(owner, group, *paths) = __each_path(paths) { PosixNative.chown(it, owner || -1, group || -1, false) }

    def lchmod(mode, *paths) = __each_path(paths) { PosixNative.lchmod(it, mode) }

    def truncate(path, length) = PosixNative.truncate(CRubyCoreStat.path(path), length)

    def realdirpath(path, directory = nil)
      full = expand_path(CRubyCoreStat.path(path), CRubyCoreStat.path(directory || Dir.pwd))
      return realpath(full) if exist?(full)
      return realdirpath(readlink(full), dirname(full)) if symlink?(full)
      join(realpath(dirname(full)), basename(full))
    end

    private

    def __each_path(paths) = paths.each { yield CRubyCoreStat.path(it) }.size
  end

  def chmod(mode)
    raise IOError, "closed stream" if closed?
    File.chmod(mode, path)
    0
  end

  def chown(owner, group)
    raise IOError, "closed stream" if closed?
    File.chown(owner, group, path)
    0
  end
end

class Dir
  def self.home(user = nil)
    return File.expand_path("~#{user}") if user
    home = ENV["HOME"]
    return home if home
    require "etc"
    Etc.getpwuid.dir
  end
end
