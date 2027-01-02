# units.rb <source of CRuby> <place> : the units of a CRuby, as the generator reads them
require "#{ENV["S"]}/link/gen/lib/generator/core"; require "#{ENV["S"]}/link/gen/lib/generator/cruby"
Zone = Struct.new(:source, :cruby)
given, place = ARGV
cruby = Cruby.new(given, Zone.new("#{place}/source", "#{place}/build"), "#{place}/build.log")
cruby.prepare
flags = [*cruby.flags, "-I#{Core::FIXED}", "-include", Core::PRELUDE]
units = Crew.map(cruby.files) { |object, file| [object, Unit.preprocess(file, flags)] }
machine = units.filter_map { |object, unit| object if unit.pieces.any? { |piece| cruby.machine?(piece.origin) } }
File.binwrite("#{place}/units.bin", Marshal.dump([units, machine, cruby.flags]))
puts "#{units.size} units, #{machine.size} of the VM"
