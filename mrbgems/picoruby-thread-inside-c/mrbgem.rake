MRuby::Gem::Specification.new('picoruby-thread-inside-c') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "A thread waits for another also in a block that a C function calls: the scheduler runs there, on top of the waiting thread. require waits for a file that another thread is loading"

  spec.add_dependency 'mruby-task'
  spec.add_dependency 'mruby-task-thread'
  spec.add_dependency 'hal-task-poll', gemdir: File.expand_path('../hal-task-poll', __dir__)
  spec.add_dependency 'picoruby-require'
  cc.include_paths << "#{build.gems['mruby-task'].dir}/include"
end
