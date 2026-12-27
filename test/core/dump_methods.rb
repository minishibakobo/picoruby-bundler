require "stringio"
require "strscan"
require "openssl"
require "concurrent/utility/engine"
require "nokogiri"
require "date"
require "yaml"
require "open3"
require "rbconfig"
require "ripper"

dir = File.expand_path(ARGV[0] || __dir__)

gems = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems")
%w[syslog logger].each do |name|
  $LOAD_PATH << File.join(gems, Dir.children(gems).select { |n| n.start_with?("#{name}-") }.sort.last, "lib")
end
require "syslog/logger"

def cruby(*args)
  out, status = Open3.capture2(RbConfig.ruby, *args)
  raise "#{args.inspect} failed" unless status.success?
  out.lines(chomp: true)
end

EXCEPTIONS = <<~'RUBY'
  walk = lambda do |mod, path, seen|
    mod.constants(false).sort.each do |c|
      next if mod == Object && c == :Ractor
      next if mod == IO && c == :Buffer
      next if mod == Ruby && c == :Prism
    value = mod.const_get(c)
      next unless value.is_a?(Module)
      name = path.empty? ? c.to_s : "#{path}::#{c}"
      puts name if value.is_a?(Class) && value <= Exception
      next if seen[value]
      seen[value] = true
      walk.(value, name, seen)
    end
  end
  walk.(Object, "", { Object => true })
RUBY

TIME_ADDED = <<~'RUBY'
  require "time"
  in_time_rb = ->(method) { method.source_location&.first == $LOADED_FEATURES.grep(%r{/time\.rb\z}).first }
  puts Time.instance_methods(false).select { |n| in_time_rb.(Time.instance_method(n)) }.map { |n| "Time##{n}" }
  puts Time.singleton_methods(false).select { |n| in_time_rb.(Time.method(n)) }.map { |n| "Time.#{n}" }
RUBY

SET_API = <<~'RUBY'
  puts Set.instance_methods(false).map { |n| "Set##{n}" }
  puts Set.singleton_methods(false).map { |n| "Set.#{n}" }
  puts "Enumerable#to_set"
RUBY

