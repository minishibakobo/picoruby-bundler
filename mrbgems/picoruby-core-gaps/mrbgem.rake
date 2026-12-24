MRuby::Gem::Specification.new('picoruby-core-gaps') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.add_dependency 'mruby-array-ext'
  spec.add_dependency 'mruby-pack'
  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'mruby-encoding-transcode'
  spec.summary = "What CRuby's core does and mruby's does not, in places that Ruby code cannot reach: **nil, to_ary in the operators of Array, $~ in the block of grep, String#encode for UTF-16 and UTF-32, and a nil? that a class defines in the condition of if"

  replaced = objfile("#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src/hash")
  build.libmruby_objs.delete(replaced) or abort "picoruby-core-gaps: #{replaced} is not in the build"
  cc.include_paths << "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/src"

  compiler = build.gems['mruby-compiler']
  optimized = objfile("#{compiler.build_dir}/src/codegen")
  compiler.objs.delete(optimized) or abort "picoruby-core-gaps: #{optimized} is not in the build"
  replacement = objfile("#{compiler.build_dir}/codegen_nil_p")
  file replacement => ["#{dir}/compiler/codegen_nil_p.c", "#{compiler.dir}/src/codegen.c"] do |task|
    compiler.cc.run(task.name, task.prerequisites.first, [%(CODEGEN_SOURCE='"#{task.prerequisites[1]}"')])
  end
  compiler.objs << replacement
end
