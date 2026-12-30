require_relative 'corrections'

MRuby::Gem::Specification.new('picoruby-core-gaps') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'mruby-string-ext'
  spec.add_dependency 'mruby-encoding'
  spec.add_dependency 'picoruby-encoding-ext'
  spec.add_dependency 'picoruby-ruby2_keywords'
  spec.summary = "What CRuby's core does and mruby's does not, in places that Ruby code cannot reach: ruby2_keywords, BEGIN, the alias of a global variable, the name of an encoding on a String, and === of a module in rescue"

  compiler = build.gems['mruby-compiler']
  mruby = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/src"
  header = "#{dir}/include/core_gaps.h"
  places = {
    codegen: ["#{compiler.dir}/src", "#{compiler.build_dir}/src", compiler.objs, compiler.cc],
    vm: [mruby, "#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src", build.libmruby_objs, build.cc]
  }
  cc.include_paths << mruby << "#{compiler.dir}/src"

  CORE_GAPS_CORRECTIONS.each do |name, corrections|
    sources, objects, list, compile = places.fetch(name)
    replaced = objfile("#{objects}/#{name}")
    list.delete(replaced) or abort "picoruby-core-gaps: #{replaced} is not in the build"
    corrected, replacement = "#{build_dir}/corrected/#{name}.c", objfile("#{build_dir}/corrected/#{name}")
    file(corrected => ["#{sources}/#{name}.c", "#{dir}/corrections.rb"]) do |task|
      text = File.read(task.source, encoding: "UTF-8")
      corrections.each do |line, correction|
        abort "picoruby-core-gaps: #{task.source} does not have this once: #{line}" unless text.scan(line).size == 1
        text.sub!(line) { correction }
      end
      FileUtils.mkdir_p(File.dirname(corrected))
      File.write(corrected, "#include \"#{header}\"\n#{text}")
    end
    file(replacement => [corrected, header, MRuby::Build.mruby_config_path]) { compile.run(replacement, corrected, [], [sources]) }
    list << replacement
  end
end
