MRuby::Build.new do |conf|
  conf.toolchain :gcc
  conf.gembox "full-core"
  conf.enable_test
  conf.enable_bintest
end
