MRuby::Gem::Specification.new('picoruby-time-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "CRuby's Time, exact below the nanosecond and with time zone objects, in place of the Time of picoruby-time"

  %w[mruby-rational mruby-string-ext mruby-numeric-ext picoruby-time].each { |name| spec.add_dependency name }
  spec.rbfiles = ["#{dir}/mrblib/time.rb"]
end
