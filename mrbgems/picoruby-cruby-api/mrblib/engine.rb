# Programs see RUBY_ENGINE as "ruby" once picoruby-bundler has started them. The methods of PicoRuby that choose by it keep their own.
module Kernel
  RUBY_ENGINE = ::RUBY_ENGINE
end

module Signal
  RUBY_ENGINE = ::RUBY_ENGINE
end
