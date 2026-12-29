# picoruby-bundler

Runs Ruby scripts and apps written for CRuby, Rails included, on [PicoRuby](https://github.com/picoruby/picoruby) with the same gems. It is a Bundler plugin, and the mrbgems that bring PicoRuby close to CRuby.

There are two ways to use it.

| | `bundle picoruby install` | `bundle picoruby exec` |
| --- | --- | --- |
| What it is | A directory with `ruby`, `gem` and `bundle` of PicoRuby, which rbenv can switch to | One command run on PicoRuby in an app of CRuby |
| CRuby is needed | To build PicoRuby | Always: it installs the gems and answers for Bundler |
| Gems | Its own, installed by itself | Those of CRuby |
| Good for | Using PicoRuby for everything in an app | Trying an app on PicoRuby and comparing it with CRuby |

## Requirements

- CRuby 4.1.0 or later
- git, a C compiler, make, tar, xz, patch and OpenSSL, to build PicoRuby
- libffi with its headers (`libffi-dev` on Debian and Ubuntu) for the fiddle gem, which is left out without it

If OpenSSL is not on the compiler's default search path, build with `CFLAGS=-I<openssl>/include LDFLAGS=-L<openssl>/lib`. With [ccache](https://ccache.dev) installed, a build from the start takes about half a minute after the first one, also in another app.

## Getting started

Add the plugin after the `source` line of the app's `Gemfile` and run `bundle install` on CRuby.

```ruby
plugin "bundler-picoruby", git: "https://github.com/bash0C7/picoruby-bundler"
```

### PicoRuby as the Ruby of an app

```bash
bundle picoruby install "$(rbenv root)/versions/picoruby-4.1.0-gems"
```

This builds PicoRuby and puts it into the directory together with the Ruby files of the standard library, RubyGems and Bundler of the CRuby it runs on. RubyGems and Bundler are unchanged. In the app, switch to it and go on as usual:

```bash
rbenv local picoruby-4.1.0-gems
bundle install
bin/rails server
```

Without rbenv, take any directory and put its `bin` in front of `PATH`.

Its gems are apart from those of CRuby. The C extension of a gem is built there by the CRuby that made the directory, so that one has to stay.

### One command on PicoRuby

```bash
bundle picoruby build
bundle picoruby exec bin/rails server
```

`build` puts PicoRuby into `.bundle/picoruby/src` of the app and prints the path of the binary. Running it again builds only what changed.

`exec` takes a file, the name of a gem's command, or a command on `PATH`. A Ruby script runs on PicoRuby. Any other command runs as it is, and `ruby` and `bundle exec` in it start PicoRuby.

| App | What it needs | Start |
| --- | --- | --- |
| Script | Nothing | `bundle picoruby exec hello.rb` |
| Rack app (Sinatra and others) | `gem "rackup"` in the `Gemfile` | `bundle picoruby exec rackup config.ru` |
| Rails | Nothing | `bundle picoruby exec bin/rails server` |

A program started there finds its bundle as on CRuby: `BUNDLE_GEMFILE`, else the nearest `Gemfile` upward. That `Gemfile` does not need the plugin line, so `bundle picoruby exec rails new <app>` works. `rails new <app> -m <picoruby-bundler>/examples/rails/template.rb` makes an app whose `bin/rails server` starts on PicoRuby by itself. [examples/rubicure](examples/rubicure) is a script with a gem.

### After an update of the plugin

Run `bundle picoruby install <directory>` or `bundle picoruby build` again. `install` replaces the files it made and keeps the installed gems.

## Gems with C extensions

The gem's own `extconf.rb` builds its extension, with nothing here written for any gem. `bundle install` builds those of the bundle, and `bundle picoruby exec` and `bundle picoruby` build at their start what is still missing. The results stay in `~/.cache/picoruby-bundler/extensions`, in a directory for each version of the C API, and other apps use them too. `<gem>.log` next to them has the output of the build. An extension needs what it needs on CRuby: a C compiler and the libraries that its `extconf.rb` looks for. A gem that comes compiled for CRuby is built from the gem of the `ruby` platform.

- An extension that calls a function PicoRuby does not have is built, and the call raises `NotImplementedError` with its name. `have_func` in `extconf.rb` answers no for it.
- strscan does not build, since it reads inside CRuby's regular expressions. PicoRuby has its own `StringScanner`.
- `ripper` needs the [prism](https://rubygems.org/gems/prism) gem in the bundle.

## When something does not run

- `bundle picoruby doctor` tells whether everything that `exec` needs is in place, and compares the functions that the C extension of each gem in the bundle calls with those that PicoRuby has.

  | Line | Meaning |
  | --- | --- |
  | `ok ... calls only functions that PicoRuby has` | No function is missing. The gem can still meet a limit of PicoRuby itself, such as `Fiber.yield` in a block that a C function calls |
  | `ok ... is not used` | PicoRuby has the features of the gem built in |
  | `?? ... may call functions that PicoRuby lacks: ...` | The extension names these functions. Only a program that gets to such a call has the `NotImplementedError`, so the gem may work |
  | `?? ... is not checked` | The extension is not built yet. Run `bundle install` |

  A `??` line leaves the exit status as it is. An `NG` line makes it 1.
- The next section lists what differs from CRuby.

## Known limitations

The linked issues have the causes.

| On PicoRuby | Issue |
| --- | --- |
| `length`, `[]`, `each_char` and regular expressions work on the bytes of a `String` that is in neither UTF-8 nor US-ASCII, such as one in Shift_JIS. Convert it to UTF-8 first, as `File.read(path, encoding: "Shift_JIS:UTF-8")` and `CSV.read(path, encoding: "Shift_JIS:UTF-8")` do | [#16](https://github.com/bash0C7/picoruby-bundler/issues/16) |
| `to_enum` without a size block for a method of a core class, as in `[1].to_enum(:each)`, has a `size`, which is `nil` on CRuby | [#18](https://github.com/bash0C7/picoruby-bundler/issues/18) |
| A seed of `Random` or `srand` gives another sequence of numbers than on CRuby, the same on each run | [#19](https://github.com/bash0C7/picoruby-bundler/issues/19) |
| The message of a system call error does not name the C function (`@ rb_sysopen`) | [#19](https://github.com/bash0C7/picoruby-bundler/issues/19) |
| `Ractor` is not defined | [#13](https://github.com/bash0C7/picoruby-bundler/issues/13) |
| `TracePoint` is not defined, so power_assert does not load | [#11](https://github.com/bash0C7/picoruby-bundler/issues/11) |
| Two threads that both wait inside a block that a C function calls, such as that of `Hash.new` or `Array.new(n)`, and each need the other to go on, get a `ThreadError` | [#21](https://github.com/bash0C7/picoruby-bundler/issues/21) |
| A string literal of more than 65,535 bytes is an error, also one that ERB makes of a long text, so RuboCop does not start | [#22](https://github.com/bash0C7/picoruby-bundler/issues/22) |
| The debug gem does not load | [#12](https://github.com/bash0C7/picoruby-bundler/issues/12) |
| An encoding comment in a source file has no effect, and `Coverage` measures nothing | [#20](https://github.com/bash0C7/picoruby-bundler/issues/20) |
| `IO::Buffer` is not defined | [#15](https://github.com/bash0C7/picoruby-bundler/issues/15) |
| `Thread`, `StringIO`, `Pathname`, `bigdecimal`, `digest`, `etc`, `openssl` and `zlib` are PicoRuby's built-in ones and lack parts of CRuby's: `openssl` has digests, HMAC, PBKDF2 and AES in CBC and GCM and a TLS 1.2 client, but no TLS server, client certificates or public keys | [#17](https://github.com/bash0C7/picoruby-bundler/issues/17) |
| A few messages of errors differ, such as that of a path with a null byte | [#14](https://github.com/bash0C7/picoruby-bundler/issues/14) |
| Most of the methods and arguments that CRuby 4.1.0 added to the core classes, such as `Integer#bit_count` and `Array#index(value, offset:)`, are missing | [#26](https://github.com/bash0C7/picoruby-bundler/issues/26) |
| `Prism.parse_stream` and `Prism::StringQuery` are not defined | The README of `picoruby-prism` in PicoRuby |
| ffi cannot run a callback on a thread that a C library started, and ends the process with a message | |

## Environment variables

| Name | Meaning |
| --- | --- |
| `PICORUBY` | Path of the PicoRuby binary that `exec` runs and `install` copies. Defaults to the one `bundle picoruby build` made, then to `picoruby` on `PATH`. For a binary of your own, see [Using a PicoRuby of your own](DEVELOPMENT.md#using-a-picoruby-of-your-own) |
| `PICORUBY_HEAP_SIZE` | PicoRuby's heap size in KB, for a PicoRuby on its own allocator. The one built here uses the allocator of the C library and ignores it |

## License

MIT (`LICENSE`), except for `picoruby/lib/rubygems/specification.rb`, which is derived from `lib/rubygems/specification.rb` of [RubyGems](https://github.com/ruby/rubygems) and is under RubyGems' MIT license (`LICENSE.rubygems`).

