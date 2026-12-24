CRubyFeatures.register("psych.so") do
  unless Psych::VERSION.start_with?("5.") && (Psych::VERSION.split(".").map(&:to_i) <=> [5, 3, 1]) >= 0
    raise LoadError, "psych #{Psych::VERSION} does not work with this PicoRuby, which has the extension of psych #{PsychNative::VERSION} for psych 5.3.1 and later 5.x"
  end
  PsychNative.load
end
