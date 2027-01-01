require "fileutils"

module Room
  ROOT = "/tmp"
  NOWHERE = "/dev/null/"

  module_function

  def hold(key)
    place = File.join(File.realpath(ROOT), "picoruby-bundler-#{key[0, 16]}")
    held = nil
    held = enter(place) until held
    FileUtils.rm_rf(Dir.children(place).map { |name| File.join(place, name) })
    yield(place)
  ensure
    FileUtils.rm_rf(place) if held
    held&.close
  end

  def leave(place, files)
    nowhere = NOWHERE.ljust(place.bytesize, "-")
    files.each do |file|
      text = File.binread(file)
      next unless text.include?(place.b)

      stat = File.stat(file)
      File.chmod(stat.mode | 0o200, file)
      File.binwrite(file, text.gsub(place.b, nowhere))
      File.chmod(stat.mode, file)
      File.utime(stat.atime, stat.mtime, file)
    end
  end

  def enter(place)
    begin
      Dir.mkdir(place, 0o700)
    rescue Errno::EEXIST
      found = File.lstat(place)
      abort("#{place} is not a directory of this user") unless found.directory? && found.owned?
    end
    room = File.open(place)
    room.flock(File::LOCK_EX)
    return room if File.identical?(room, place)

    room.close
  rescue Errno::ENOENT
    nil
  end
end
