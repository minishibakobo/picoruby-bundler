MRuby::Gem::Specification.new('hal-task-poll') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "The port of mruby-task for POSIX, with a scheduler that waits for the watched file descriptors while no task can run"

  spec.add_dependency 'mruby-task'
  cc.include_paths << "#{build.gems['mruby-task'].dir}/ports/posix"
end
