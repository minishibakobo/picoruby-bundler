require "digest"
require "json"

module CacheKey
  def self.of(*inputs) = Digest::SHA256.hexdigest(JSON.generate(inputs))[0, 16]

  def self.bundles(directory)
    Dir.glob("test/**/{Gemfile,Gemfile.lock}", base: directory).reject { |path| path.start_with?("test/cache/", "test/generated/") }.sort.to_h { |path| [path, File.read(File.join(directory, path))] }
  end
end
