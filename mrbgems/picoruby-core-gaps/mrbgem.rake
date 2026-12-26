require_relative 'corrections'

MRuby::Gem::Specification.new('picoruby-core-gaps') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
  spec.add_dependency 'mruby-array-ext'
  spec.add_dependency 'mruby-method'
  spec.add_dependency 'mruby-struct'
  spec.add_dependency 'mruby-proc-ext'
  spec.add_dependency 'mruby-enumerator'
  spec.add_dependency 'mruby-eval'
  spec.add_dependency 'mruby-pack'
  spec.add_dependency 'mruby-task'
  spec.add_dependency 'picoruby-ruby2_keywords'
  spec.add_dependency 'picoruby-machine'
  spec.add_dependency 'picoruby-sandbox'
  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'mruby-regexp'
  spec.add_dependency 'mruby-string-ext'
  spec.summary = "What CRuby's core does and mruby's does not, in places that Ruby code cannot reach: **nil, to_ary in the operators of Array, $~ in the block of grep, ruby2_keywords, and a nil? that a class defines in the condition of if"

  mruby = "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby"
  compiler = build.gems['mruby-compiler']
  regexp = build.gems['mruby-regexp']
  owners = { codegen: compiler, eval: build.gems['mruby-eval'] }
  regexp_header = "#{build_dir}/corrected/include/re_internal.h"
  regexp_sources = Dir.children("#{regexp.dir}/src").filter_map { File.basename(it, '.c').to_sym if it.end_with?('.c') }

  correct = lambda do |name, original, corrected, first_line = nil|
    text = File.read(original, encoding: "UTF-8")
    CORE_GAPS_CORRECTIONS.fetch(name, {}).each do |line, correction|
      abort "picoruby-core-gaps: #{original} does not have this once: #{line}" unless text.scan(line).size == 1
      text.sub!(line) { correction }
    end
    FileUtils.mkdir_p(File.dirname(corrected))
    File.write(corrected, "#{first_line}#{text}")
  end

  file(regexp_header => ["#{regexp.dir}/include/re_internal.h", "#{dir}/corrections.rb"]) { correct.call(:re_internal, it.source, regexp_header) }

  cc.include_paths << "#{MRUBY_ROOT}/mrbgems" << "#{mruby}/src" << "#{compiler.dir}/src" << "#{build.gems['mruby-task'].dir}/include" << "#{regexp.dir}/src"

  (CORE_GAPS_CORRECTIONS.keys - [:re_internal] | regexp_sources).each do |name|
    owner = regexp_sources.include?(name) ? regexp : owners[name]
    sources, objects, list =
      if owner
        ["#{owner.dir}/src", "#{owner.build_dir}/src", owner.objs]
      else
        ["#{mruby}/src", "#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src", build.libmruby_objs]
      end
    header = { regexp => regexp_header, nil => "#{dir}/include/core_gaps.h" }[owner]
    replaced = objfile("#{objects}/#{name}")
    list.delete(replaced) or abort "picoruby-core-gaps: #{replaced} is not in the build"
    corrected = "#{build_dir}/corrected/#{name}.c"
    file(corrected => ["#{sources}/#{name}.c", "#{dir}/corrections.rb", *header]) { correct.call(name, it.source, corrected, header && %(#include "#{header}"\n)) }
    replacement = objfile("#{build_dir}/corrected/#{name}")
    file replacement => [corrected, *header, MRuby::Build.mruby_config_path] do |task|
      (owner || build).cc.run(task.name, corrected, [], [sources])
    end
    list << replacement
  end
end
