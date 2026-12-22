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
features = opt_features.map { |feature| feature.end_with?("/bundler/setup") ? "bundler/setup" : feature } + features

$VERBOSE = { "true" => true, "false" => false, "nil" => nil }.fetch(verbose) unless verbose.empty?

$LOAD_PATH.unshift(*includes.map { |dir| File.expand_path(dir) })
features.each { |feature| require feature }

if $0 != "-e" && !File.file?($0)
  warn "ruby: No such file or directory -- #{$0} (LoadError)"
  exit 1
end
