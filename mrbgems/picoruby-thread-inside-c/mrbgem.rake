MRuby::Gem::Specification.new('picoruby-thread-inside-c') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "Thread.__run_others, which runs the other threads while a C function of an extension waits in one"

  spec.add_dependency 'mruby-task'
  spec.add_dependency 'mruby-task-thread'
  spec.add_dependency 'hal-task-poll', gemdir: File.expand_path('../hal-task-poll', __dir__)
  cc.include_paths << "#{build.gems['mruby-task'].dir}/include"
end
