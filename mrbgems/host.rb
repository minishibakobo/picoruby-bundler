default = "#{MRUBY_ROOT}/build_config/default.rb"
more = "  conf.gem core: 'picoruby-picotest' if ENV['FILL_TEST']\n" \
       "  Dir[#{File.join(__dir__, "*", "mrbgem.rake").inspect}].sort.each { |file| conf.gem File.dirname(file) }\nend\n"
eval File.read(default).sub(/^end\s*\z/) { more }, binding, default
