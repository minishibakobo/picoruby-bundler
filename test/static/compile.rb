require_relative "files"

mrbc = File.join(File.dirname(File.expand_path(ENV.fetch("PICORUBY"))), "mrbc")
File.executable?(mrbc) or abort("FAIL compile: #{mrbc} is not there")

def compile(mrbc, path) = Open3.capture2e(mrbc, "-c", path)

problems = FOR_PICORUBY.filter_map do |path|
  output, status = compile(mrbc, path)
  "#{path}: #{output.lines.first}" unless status.success?
end
accepted = BROKEN_ON_PURPOSE.select { |path| compile(mrbc, path).last.success? }

report("compile",
  "the files are found" => FOR_PICORUBY.size > 200 && BROKEN_ON_PURPOSE.any? ? [] : ["#{FOR_PICORUBY.size} files, #{BROKEN_ON_PURPOSE.size} broken on purpose"],
  "mrbc compiles the files that run on PicoRuby" => problems,
  "mrbc refuses the files that are broken on purpose" => accepted)
