require_relative 'corrections'

MRuby::Gem::Specification.new('picoruby-core-gaps') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.add_dependency 'mruby-array-ext'
  spec.add_dependency 'mruby-pack'
  spec.add_dependency 'mruby-task'
  spec.add_dependency 'picoruby-ruby2_keywords'
  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'mruby-encoding-transcode'
  spec.summary = "What CRuby's core does and mruby's does not, in places that Ruby code cannot reach: **nil, to_ary in the operators of Array, $~ in the block of grep, ruby2_keywords, String#encode for UTF-16 and UTF-32, and a nil? that a class defines in the condition of if"

  mruby = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby"
  compiler = build.gems['mruby-compiler']
  cc.include_paths << "#{mruby}/src" << "#{compiler.dir}/src"
  CORE_GAPS_CORRECTIONS.each do |name, corrections|
    sources, objects, list, compile, *includes =
      if name == :task_hal
        task = build.gems['mruby-task']
        ["#{task.dir}/ports/posix", "#{task.build_dir}/ports/posix", task.objs, build.cc, "#{task.dir}/include"]
      elsif name == :codegen
        ["#{compiler.dir}/src", "#{compiler.build_dir}/src", compiler.objs, compiler.cc]
      else
        ["#{mruby}/src", "#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src", build.libmruby_objs, build.cc]
      end
    replaced = objfile("#{objects}/#{name}")
    list.delete(replaced) or abort "picoruby-core-gaps: #{replaced} is not in the build"
    corrected = "#{build_dir}/corrected/#{name}.c"
    file corrected => ["#{sources}/#{name}.c", "#{dir}/corrections.rb"] do |task|
      text = File.read(task.source)
      corrections.each do |original, correction|
        abort "picoruby-core-gaps: #{task.source} does not have this once: #{original}" unless text.scan(original).size == 1
        text.sub!(original) { correction }
      end
      FileUtils.mkdir_p(File.dirname(corrected))
      File.write(corrected, name == :codegen ? text : %(#include "#{dir}/include/core_gaps.h"\n#{text}))
    end
    replacement = objfile("#{build_dir}/corrected/#{name}")
    file replacement => [corrected, "#{dir}/include/core_gaps.h", MRuby::Build.mruby_config_path] do |task|
      compile.run(task.name, corrected, [], [sources, *includes])
    end
    list << replacement
  end
end
