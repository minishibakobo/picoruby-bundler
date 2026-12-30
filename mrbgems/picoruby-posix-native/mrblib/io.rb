module CRubyCoreLines
  def self.encoding_of(value)
    return nil if value.nil?
    name = value.to_s.sub(/\ABOM\|/i, "")
    Encoding.find(name)
  rescue ArgumentError
    warn("Unsupported encoding #{name} ignored", uplevel: 2)
    nil
  end

  def self.refuse_transcoding(external)
    raise NotImplementedError, "PicoRuby reads and writes a file in UTF-8 or BINARY only, not in #{external}" if external && CRubyCoreTranscoder.legacy?(external)
  end

  def self.check_encoding(mode, options)
    external = nil
    if String === mode && mode.include?(":")
      parts = mode.split(":")
      external = encoding_of(parts[1]) unless parts[1].nil? || parts[1].empty? || parts[1] == "-"
    end
    if Hash === options
      encoding = options[:encoding]
      if encoding
        names = encoding.to_s.split(":")
        external = encoding_of(names[0])
      end
      external = encoding_of(options[:external_encoding]) if options[:external_encoding]
    end
    refuse_transcoding(external)
  end
end

class IO
  alias __initialize_native initialize

  def initialize(fd, *rest, **options)
    __initialize_native(fd, *rest, **options)
    mode = rest[0]
    mode = options[:mode] if mode.nil? && options[:mode]
    extra = Hash === rest[1] ? options.merge(rest[1]) : options
    CRubyCoreLines.check_encoding(mode, extra)
  rescue Errno::EBADF
    raise Errno::EBADF.new
  end
end

CRubyFeatures.register("io/wait") {}
CRubyFeatures::LOADED["io/wait"] = true
