includes = ENV.delete("PICORUBY_RUBY_INCLUDES").to_s.split(":").reject(&:empty?)
features = ENV.delete("PICORUBY_RUBY_FEATURES").to_s.split(":").reject(&:empty?)
verbose = ENV.delete("PICORUBY_RUBY_VERBOSE").to_s

options = ENV["RUBYOPT"].to_s.split(" ")
opt_features = []
opt_verbose = ""
until options.empty?
  option = options.shift
  case option
  when "-I" then includes.concat(options.shift.to_s.split(":"))
  when /\A-I(.+)/ then includes.concat($1.split(":"))
  when "-r" then opt_features << options.shift.to_s
  when /\A-r(.+)/ then opt_features << $1
  when "-w", "-W", "-W2" then opt_verbose = "true"
  when "-W1" then opt_verbose = "false"
  when "-W0" then opt_verbose = "nil"
  end
end
verbose = opt_verbose if verbose.empty?
opt_features.map! { it.end_with?("/bundler/setup") ? "bundler/setup" : it } if defined?(PicorubyBundler::SETUP_BUNDLE)
features = opt_features + features

$VERBOSE = { "true" => true, "false" => false, "nil" => nil }.fetch(verbose) unless verbose.empty?

source = ENV.delete("PICORUBY_RUBY_SCRIPT")
if ENV.delete("PICORUBY_RUBY_SEARCH") == "true" && ARGV.first && !ARGV.first.include?("/")
  found = ENV["PATH"].to_s.split(":").map { File.join(it, ARGV.first) }.find { File.file?(it) }
  ARGV[0] = found if found
end
$0 = source ? "-e" : ARGV.first || "-"
Process.argv0

$LOAD_PATH.unshift(*includes.map { File.expand_path(it) })
features.each { require it }

if source
  $0 = "-e"
elsif ARGV.empty? || ARGV.first == "-"
  ARGV.shift
  $0 = "-"
  source = $stdin.read
elsif File.file?(ARGV.first)
  $0 = ARGV.shift
  source = File.read($0)
  if (data = source.b.index(/^__END__\r?\n/))
    DATA = File.open($0)
    DATA.pos = data
    DATA.gets
  end
else
  warn "ruby: No such file or directory -- #{ARGV.first} (LoadError)"
  exit 1
end

FrameNative.core_paths << __FILE__ if defined?(FrameNative.core_paths)
uncaught = nil
killed = nil
at_exit do
  if killed
    Signal.trap(killed.signo, "SYSTEM_DEFAULT")
    Process.kill(killed.signo, $$)
  end
end
at_exit { $stderr.write(uncaught.full_message) if uncaught }
begin
  program = Sandbox.new("main")
  program.close
  program.compile(source, filename: $0)
  program.run_inline
rescue SignalException => killed
  uncaught = killed if Interrupt === killed
  exit 1
rescue SystemExit => error
  exit error.status
rescue Exception => uncaught
  exit 1
end
nil
