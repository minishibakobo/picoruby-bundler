MRuby::Gem::Specification.new('picoruby-frame-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "FrameNative, the bindings of the frames on the call stack, and CRuby's labels of the frames in a backtrace"

  spec.add_dependency 'mruby-binding'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)

  replaced = objfile("#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src/backtrace")
  build.libmruby_objs.delete(replaced) or abort "picoruby-frame-native: #{replaced} is not in the build"
  cc.include_paths << "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/src"
end
