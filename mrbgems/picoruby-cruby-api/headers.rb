require "digest"
require "fileutils"
require "rbconfig"

module CRubyApiHeaders
  Change = Struct.new(:file, :from, :to)

  VIEWS = {
    "rbasic" => %w[RBASIC RBasic], "rstring" => %w[RSTRING RString], "rarray" => %w[RARRAY RArray], "rtypeddata" => %w[RTYPEDDATA RTypedData],
    "rfile" => %w[RFILE RFile], "robject" => %w[ROBJECT RObject], "rregexp" => %w[RREGEXP RRegexp], "rmatch" => %w[RMATCH RMatch]
  }.freeze

  def self.declare(*functions) = "#ifdef __cplusplus\nextern \"C\" {\n#endif\n#{functions.map { "#{it};\n" }.join}#ifdef __cplusplus\n}\n#endif"

  CHANGES = VIEWS.map do |file, (macro, type)|
    Change.new("ruby/internal/core/#{file}.h", /^#define #{macro}\(obj\) +RBIMPL_CAST\(\(struct #{type} \*\)\(obj\)\)$/,
               "#{declare("struct #{type} *picoruby_#{macro.downcase}(VALUE obj)")}\n#define #{macro}(obj) picoruby_#{macro.downcase}((VALUE)(obj))")
  end + [
    Change.new("ruby/internal/core/rarray.h", /RARRAY\(a\)->as\.heap\.ptr/, "picoruby_array_values(a)"),
    Change.new("ruby/internal/core/rarray.h", /^struct RArray \{$/, "#{declare("const VALUE *picoruby_array_values(VALUE array)", "VALUE rb_ary_entry(VALUE array, long index)", "void rb_ary_store(VALUE array, long index, VALUE value)")}\n\nstruct RArray {"),
    Change.new("ruby/internal/core/rarray.h", /^#define RARRAY_AREF\(a, i\) .*$/, "#define RARRAY_AREF(a, i) rb_ary_entry(a, i)"),
    Change.new("ruby/internal/core/rarray.h", /^    RARRAY_PTR_USE\(ary, ptr,\n +RB_OBJ_WRITE\(ary, &ptr\[i\], v\)\);$/, "    rb_ary_store(ary, i, v);"),
    Change.new("ruby/internal/encoding/encoding.h", /(RB_ENCODING_SET_INLINED\(VALUE obj, int encindex\)\n\{\n).*?\n\}/m, "\\1    void rb_enc_set_index(VALUE obj, int encindex);\n    rb_enc_set_index(obj, encindex);\n}")
  ]

  def self.digest
    headers, arch_headers = RbConfig::CONFIG.fetch_values("rubyhdrdir", "rubyarchhdrdir")
    files = [headers, arch_headers].uniq.flat_map { |directory| Dir.glob("#{directory}/**/*.h").sort.map { [it.delete_prefix(directory), it] } }.uniq(&:last)
    ::Digest::SHA256.hexdigest(files.map { |name, path| "#{name} #{::Digest::SHA256.file(path).hexdigest}\n" }.join + CHANGES.inspect)[0, 16]
  end

  def self.write(from, to)
    CHANGES.group_by(&:file).each do |file, changes|
      text = File.read(File.join(from, file))
      changes.each do |change|
        count = text.scan(change.from).size
        count == 1 or abort("picoruby-cruby-api: #{file} of CRuby #{RUBY_VERSION} has #{count} places of #{change.from.inspect}, not one")
        text = text.sub(change.from, change.to)
      end
      target = File.join(to, file)
      next if File.file?(target) && File.read(target) == text
      FileUtils.mkdir_p(File.dirname(target))
      File.write("#{target}.#{Process.pid}", text)
      File.rename("#{target}.#{Process.pid}", target)
    end
  end
end
