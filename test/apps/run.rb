require_relative "../names/gate"
require "tmpdir"
require_relative "../outside"
require_relative "apart"
require_relative "cruby"

def compared(app, work, source, config)
  expected, versions, place, cruby = by_cruby(work, app, source, config)
  File.write(File.join(Inputs::CACHE, "app-cruby.txt"), expected)
  File.write(File.join(Inputs::CACHE, "locks", app, "used"), versions.map { |pair| "#{pair.join(" ")}\n" }.join)
  whole = Inputs.closure(versions)
  rubygems = Inputs.fetch(whole, File.join(work, "rubygems"))
  puts "CRuby ran the scenario: #{expected.lines.size} lines, #{versions.size} RubyGem packages, #{whole.size} with what their sources need"
  FileUtils.rm_rf(cruby)

  outside = Outside.new(work, Inputs.picoruby)
  puts outside
  output = File.join(work, "output")
  Outside.untouched(Inputs.picoruby) { Inputs.generate(rubygems, output, picoruby: Inputs.picoruby) }
  processes = File.join(work, "processes")
  outside.on(output, place, settled(work, config)) do
    actual = scenario(outside.bin, outside.box, place, outside.engine, outside.inside.first, processes)
    File.write(File.join(Inputs::CACHE, "app-picoruby.txt"), actual)
    outside.prove_all(processes)
    outside.prove
    raise Inputs::Failure, "PicoRuby and CRuby differ, see app-cruby.txt and app-picoruby.txt in #{Inputs::CACHE}\n#{Apart.told(expected, actual)}" unless actual == expected
  end
end

Inputs.apps.each do |app|
  Inputs.judged("app #{app}") do
    Dir.mktmpdir do |work|
      Index.open(Inputs::PUBLISHED, Inputs::KEPT) { |config, source| compared(app, work, source, config) }
    end
  end
end
