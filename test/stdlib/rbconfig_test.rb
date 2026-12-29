require_relative "check"
require "rbconfig"

check("RbConfig constants", [:CONFIG, :DESTDIR, :MAKEFILE_CONFIG, :TOPDIR]) { RbConfig.constants.sort }
check("RbConfig::CONFIG class", Hash) { RbConfig::CONFIG.class }
check("RbConfig::MAKEFILE_CONFIG class", Hash) { RbConfig::MAKEFILE_CONFIG.class }
check("RbConfig::CONFIG values are strings", true) { RbConfig::CONFIG.values.all? { |v| v.is_a?(String) } }
check("RbConfig::CONFIG rubylibdir directory", true) { File.directory?(RbConfig::CONFIG["rubylibdir"]) }
check("RbConfig::CONFIG libdir directory", true) { File.directory?(RbConfig::CONFIG["libdir"]) }
check("RbConfig::CONFIG UNICODE_VERSION shape", true) { RbConfig::CONFIG["UNICODE_VERSION"].match?(/\A\d+\.\d+\.\d+\z/) }
check("RbConfig::TOPDIR directory", true) { File.directory?(RbConfig::TOPDIR) }
check("RbConfig::DESTDIR", "") { RbConfig::DESTDIR }

COMMAND_KEYS = %w[DLEXT bindir ruby_install_name RUBY_INSTALL_NAME EXEEXT]

def table_digest(table)
  sum = 0
  keys = table.keys - COMMAND_KEYS
  keys.sort.each do |k|
    "#{k}\0#{table[k]}\n".each_byte { |b| sum = (sum * 131 + b) % 1_000_000_007 }
  end
  "#{keys.size} #{sum}"
end

puts "TOPDIR #{RbConfig::TOPDIR.inspect}"
puts "DESTDIR #{RbConfig::DESTDIR.inspect}"
puts "CONFIG #{table_digest(RbConfig::CONFIG)}"
puts "MAKEFILE_CONFIG #{table_digest(RbConfig::MAKEFILE_CONFIG)}"

check("RbConfig.ruby", File.join(RbConfig::CONFIG["bindir"], RbConfig::CONFIG["ruby_install_name"] + RbConfig::CONFIG["EXEEXT"])) { RbConfig.ruby }
check("RbConfig.ruby is a file", true) { File.file?(RbConfig.ruby) }

check("RbConfig.expand variable", "/a/b") { RbConfig.expand("$(x)/b", { "x" => "/a" }) }
check("RbConfig.expand brace variable", "/a/b") { RbConfig.expand("${x}/b", { "x" => "/a" }) }
check("RbConfig.expand dollar", "$x") { RbConfig.expand("$$x", { "x" => "/a" }) }
check("RbConfig.expand unknown variable", "$(y)/b") { RbConfig.expand("$(y)/b", { "x" => "/a" }) }
check("RbConfig.expand nested", "/a/b/c") { RbConfig.expand("$(y)/c", { "x" => "/a", "y" => "$(x)/b" }) }
check("RbConfig.expand substitution", "a.o b.o") { RbConfig.expand("$(x:.c=.o)", { "x" => "a.c b.c" }) }
check("RbConfig.expand replaces the receiver", ["/a/b", true]) do
  s = +"$(x)/b"
  [RbConfig.expand(s, { "x" => "/a" }), s == "/a/b"]
end
check("RbConfig.expand of a CONFIG value", RbConfig::CONFIG["bindir"]) { RbConfig.expand(RbConfig::MAKEFILE_CONFIG["bindir"].dup) }

check("RbConfig.fire_update! returns the dependent keys", ["PROBE_A", "PROBE_B"]) do
  mk = { "PROBE_A" => "a", "PROBE_B" => "$(PROBE_A) -shared" }
  conf = { "PROBE_A" => "a", "PROBE_B" => "a -shared" }
  RbConfig.fire_update!("PROBE_A", "b", mk, conf)
end
check("RbConfig.fire_update! rewrites both tables", [{ "PROBE_A" => "b", "PROBE_B" => "$(PROBE_A) -shared" }, { "PROBE_A" => "b", "PROBE_B" => "$(PROBE_A) -shared" }]) do
  mk = { "PROBE_A" => "a", "PROBE_B" => "$(PROBE_A) -shared" }
  conf = { "PROBE_A" => "a", "PROBE_B" => "a -shared" }
  RbConfig.fire_update!("PROBE_A", "b", mk, conf)
  [mk, conf]
end
check("RbConfig.fire_update! with the same value", nil) do
  mk = { "PROBE_A" => "a" }
  RbConfig.fire_update!("PROBE_A", "a", mk, { "PROBE_A" => "a" })
end

check("CROSS_COMPILING", [true, nil]) { [Object.const_defined?(:CROSS_COMPILING), CROSS_COMPILING] }

check("RbConfig::CONFIG arch is RUBY_PLATFORM", RUBY_PLATFORM) { RbConfig::CONFIG["arch"] }
puts RUBY_PLATFORM

check_finish
