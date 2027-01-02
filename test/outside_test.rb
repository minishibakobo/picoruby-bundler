require "tmpdir"
require "json"
require_relative "outside"
require_relative "stand"

source = Inputs.picoruby
output = ARGV[0] || JSON.parse(File.read(File.join(Stand.place("inputs")))).fetch("made")
failed = []
check = ->(title, passed) { puts "#{passed ? "ok  " : "FAIL"} #{title}"; failed << title unless passed }
refused = lambda do |&body|
  body.call
  false
rescue Inputs::Failure => error
  error.message.include?("is not PicoRuby")
end

Dir.mktmpdir do |work|
  outside = Outside.new(work, source)
  outside.on(output) do
    check.("the output is seen to be PicoRuby, a turn of the program is a turn of its VM", outside.prove("puts [1, 2].sum") == "3\n")
    found = outside.send(:start, "turns = 0\nThread.new { loop { sleep(0.01) } }\nGATE\n$stdout.sync = true\nloop { [1].each { |one| turns += one }; puts(turns) if turns % 2000 == 0 }\n") do |input, out, pid|
      input.puts
      out.gets
      still = Outside.held(pid, outside.inside.first) do
        sleep(1)
        out.read_nonblock(1 << 20, exception: false) while out.wait_readable(0)
        !out.wait_readable(1)
      end
      [still, !!out.wait_readable(10) && out.gets.match?(/\d/)]
    end
    check.("a program stands while the VM of PicoRuby is held, and goes on after", found == [true, true])
    told = [outside.engine, RbConfig.ruby].map do |engine|
      outside.send(:start, "GATE\nsleep 3\n") do |input, _, pid|
        input.puts
        file = File.join(work, "told")
        Outside.watch("one", pid, engine, outside.inside.first, file).join
        File.read(file).tap { File.delete(file) }.split("\t")[1].to_i
      end
    end
    check.("a process is seen to be the PicoRuby of the output and no other", told.first.positive? && told.last.zero?)
  end
end

Dir.mktmpdir do |work|
  false_one = File.join(work, "false")
  FileUtils.mkdir_p([File.join(false_one, "bin"), File.join(false_one, "engine")])
  FileUtils.cp(File.join(output, "engine", "picoruby"), File.join(false_one, "engine"))
  File.write(File.join(false_one, "bin", "ruby"), "#!/bin/sh\nexec #{RbConfig.ruby} \"$@\"\n")
  File.chmod(0o755, File.join(false_one, "bin", "ruby"))
  outside = Outside.new(work, source)
  outside.on(false_one, RbConfig::CONFIG.fetch("prefix")) do
    check.("CRuby in the place of PicoRuby is refused", refused.call { outside.prove })
  end
end

Dir.mktmpdir do |work|
  false_one = File.join(work, "false")
  FileUtils.mkdir_p([File.join(false_one, "bin"), File.join(false_one, "engine")])
  FileUtils.cp(RbConfig.ruby, File.join(false_one, "engine", "picoruby"))
  File.write(File.join(false_one, "bin", "ruby"), "#!/bin/sh\nexec #{File.join(false_one, "engine", "picoruby")} \"$@\"\n")
  File.chmod(0o755, File.join(false_one, "bin", "ruby"))
  outside = Outside.new(work, source)
  outside.on(false_one, RbConfig::CONFIG.fetch("prefix")) do
    check.("CRuby under the name of PicoRuby is refused", refused.call { outside.prove })
  end
end

Dir.mktmpdir do |work|
  file = File.join(work, "one")
  File.write(file, "1")
  check.("a source that a check changes is seen", begin
    Outside.untouched(work) { File.write(file, "2") }
    false
  rescue Inputs::Failure
    true
  end)
end
exit(1) if failed.any?
