require "shellwords"
require "tmpdir"

abort "usage: PICORUBY=<profile build> ruby tools/profile.rb [--from-start] [--top <n>] [--lines <function>] -- <command>" unless (split = ARGV.index("--")) && ENV["PICORUBY"]
options = ARGV[0...split]
command = ARGV[(split + 1)..]
top = options.include?("--top") ? Integer(options[options.index("--top") + 1]) : 40
function = options[options.index("--lines") + 1] if options.include?("--lines")
binary = File.realpath(ENV["PICORUBY"])
abort "#{binary} has no symbols, build it with bundle picoruby build --profile" if `nm #{binary.shellescape} 2>&1`.lines.size < 100

def symbols(library)
  table = `nm -n --defined-only #{library.shellescape} 2>/dev/null`
  table = `nm -Dn --defined-only #{library.shellescape} 2>/dev/null` if table.lines.size < 5
  table.lines.map(&:split).select { it[1]&.match?(/\A[tTwWi]\z/) }.map { |address, _, name| [address.hex, name] }.sort_by(&:first)
end

Dir.mktmpdir do |directory|
  sampler = File.join(directory, "sampler.so")
  system(ENV["CC"] || "cc", "-O2", "-shared", "-fPIC", "-o", sampler, File.join(__dir__, "profile_sampler.c"), "-ldl", exception: true)
  results = File.join(directory, "results")
  Dir.mkdir(results)
  environment = { "LD_PRELOAD" => sampler, "PROFILE_BINARY" => binary, "PROFILE_DIRECTORY" => results }
  environment["PROFILE_FROM_START"] = "1" if options.include?("--from-start")
  system(environment, *command)
  samples = Dir.glob("#{results}/*").flat_map { |file| File.readlines(file, chomp: true).map { it.split(" ", 2) } }
  abort "no samples: set ENV[\"PROFILE_ON\"] in the program where the part to measure begins, or pass --from-start" if samples.empty?
  tables = samples.map(&:last).uniq.to_h { [it, symbols(it)] }
  names = samples.map do |address, library|
    table = tables[library]
    index = table.bsearch_index { it[0] > address.hex }
    table.empty? ? File.basename(library) : table[(index || table.size) - 1][1]
  end
  puts "#{samples.size} samples"
  names.tally.sort_by { -_2 }.first(top).each { |name, count| puts "%5.1f%% %s" % [count * 100.0 / samples.size, name] }
  next unless function
  addresses = samples.zip(names).filter_map { |(address, library), name| address if name == function && library == binary }
  abort "no samples in #{function}" if addresses.empty?
  lines = IO.popen(["addr2line", "-e", binary], "r+") { |io| io.puts(addresses); io.close_write; io.readlines(chomp: true) }
  puts "", "#{function} by line"
  lines.map { it.sub(/ \(discriminator.*/, "") }.tally.sort_by { -_2 }.first(top).each { |line, count| puts "%5.1f%% %s" % [count * 100.0 / samples.size, line] }
end
