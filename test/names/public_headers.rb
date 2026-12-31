require "rbconfig"
require "set"

class PublicHeaders
  DECLARED = /\b([A-Za-z_]\w*)\s*\(|^\s*#\s*define\s+(\w+)/
  DEFINED = /^(?:\w[\w \t*]*[ \t*])?([A-Za-z_]\w*)\s*\([^;{}()]*(?:\([^()]*\)[^;{}()]*)*\)\s*\{/

  def initialize(cruby, picoruby)
    @names = Set.new
    @defined = Dir.glob("*.{c,h,y}", base: cruby).concat(Dir.glob("{internal,enc,missing,gc}/**/*.{c,h}", base: cruby)).flat_map { |file| plain(File.join(cruby, file)).scan(DEFINED).flatten }.to_set
    trees = [RbConfig::CONFIG.fetch("rubyhdrdir"), RbConfig::CONFIG.fetch("rubyarchhdrdir"), *Dir.glob("**/include", File::FNM_DOTMATCH, base: picoruby).map { |directory| File.join(picoruby, directory) }]
    trees.each { |tree| Dir.glob("**/*.h", base: tree).each { |file| read(File.join(tree, file)) } }
    replaceable(cruby).each { |file| read(file) }
  end

  def include?(name) = @names.include?(name)

  def hidden?(name) = name.include?("_") && @defined.include?(name)

  private

  def read(file) = @names.merge(declared(plain(file)))

  def plain(file) = File.binread(file).force_encoding("UTF-8").scrub.gsub(%r{/\*.*?\*/|//[^\n]*}m, " ")

  def declared(text) = text.scan(DECLARED).flatten.compact

  def replaceable(source)
    Dir.glob("*/*/extconf.rb", base: source).map { |file| File.dirname(file, 2) }.uniq.flat_map do |place|
      parts = Dir.glob("#{place}/*/extconf.rb", base: source).map { |file| Dir.glob(File.join(source, File.dirname(file), "*.c")).map { |code| File.binread(code) }.join }
      next [] if parts.size < 2

      headers = Dir.glob(File.join(source, place, "*.h"))
      headers.select do |header|
        next true if parts.all? { |code| code.match?(/^\s*#\s*include\s+"(?:[^"]*\/)?#{Regexp.escape(File.basename(header))}"/) }

        names = plain(header).lines.grep_v(/\A\s*#/).join.scan(/\b([A-Za-z_]\w*)\s*\([^;{}]*\)\s*;/).flatten.uniq
        names.any? && names.all? { |name| parts.count { |code| code.match?(/^(?:\w[\w \t*]*[ \t*])?#{name}\s*\(/) } > 1 }
      end
    end
  end
end
