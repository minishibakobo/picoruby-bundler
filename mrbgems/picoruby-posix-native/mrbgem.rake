MRuby::Gem::Specification.new('picoruby-posix-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'PosixNative, the POSIX functions that the built-in gems do not give to Ruby, and the methods of File, IO and Process on them'

  %w[mruby-io mruby-process mruby-socket].each { |name| spec.add_dependency name }
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)

  spec.rbfiles = %w[io file_ops io_constants process_system socket_tcp].map { |name| "#{dir}/mrblib/#{name}.rb" }
end
