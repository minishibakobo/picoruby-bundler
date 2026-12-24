MRuby::Gem::Specification.new('picoruby-strscan-mruby-regexp') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "The StringScanner of picoruby-strscan on mruby-regexp, with the methods that picoruby-regexp has for it"

  spec.add_dependency 'mruby-regexp'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)

  strscan = "#{MRUBY_ROOT}/mrbgems/picoruby-strscan"
  spec.rbfiles = ["#{strscan}/mrblib/strscan.rb", "#{dir}/mrblib/scan_match.rb"]
  cc.include_paths << "#{strscan}/src"
end
