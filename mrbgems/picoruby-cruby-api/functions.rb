require "digest"
require "open3"

# Writes functions.c: the functions of CRuby's C API that equal a method, from methods.txt and the prototypes in the headers of CRuby.
module CRubyApiFunctions
  Prototype = Struct.new(:type, :name, :parameters)
  HEADERS = %w[ruby/ruby.h ruby/encoding.h ruby/io.h ruby/re.h ruby/st.h ruby/thread.h ruby/debug.h ruby/util.h ruby/ractor.h ruby/random.h ruby/memory_view.h ruby/thread_native.h].freeze
  PASS = {
    "VALUE" => "%s", "ID" => "ID2SYM(%s)", "long" => "LONG2NUM(%s)", "rb_len_t" => "LONG2NUM(%s)", "int" => "INT2NUM(%s)", "unsigned int" => "UINT2NUM(%s)", "size_t" => "SIZET2NUM(%s)", "double" => "DBL2NUM(%s)",
    "const char *" => "rb_utf8_str_new_cstr(%s)", "rb_encoding *" => "rb_enc_from_encoding(%s)"
  }.freeze
  GIVE = {
    "VALUE" => "return %s;", "void" => "%s;", "int" => "VALUE result = %s;\n  return RB_INTEGER_TYPE_P(result) ? NUM2INT(result) : RTEST(result);", "long" => "return NUM2LONG(%s);", "rb_len_t" => "return NUM2LONG(%s);",
    "size_t" => "return NUM2SIZET(%s);", "double" => "return NUM2DBL(%s);", "ID" => "return SYM2ID(%s);", "_Bool" => "return RTEST(%s);"
  }.freeze

  # text is the output of the preprocessor for HEADERS
  def self.prototypes(text)
    text = text.gsub(/^#.*$/, "").gsub(/__extension__/, "")
    nil while text.gsub!(/__attribute__\s*\(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)\)/, " ")
    nil while text.gsub!(/\{[^{}]*\}/, ";")
    text.split(";").filter_map do |declaration|
      line = declaration.gsub(/\s+/, " ").strip
      next unless line =~ /\A(?:extern )?((?:const )?(?:unsigned |struct |enum )?\w+(?: const)?(?: long| int)?[ *]+)((?:rb_|ruby_|onig)\w+) ?\((.*)\)\z/
      type, name, list = $1, $2, $3
      next if list =~ /\(/ || type.start_with?("static", "return")
      parameters = list == "void" ? [] : list.split(",").map(&:strip)
      Prototype.new(clean(type), name, parameters.map { clean(it.sub(/(?<=[ *])\w+(\[\])?\z/) { it.match?(/\A(int|long|char|VALUE|ID|size_t|double)\z/) ? it : $1.to_s }) })
    end.uniq(&:name)
  end

  def self.clean(type) = type.gsub(/\bvolatile\b/, "").gsub(/\s+/, " ").gsub(/ ?\*/, " *").gsub("const OnigEncodingType *", "rb_encoding *").sub(/\Aint32_t\z/, "int").strip

  def self.rows(path) = File.readlines(path, chomp: true).reject { it.empty? || it.start_with?("#") }.map(&:split)

  def self.source(rows, prototypes)
    known = prototypes.to_h { [it.name, it] }
    body = rows.map do |name, receiver, method, *arguments|
      prototype = known[name] or abort("picoruby-cruby-api: methods.txt has #{name}, which the headers of CRuby do not declare")
      function(prototype, receiver, method, arguments)
    end
    "/* Written by functions.rb from methods.txt */\n#include \"cruby.h\"\n\n#{body.join("\n")}"
  end

  CLASSES = {
    "rb_eArgError" => "ArgumentError", "rb_eSignal" => "SignalException", "rb_eFatal" => "Exception", "rb_eNotImpError" => "NotImplementedError", "rb_eNoMemError" => "NoMemoryError",
    "rb_eZeroDivError" => "ZeroDivisionError", "rb_eSysStackError" => "SystemStackError", "rb_eEncCompatError" => "Encoding::CompatibilityError", "rb_eMathDomainError" => "Math::DomainError",
    "rb_cStat" => "File::Stat", "rb_cMatch" => "MatchData", "rb_mWaitReadable" => "IO::WaitReadable", "rb_mWaitWritable" => "IO::WaitWritable"
  }.freeze

  # The variables of the headers that hold a class or a module, and what CRubyApi.classes sets them to
  def self.classes(text) = text.scan(/^extern .*?\bVALUE (rb_[cme][A-Z]\w*);/).flatten.uniq.sort.to_h { [it, CLASSES[it] || it[4..]] }

  def self.classes_source(classes)
    <<~C
      /* Written by functions.rb from the headers of CRuby */
      #include "cruby.h"
      #include "cruby_api.h"

      #{classes.keys.map { "VALUE #{it};" }.join("\n")}

      const cruby_api_class_t cruby_api_classes[] = {
      #{classes.map { |variable, name| "  { &#{variable}, #{name.inspect} }," }.join("\n")}
        { NULL, NULL }
      };
    C
  end

  NAMES = /\A_?((?:rb|ruby|rbimpl|onig|onigenc|picoruby)_\w+)\z/

  def self.defined(objects)
    text, status = Open3.capture2("nm", "-g", RUBY_PLATFORM.include?("darwin") ? "-U" : "--defined-only", *objects)
    status.success? or abort("picoruby-cruby-api: nm failed")
    text.lines.filter_map { it.split.then { |words| words.last[NAMES, 1] if words.size == 3 } }.uniq.sort
  end

  def self.missing(defined, prototypes) = (prototypes.map(&:name) - defined).sort

  # A function that the headers have and PicoRuby lacks raises NotImplementedError. An extconf.rb that asks for it is told that it is not there.
  def self.missing_source(defined, prototypes)
    <<~C
      /* Written by functions.rb */
      __attribute__((noreturn)) void cruby_api_missing(const char *name);

      #{missing(defined, prototypes).map { "__attribute__((noreturn)) void #{it}(void) { cruby_api_missing(#{it.inspect}); }" }.join("\n")}
    C
  end

  # The table of all that an extension may use, which also keeps the linker from leaving any of it out
  # What ruby/version.h declares: the version of the CRuby whose headers these are
  def self.version_source
    texts = { 'version' => RUBY_VERSION, 'release_date' => RUBY_RELEASE_DATE, 'platform' => RUBY_PLATFORM, 'description' => RUBY_DESCRIPTION, 'copyright' => RUBY_COPYRIGHT, 'engine' => RUBY_ENGINE }
    api = [RbConfig::CONFIG['MAJOR'], RbConfig::CONFIG['MINOR'], 0].join(', ')
    texts.map { |name, text| "const char ruby_#{name}[] = #{text.dump};\n" }.join + "const int ruby_api_version[3] = { #{api} };\nconst int ruby_patchlevel = #{RUBY_PATCHLEVEL};\n"
  end

  def self.exports_source(defined, missing, digest)
    entries = defined.map { [it, 1] } + missing.map { [it, 0] }
    <<~C
      /* Written by functions.rb */
      #include "cruby_api.h"

      #{entries.map { "extern char #{it.first}[];" }.join("\n")}

      const char cruby_api_digest[] = #{::Digest::SHA256.hexdigest([digest, RUBY_PLATFORM, *defined].join("\n"))[0, 16].inspect};
      const cruby_api_export_t cruby_api_exports[] = {
      #{entries.map { "  { #{it.first.inspect}, #{it.first}, #{it.last} }," }.join("\n")}
        { 0, 0, 0 }
      };
    C
  end

  def self.symbol_list(exports, darwin)
    names = exports.scan(/^extern char (\w+)\[\];/).flatten
    darwin ? names.map { "_#{it}\n" }.join : "{\n#{(names.empty? ? ["mrb_open"] : names).map { "  #{it};\n" }.join}};\n"
  end

  def self.function(prototype, receiver, method, arguments)
    pass = ->(word) { word.match?(/\A\d+\z/) ? format(PASS.fetch(prototype.parameters.fetch(word.to_i)) { abort("picoruby-cruby-api: #{prototype.name}: no conversion of #{it}") }, "a#{word}") : word }
    call = +"rb_funcall(#{pass.(receiver)}, rb_intern(#{method.inspect}), #{arguments.size}#{arguments.map { ", #{pass.(it)}" }.join})"
    give = GIVE.fetch(prototype.type) { abort("picoruby-cruby-api: #{prototype.name}: no conversion to #{it}") }
    parameters = prototype.parameters.each_with_index.map { |type, index| "#{type} a#{index}" }.join(", ")
    "#{prototype.type}\n(#{prototype.name})(#{parameters.empty? ? "void" : parameters})\n{\n  #{format(give, call)}\n}\n"
  end
end
