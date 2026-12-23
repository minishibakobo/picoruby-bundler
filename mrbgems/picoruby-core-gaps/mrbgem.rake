MRuby::Gem::Specification.new('picoruby-core-gaps') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.add_dependency 'mruby-array-ext'
  spec.summary = "What CRuby's core does and mruby's does not, in places that Ruby code cannot reach: **nil, to_ary in the operators of Array, and $~ in the block of grep"

  replaced = objfile("#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src/hash")
  build.libmruby_objs.delete(replaced) or abort "picoruby-core-gaps: #{replaced} is not in the build"
  cc.include_paths << "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/src"
end
