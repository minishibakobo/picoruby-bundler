# picoruby-bundler

Runs Ruby scripts and apps written for CRuby, Rails included, on [PicoRuby](https://github.com/picoruby/picoruby) with the same RubyGem packages. It is a Bundler plugin, and mrbgems that go into PicoRuby. A RubyGem is a package of CRuby, which `gem` and `bundle` install. An mrbgem is a part of PicoRuby, which is compiled into its binary.

**At present neither Rails nor `bundle install` runs on PicoRuby.** `gem` and `bundle` stop with a `NameError` for what PicoRuby's core lacks. PicoRuby builds, and `ruby` runs a script that needs no RubyGem package. The rest of this document says how it is meant to be used.

There are two ways to use it. Both run RubyGems and Bundler of CRuby unchanged on PicoRuby.

| | `bundle picoruby install` | `bundle picoruby exec` |
| --- | --- | --- |
| What it is | A directory with `ruby`, `gem` and `bundle` of PicoRuby, which rbenv can switch to | One command run on PicoRuby in an app of CRuby |
| Where it is | Where you say | `.bundle/picoruby/ruby` of the app |
| Good for | Using PicoRuby for everything in an app | Trying an app on PicoRuby and comparing it with CRuby |

In both, the RubyGem packages of PicoRuby are apart from those of CRuby, also with `BUNDLE_PATH`, and CRuby builds PicoRuby and the C extensions.

## Requirements

- CRuby 4.1.0 or later
- git, a C compiler and make
- What the C extensions of the RubyGem packages need on CRuby, such as OpenSSL for openssl and libffi for fiddle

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

This builds PicoRuby and puts it into the directory together with the Ruby files of the standard library, RubyGems and Bundler of the CRuby it runs on. In the app, switch to it and go on as usual:

```bash
rbenv local picoruby-4.1.0-gems
bundle install
bin/rails server
```

Without rbenv, take any directory and put its `bin` in front of `PATH`.

The C extension of a RubyGem is built there by the CRuby that made the directory, so that one has to stay.

### One command on PicoRuby

```bash
bundle picoruby build
bundle picoruby exec bin/rails server
```

`build` puts PicoRuby into `.bundle/picoruby/src` of the app, makes `.bundle/picoruby/ruby` of it and prints the path of the binary. Running it again builds only what changed.

`exec` is `bundle exec` with the `ruby`, `gem` and `bundle` of that directory in front of `PATH`. The first one, and one after a change of the bundle, runs `bundle install` there. A file that is not executable is run as a Ruby script.

| App | What it needs | Start |
| --- | --- | --- |
| Script | Nothing | `bundle picoruby exec hello.rb` |
| Rack app (Sinatra and others) | `gem "rackup"` in the `Gemfile` | `bundle picoruby exec rackup config.ru` |
| Rails | Nothing | `bundle picoruby exec bin/rails server` |

### After an update of the plugin

Run `bundle picoruby install <directory>` or `bundle picoruby build` again. `install` replaces the files it made and keeps the installed RubyGem packages.

## RubyGem packages with C extensions

The `extconf.rb` of the RubyGem builds its extension when it is installed, with nothing here written for any of them. The results stay in `~/.cache/picoruby-bundler/extensions`, in a directory for each version of the C API, and other apps use them too. `<name>.log` next to them has the output of the build. An extension needs what it needs on CRuby: a C compiler and the libraries that its `extconf.rb` looks for.

A RubyGem that comes compiled for CRuby does not run on PicoRuby, so the one of the `ruby` platform is taken. For this, the `bundle` of PicoRuby sets `BUNDLE_FORCE_RUBY_PLATFORM` to `true` unless it is set.

An extension that calls a function PicoRuby does not have is built, and the call raises `NotImplementedError` with its name. `have_func` in `extconf.rb` answers no for it.

## RubyGem packages compiled by spinel

A RubyGem of the `:spinel` group runs as native code instead of on the VM. [spinel](https://github.com/matz/spinel) compiles it, with its C extension, and `bundle picoruby build` puts it into the PicoRuby of the app through [spinel-mrbgem](https://github.com/minishibakobo/spinel-mrbgem).

```ruby
gem "bcrypt", group: [:default, :spinel]
```

```bash
SPINEL=/path/to/spinel/spinel bundle picoruby build
bundle picoruby exec app.rb
```

- `SPINEL`, or `spinel` on `PATH`, is a built spinel at the commit in `spinel.pin` of spinel-mrbgem. Only an app with a `:spinel` group needs it.
- The program does not change. `require` and `Bundler.require` load the RubyGem as before, and CRuby reads the same `Gemfile`. Its dependencies and every other RubyGem stay on the VM.
- A RubyGem that spinel cannot compile, or whose methods for a class such as `Object` would be missing, stops the build with the reason. Take it out of the group to run it on the VM.
- After a change of the group, or of the version of a RubyGem in it, `exec` asks for `bundle picoruby build`, and `doctor` has an `NG` line.
- `bundle picoruby install` does not read the group.

| Fits | Does not fit |
| --- | --- |
| Computation in the RubyGem's own code: hashing, parsing, encoding | A RubyGem that calls back into the app's classes, or takes the app's own objects |
| Arguments and results that are numbers, strings, symbols, arrays, hashes or objects of the RubyGem | A RubyGem whose constants the app reads: only its classes and modules are there |
| Classes that the app calls | Classes that the app derives from |
| A RubyGem that changes only the builtin classes that hold values, such as `String` | A RubyGem that adds methods to `Object` or `Kernel`, or defines methods at run time |

## When something does not run

`bundle picoruby doctor` tells whether everything that `exec` needs is in place, and compares the functions that the C extension of each RubyGem in the bundle calls with those that PicoRuby has. It does not check Ruby code: where PicoRuby behaves differently from CRuby, a program can raise an error or give another result without one. Compare its result with that on CRuby.

| Line | Meaning |
| --- | --- |
| `ok ... calls only functions that PicoRuby has` | No function is missing. The Ruby code of the RubyGem is not checked |
| `?? ... may call functions that PicoRuby lacks: ...` | The extension names these functions. Only a program that gets to such a call has the `NotImplementedError`, so the RubyGem may work |

A `??` line leaves the exit status as it is. An `NG` line makes it 1.

## Environment variables

| Name | Meaning |
| --- | --- |
| `PICORUBY` | Path of the PicoRuby binary that `exec` runs and `install` copies. Defaults to the one `bundle picoruby build` made, then to `picoruby` on `PATH`. For a binary of your own, see [Using a PicoRuby of your own](DEVELOPMENT.md#using-a-picoruby-of-your-own) |
| `SPINEL` | Path of the spinel that compiles the RubyGem packages of the `:spinel` group. Defaults to `spinel` on `PATH` |
| `SPINEL_MRBGEM` | A checkout of spinel-mrbgem to use instead of the one that `bundle picoruby build` downloads |

## License

MIT (`LICENSE`)

