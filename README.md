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
- git, a C compiler and make
- What the C extensions of the gems need on CRuby, such as OpenSSL for openssl and libffi for fiddle

With [ccache](https://ccache.dev) installed, a build from the start takes about half a minute after the first one, also in another app.

## Getting started

Add the plugin after the `source` line of the app's `Gemfile` and run `bundle install` on CRuby.

```ruby
plugin "bundler-picoruby", git: "https://github.com/minishibakobo/picoruby-bundler"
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

## Gems compiled by spinel

A gem of the `:spinel` group runs as native code instead of on the VM. [spinel](https://github.com/matz/spinel) compiles it, with its C extension, and `bundle picoruby build` puts it into the PicoRuby of the app through [spinel-mrbgem](https://github.com/minishibakobo/spinel-mrbgem).

```ruby
gem "bcrypt", group: [:default, :spinel]
```

```bash
SPINEL=/path/to/spinel/spinel bundle picoruby build
bundle picoruby exec app.rb
```

- `SPINEL`, or `spinel` on `PATH`, is a built spinel at the commit in `spinel.pin` of spinel-mrbgem. Only an app with a `:spinel` group needs it.
- The program does not change. `require` and `Bundler.require` load the gem as before, and CRuby reads the same `Gemfile`. The gem's dependencies and every other gem stay on the VM.
- A gem that spinel cannot compile, or whose methods for a class such as `Object` would be missing, stops the build with the reason. Take it out of the group to run it on the VM.
- After a change of the group, or of the version of a gem in it, `exec` asks for `bundle picoruby build`, and `doctor` has an `NG` line.
- `bundle picoruby install` does not read the group.

| Fits | Does not fit |
| --- | --- |
| Computation in the gem's own code: hashing, parsing, encoding | A gem that calls back into the app's classes, or takes the app's own objects |
| Arguments and results that are numbers, strings, symbols, arrays, hashes or objects of the gem | A gem whose constants the app reads: only its classes and modules are there |
| Classes that the app calls | Classes that the app derives from |
| A gem that changes only the builtin classes that hold values, such as `String` | A gem that adds methods to `Object` or `Kernel`, or defines methods at run time |

## When something does not run

`bundle picoruby doctor` tells whether everything that `exec` needs is in place, and compares the functions that the C extension of each gem in the bundle calls with those that PicoRuby has.

| Line | Meaning |
| --- | --- |
| `ok ... calls only functions that PicoRuby has` | No function is missing. The gem can still meet a limit of PicoRuby itself, such as `Fiber.yield` in a block that a C function calls |
| `ok ... is not used` | PicoRuby has the features of the gem built in |
| `?? ... may call functions that PicoRuby lacks: ...` | The extension names these functions. Only a program that gets to such a call has the `NotImplementedError`, so the gem may work |
| `?? ... is not checked` | The extension is not built yet. Run `bundle install` |

A `??` line leaves the exit status as it is. An `NG` line makes it 1.

## Environment variables

| Name | Meaning |
| --- | --- |
| `PICORUBY` | Path of the PicoRuby binary that `exec` runs and `install` copies. Defaults to the one `bundle picoruby build` made, then to `picoruby` on `PATH`. For a binary of your own, see [Using a PicoRuby of your own](DEVELOPMENT.md#using-a-picoruby-of-your-own) |
| `SPINEL` | Path of the spinel that compiles the gems of the `:spinel` group. Defaults to `spinel` on `PATH` |
| `SPINEL_MRBGEM` | A checkout of spinel-mrbgem to use instead of the one that `bundle picoruby build` downloads |
| `PICORUBY_HEAP_SIZE` | PicoRuby's heap size in KB, for a PicoRuby on its own allocator. The one built here uses the allocator of the C library and ignores it |

## License

MIT (`LICENSE`), except for `picoruby/lib/rubygems/specification.rb`, which is derived from `lib/rubygems/specification.rb` of [RubyGems](https://github.com/ruby/rubygems) and is under RubyGems' MIT license (`LICENSE.rubygems`).

