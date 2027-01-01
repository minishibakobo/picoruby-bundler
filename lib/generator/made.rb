require "digest"
require_relative "pin"

module Made
  ROOT = File.expand_path("../..", __dir__)
  PARTS = %w[bin cruby.pin fixed lib].freeze
  FILE = File.join("engine", "made").freeze

  module_function

  def digest(blobs) = Digest::SHA256.hexdigest(blobs.sort.map { |path, blob| "#{path} #{blob}\n" }.join)

  def here
    files = Dir.glob(PARTS.flat_map { |part| [part, "#{part}/**/*"] }, File::FNM_DOTMATCH, base: ROOT).select { |path| File.file?(File.join(ROOT, path)) }.uniq
    digest(files.to_h { |path| [path, blob(File.binread(File.join(ROOT, path)))] })
  end

  def blob(text) = Digest::SHA1.hexdigest("blob #{text.bytesize}\0#{text}")

  def write(output, picoruby)
    File.write(File.join(output, FILE), "generator #{here}\ncruby #{Pin::VERSION} #{Pin::REVISION}\npicoruby #{picoruby}\n")
  end

  def read(output)
    file = File.join(output, FILE)
    File.file?(file) ? File.readlines(file, chomp: true).to_h { |line| line.split(" ", 2) } : nil
  end
end
