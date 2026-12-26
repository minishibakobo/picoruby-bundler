load File.join(__dir__, "host-bundler.rb")

MRuby.targets["host"].instance_eval do
  linker.flags.flatten!
  linker.flags.delete("-s")
  linker.flags.delete("-Wl,-S")
end
