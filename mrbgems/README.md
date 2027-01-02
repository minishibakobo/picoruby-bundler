# Ruby standard features that PicoRuby has not

mrbgems for an unmodified PicoRuby. None of them knows a RubyGem or picoruby-bundler.

| mrbgem | what it adds | where that comes from |
| --- | --- | --- |
| picoruby-regexp-property | every `\p{...}` of CRuby | the table in CRuby's source, unchanged |
| picoruby-core-ruby | core methods that CRuby writes in Ruby | `tools/take.rb` copies them from CRuby's source |
| picoruby-encoding-iconv | the names of CRuby's encodings, `String#encode` | `tools/take.rb` for the names, iconv for the conversion, the rest by hand |
| picoruby-psych | what `psych.so` gives | by hand over libyaml |

`psych` and the other libraries in Ruby are CRuby's own files. `RUBYLIB` has the directory that holds them.

```console
MRUBY_CONFIG=<here>/host.rb rake          # in the directory of PicoRuby
RUBYLIB=<CRuby>/lib/ruby/4.1.0 build/host/bin/picoruby program.rb
```

With `FILL_TEST=1` the build also has picotest, and `test.rb` runs the tests.

A String of PicoRuby is UTF-8 or binary. What `encode` makes in another encoding is a binary String of the right bytes.
