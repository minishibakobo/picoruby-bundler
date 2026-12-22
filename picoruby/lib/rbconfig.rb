module RbConfig
  data = eval(File.read(File.join(PicorubyBundler::HOME, "rbconfig.literals")))
  TOPDIR = data["TOPDIR"]
  DESTDIR = data["DESTDIR"]
  CONFIG = data["CONFIG"]
  MAKEFILE_CONFIG = data["MAKEFILE_CONFIG"]

  def self.expand(val, config = CONFIG)
    newval = val.gsub(/\$\$|\$\(([^()]+)\)|\$\{([^{}]+)\}/) do
      var = $&
      if !(v = $1 || $2)
        "$"
      elsif key = config[v = v[/\A[^:]+(?=(?::(.*?)=(.*))?\z)/]]
        pat, sub = $1, $2
        config[v] = false
        config[v] = RbConfig.expand(key, config)
        key = key.gsub(/#{Regexp.quote(pat)}(?=\s|\z)/) { sub } if pat
        key
      else
        var
      end
    end
    val.replace(newval) unless newval == val
    val
  end

  def self.fire_update!(key, val, mkconf = MAKEFILE_CONFIG, conf = CONFIG)
    return if mkconf[key] == val
    mkconf[key] = val
    keys = [key]
    deps = []
    begin
      re = Regexp.new("\\$\\((?:#{keys.join("|")})\\)|\\$\\{(?:#{keys.join("|")})\\}")
      deps |= keys
      keys.clear
      mkconf.each { |k, v| keys << k if re =~ v }
    end until keys.empty?
    deps.each { |k| conf[k] = mkconf[k].dup }
    deps.each { |k| expand(conf[k]) }
    deps
  end

  def self.ruby
    File.join(CONFIG["bindir"], CONFIG["ruby_install_name"] + CONFIG["EXEEXT"])
  end
end

CROSS_COMPILING = nil unless defined? CROSS_COMPILING