JSON_API = <<~'RUBY'
  gem "json", ARGV[0] if ARGV[0]
  require "json"
  lines = JSON.singleton_methods.reject { |n| n.start_with?("_") }.map { |n| "JSON.#{n}" }
  %w[JSON::Coder JSON::Fragment JSON::Ext::Generator::State JSON::Ext::ParserConfig JSON::Ext::Parser JSON::GeneratorError JSON::ParserError JSON::ParserOptions].each do |name|
    next if name == "JSON::ParserOptions" && !JSON.constants.include?(:ParserOptions)
    klass = JSON.const_defined?(name.delete_prefix("JSON::")) ? Object.const_get(name) : next
    methods = klass.instance_methods(false)
    methods = %i[json json= to_json] & methods if name == "JSON::Fragment"
    methods.each { |n| lines << "#{name}##{n}" }
    singleton = name == "JSON::Fragment" ? [] : klass.singleton_methods(false)
    singleton.each { |n| lines << "#{name}.#{n}" }
  end
  if JSON::Ext::Generator.const_defined?(:GeneratorMethods)
    JSON::Ext::Generator::GeneratorMethods.constants.each { |c| lines << "JSON::Ext::Generator::GeneratorMethods::#{c}#to_json" }
  else
    lines << "JSON::GeneratorMethods#to_json"
  end
  lines.concat(%w[Kernel#j Kernel#jj].select { |n| Kernel.private_method_defined?(n.delete_prefix("Kernel#")) })
  lines << "Kernel#JSON"
  puts lines
RUBY

JSON_ADD = <<~'RUBY'
  gem "json", ARGV[0] if ARGV[0]
  require "rbconfig"
  gems = File.join(RbConfig::CONFIG["rubylibprefix"], "gems", RbConfig::CONFIG["ruby_version"], "gems")
  %w[ostruct bigdecimal].each do |name|
    $LOAD_PATH << File.join(gems, Dir.children(gems).select { |n| n.start_with?("#{name}-") }.sort.last, "lib")
  end
  require "json/add/core"
  %w[bigdecimal complex ostruct rational set].each { |name| require "json/add/#{name}" }
  from_add = ->(method) { method.source_location&.first.to_s.include?("/json/add/") }
  [Date, DateTime, Time, Range, Regexp, Rational, Complex, Set, Symbol, String, Struct, Exception, OpenStruct, BigDecimal].each do |klass|
    klass.instance_methods(false).select { |n| from_add.(klass.instance_method(n)) }.each { |n| puts "#{klass.name}##{n}" }
    klass.singleton_methods(false).select { |n| from_add.(klass.method(n)) }.each { |n| puts "#{klass.name}.#{n}" }
  end
  require "json/generic_object"
  [JSON::GenericObject].each do |klass|
    klass.instance_methods(false).each { |n| puts "#{klass.name}##{n}" }
    klass.singleton_methods(false).each { |n| puts "#{klass.name}.#{n}" }
  end
RUBY

def lines_for(mod, extra_modules: [], private_names: [])
  out = []
  ([mod] + extra_modules).each do |m|
    m.instance_methods(false).each { |n| out << "#{mod.name}##{n}" }
  end
  private_names.each { |n| out << "#{mod.name}##{n}" }
  mod.singleton_methods(false).each { |n| out << "#{mod.name}.#{n}" }
  out
end

lists = {
  "stringio" => ["StringIO#read"],
  "strscan" => lines_for(StringScanner),
  "core_gaps" => File.readlines(File.join(__dir__, "core_gaps_methods.txt"), chomp: true),
  "bcrypt" => %w[BCrypt::Engine.generate_salt BCrypt::Engine.hash_secret BCrypt::Password.create BCrypt::Password.new],
  "mbedtls_binary" => %w[Digest::Base#digest OpenSSL::Cipher#final OpenSSL::Digest#digest OpenSSL::HMAC#digest OpenSSL::PKCS5.pbkdf2_hmac],
  "openssl_ssl" => %w[OpenSSL::Buffering#read OpenSSL::SSL::SSLContext#verify_hostname= OpenSSL::SSL::SSLContext#verify_mode= OpenSSL::SSL::SSLSocket#connect OpenSSL::SSL::SSLSocket#post_connection_check],
  "zlib_inflate" => ["Zlib::Inflate#inflate"],
  "openssl_classes" => ["OpenSSL::Cipher#iv_len="],
  "date" => [Date, DateTime].flat_map { |k|
    k.instance_methods(false).reject { |n| k.instance_method(n).source_location }.map { |n| "#{k.name}##{n}" } +
      k.singleton_methods(false).reject { |n| k.method(n).source_location }.map { |n| "#{k.name}.#{n}" }
  } + %w[Time#to_date Time#to_datetime Time#to_time]
}

lists["syslog"] = lines_for(Syslog) + lines_for(Syslog::Macros) + lines_for(Syslog::Constants) +
  %w[Syslog.LOG_MASK Syslog.LOG_UPTO Syslog::Constants.LOG_MASK Syslog::Constants.LOG_UPTO Syslog::Option Syslog::Facility Syslog::Level Syslog::Constants Syslog::VERSION] +
  %w[Syslog::Logger::VERSION Syslog::Logger::LEVEL_MAP Syslog::Logger.syslog Syslog::Logger#facility Syslog::Logger#add Syslog::Logger#info Syslog::Logger#warn Syslog::Logger#error Syslog::Logger#fatal Syslog::Logger#unknown Syslog::Logger#debug Syslog::Logger#level= Syslog::Logger#formatter=]

lists["encoding"] = lines_for(Encoding)

lists["ripper"] = [Ripper, Ripper::Lexer, Ripper::Lexer::Elem, Ripper::Lexer::State, Ripper::Filter, Ripper::TokenPattern, Ripper::TokenPattern::MatchData].flat_map { |m| lines_for(m) } +
  %w[Ripper::SexpBuilder Ripper::SexpBuilder#error Ripper::SexpBuilderPP Ripper::Version Ripper::EVENTS Ripper::PARSER_EVENTS Ripper::SCANNER_EVENTS Ripper::PARSER_EVENT_TABLE Ripper::SCANNER_EVENT_TABLE
     Ripper::TokenPattern::MAP Ripper::TokenPattern::Error Ripper::TokenPattern::CompileError Ripper::TokenPattern::MatchError] +
  Ripper.constants.grep(/\AEXPR_/).map { |c| "Ripper::#{c}" }

lists["nokogiri"] = [Nokogiri, Nokogiri::XML::Node, Nokogiri::XML::Document, Nokogiri::XML::DocumentFragment, Nokogiri::HTML4::Document, Nokogiri::HTML4::DocumentFragment].flat_map { |m| lines_for(m) }

lists["process_system"] = ["Kernel#system"]

lists["concurrent_engine"] = lines_for(Concurrent::Utility::EngineDetector)

lists["exceptions"] = cruby("--disable-gems", "-e", EXCEPTIONS) + ["NoMatchingPatternKeyError.raised_by_case_in"]

lists["time"] = cruby("--disable-gems", "-e", TIME_ADDED) + ["Kernel#require", "Kernel.require"]

lists["yaml"] = lines_for(Psych) - ["Psych.config"] + %w[Object#to_yaml Object.yaml_tag Set#encode_with Set#init_with Psych::Exception.name]

lists["set"] = cruby("--disable-gems", "-e", SET_API) + ["Set#instance_variables"]

lists["json"] = cruby("--disable-gems", "-e", JSON_API)

json_2 = File.read(File.join(__dir__, "json_2/Gemfile.lock"))[/^    json \((\S+)\)$/, 1]
lists["json_2"] = cruby("-e", JSON_API, json_2)

lists["json_add"] = cruby("-e", JSON_ADD, json_2)

lists.each do |name, lines|
  File.write(File.join(dir, "#{name}_methods.txt"), lines.uniq.sort.join("\n") + "\n")
  puts "#{name}: #{lines.uniq.size}"
end
