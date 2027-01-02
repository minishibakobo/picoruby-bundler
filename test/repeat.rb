require_relative "names/gate"
require "digest"
require "tmpdir"
require_relative "inputs"
require_relative "invented"
require_relative "day"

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
    rubygems = File.dirname(Invented.new.build(work))
    first, second = ["one", "the other"].map do |name|
      place = File.join(work, name)
      picoruby = Inputs.picoruby_copy(File.join(place, "picoruby"))
      source = Inputs.copy(Inputs.cruby_source, File.join(place, "cruby"))
      output = File.join(place, "output")
      around = name == "one" ? [] : Day.other(File.join(work, "day"), 400)
      Inputs.generate(rubygems, output, picoruby: picoruby, source: source, around: around)
      sleep(1.1)
      contents(output).tap { FileUtils.rm_rf(place) }
    end
    different = (first.keys | second.keys).reject { |file| first[file] == second[file] }
    raise Inputs::Failure, "two outputs differ in #{different.size} files\n#{different.first(20).join("\n")}" if different.any?

    "#{first.size} files, the same twice"
  end
end
