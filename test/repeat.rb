require_relative "names/gate"
require "digest"
require "tmpdir"
require_relative "inputs"
require_relative "invented"

def contents(directory)
  Dir.glob("**/*", File::FNM_DOTMATCH, base: directory).sort.to_h do |file|
    path = File.join(directory, file)
    status = File.lstat(path)
    body = if status.symlink? then File.readlink(path)
           elsif status.file? then Digest::SHA256.file(path).hexdigest
           end
    [file, [status.ftype, status.mode, body]]
  end
end

Inputs.judged("check B") do
  Dir.mktmpdir do |work|
    rubygem = Invented.new.build(work)
    picoruby = Inputs.picoruby_copy(File.join(work, "picoruby"))
    first, second = ["one", "the other"].map do |name|
      output = File.join(work, name)
      Inputs.generate(rubygem, output, picoruby: picoruby)
      sleep(1.1)
      contents(output)
    end
    different = (first.keys | second.keys).reject { |file| first[file] == second[file] }
    raise Inputs::Failure, "two outputs differ in #{different.size} files\n#{different.first(20).join("\n")}" if different.any?

    "#{first.size} files, the same twice"
  end
end
