require "rbconfig"

$stdout.reopen(File::NULL)
$VERBOSE = nil

name_of = Module.instance_method(:name)
methods_of = ->(mod) { mod.instance_methods(false) + mod.private_instance_methods(false) }
core = ObjectSpace.each_object(Module).flat_map { |mod| methods_of.call(mod) + methods_of.call(mod.singleton_class) }.uniq
archdir = RbConfig::CONFIG.fetch("rubyarchdir")
unloaded = Dir.glob("**/*.#{RbConfig::CONFIG.fetch("DLEXT")}", base: archdir).sort.reject do |file|
  require File.join(archdir, file)
  true
rescue LoadError, StandardError
  false
end

modules = ObjectSpace.each_object(Module).select { |mod| name_of.bind_call(mod) }
names = modules.to_h { |mod| [mod, name_of.bind_call(mod)] }
facts = [
  unloaded,
  core,
  names.values.uniq,
  modules.flat_map { |mod| mod.constants(false).map { |constant| mod.equal?(Object) ? constant.to_s : "#{names[mod]}::#{constant}" } }.uniq,
  modules.to_h { |mod| [names[mod], methods_of.call(mod)] },
  modules.to_h { |mod| [names[mod], methods_of.call(mod.singleton_class)] },
  modules.to_h { |mod| [names[mod], mod.ancestors.filter_map { |ancestor| names[ancestor] }] }
]

frozen = lambda do |name, arguments, block|
  target = Module.new.freeze
  block ? target.__send__(name, *arguments) { def probe; end } : target.__send__(name, *arguments)
  false
rescue FrozenError
  true
rescue Exception
  false
end
shapes = [[], [:probe], [:Probe], [:probe, :other], [:probe, 1], [:Probe, 1], [:@probe, 1], [:@@probe, 1], [:Probe, "file"], [Module.new], [Class.new], ["def probe; end"]]
mutators = (Module.instance_methods + Module.private_instance_methods(false)).uniq.select do |name|
  shapes.product([false, true]).any? { |arguments, block| frozen.call(name, arguments, block) }
end

answer = lambda do |receiver, name, arguments|
  receiver.public_send(name, *arguments)
rescue Exception
  :none
end
own = String.public_instance_methods(false) | Comparable.public_instance_methods | BasicObject.public_instance_methods
comparers = (own | Object.public_instance_methods).select do |name|
  [answer.call("ab", name, ["ab"]), answer.call("ab", name, ["zz"])].then { |same, other| [true, false].permutation.include?([same, other]) }
end
substituters = own.select do |name|
  text = +"abc"
  result = answer.call(text, name, ["b", "x"])
  result == "axc" || text == "axc"
end

finders = own.select do |name|
  absent = answer.call("abc", name, ["z"])
  ["a", "b", "c", "abc"].any? { |text| ![nil, false, :none].include?(answer.call("abc", name, [text])) } && !absent
end
child = Class.new(String)
equalities = Module.public_instance_methods.select do |name|
  answer.call(String, name, [String]) == true && [answer.call(String, name, [child]), answer.call(child, name, [String])].all?(false)
end
leading, rising = [Class.new, Object.new].map do |start|
  start.public_methods.select { |name| answer.call(start, name, []).then { |result| Module === result } }
end

File.binwrite(ARGV.fetch(0), Marshal.dump([*facts, mutators, comparers, substituters, leading, rising, finders, equalities]))
