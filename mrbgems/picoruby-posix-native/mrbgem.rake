MRuby::Gem::Specification.new('picoruby-posix-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'PosixNative, the POSIX functions that the built-in gems do not give to Ruby, and the methods of File, IO and Process on them'

  %w[mruby-dir mruby-io mruby-process mruby-signal mruby-socket mruby-task-monitor mruby-task-thread].each { |name| spec.add_dependency name }
  %w[picoruby-pathname picoruby-require].each { |name| spec.add_dependency name }
  spec.add_dependency 'mruby-task'
  spec.add_dependency 'hal-task-poll', gemdir: File.expand_path('../hal-task-poll', __dir__)
  spec.add_dependency 'picoruby-machine'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
  spec.add_dependency 'picoruby-encoding-iconv', gemdir: File.expand_path('../picoruby-encoding-iconv', __dir__)

  spec.rbfiles = %w[glob io file_stat file_ops io_constants io_wait io_watch cooperative_io process_system kernel signal io_nonblock io_reopen io_transcode addrinfo socket_nonblock socket_tcp server_backlog argf thread].map { |name| "#{dir}/mrblib/#{name}.rb" }

  build.gems['mruby-io'].cc.defines << 'sysconf=posix_native_sysconf'
  cc.include_paths << "#{MRUBY_ROOT}/mrbgems" << "#{build.gems['mruby-task'].dir}/include"
end
