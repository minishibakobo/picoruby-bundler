module CRubyCoreOpenFlags
  NAMES = [
    :RDONLY, :WRONLY, :RDWR, :APPEND, :CREAT, :EXCL, :TRUNC, :NONBLOCK, :NOCTTY, :BINARY, :SHARE_DELETE,
    :SYNC, :DSYNC, :RSYNC, :NOFOLLOW, :NOATIME, :DIRECT, :TMPFILE
  ]
end

class File
  separator = Constants::SEPARATOR
  path_separator = Constants::PATH_SEPARATOR
  alt_separator = Constants::ALT_SEPARATOR

  module Constants
    remove_const :SEPARATOR
    remove_const :PATH_SEPARATOR
    remove_const :ALT_SEPARATOR
    CRubyCoreOpenFlags::NAMES.each do |name|
      remove_const(name) if const_defined?(name)
    end
    PosixNative::OPEN_FLAGS.each { |name, (platform, _)| const_set(name, platform) }
  end

  SEPARATOR = separator
  Separator = separator
  PATH_SEPARATOR = path_separator
  ALT_SEPARATOR = alt_separator
end

class IO
  include File::Constants
end
