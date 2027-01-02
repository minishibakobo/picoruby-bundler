output, = ARGV
constants = Encoding.constants.select { |name| Encoding.const_get(name).is_a?(Encoding) }
names = Encoding.list.to_h { |encoding| [encoding.name, encoding.names - %w[locale external filesystem internal]] }

File.open(output, "w") do |file|
  file.puts "module Encoding", "  NAMES = {"
  names.each { |name, all| file.puts "    #{name.inspect} => #{all.inspect}," }
  file.puts "  }.freeze", ""
  constants.group_by { |name| Encoding.const_get(name).name }.each do |encoding, all|
    file.puts "  value = #{all.map { |one| "const_defined?(:#{one}) ? #{one} : " }.join}Name.new(#{encoding.inspect}).freeze"
    all.each { |one| file.puts "  const_set(:#{one}, value) unless const_defined?(:#{one})" }
  end
  file.puts "end"
end
