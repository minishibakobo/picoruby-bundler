# picoruby-bundler

A Bundler plugin that runs your Ruby scripts and apps, which run on CRuby, on PicoRuby with the same gems.

## Requirements

- CRuby 3.4 or later
- git, a C compiler and OpenSSL, to build PicoRuby

## Installing the plugin

Add these lines after the `source` line of your app's `Gemfile`, then run `bundle install` on CRuby.

```ruby
plugin "bundler-picoruby", git: "https://github.com/bash0C7/picoruby-bundler"
```

The mrbgems of this repository make PicoRuby's core classes and standard library behave as CRuby's and give gems their C extensions. Build PicoRuby again after an update of the plugin.

## Building PicoRuby

Run this in your app on CRuby:

```
bundle picoruby build
```

It clones PicoRuby (https://github.com/picoruby/picoruby) at the revision picoruby-bundler is tested with into `.bundle/picoruby/src` of your app, builds it with [examples/build_config/host-bundler.rb](examples/build_config/host-bundler.rb), and prints the path of the binary. Running it again builds only what changed. With [ccache](https://ccache.dev) installed, a build from the start takes about half a minute after the first one, also in another app. If OpenSSL is not on the compiler's default search path, run it with `CFLAGS=-I<openssl>/include LDFLAGS=-L<openssl>/lib`.

### A Ruby of PicoRuby

```
bundle picoruby install <directory>
```

This builds PicoRuby and puts a whole Ruby into `<directory>`: `ruby`, `gem` and `bundle` in `bin`, and the Ruby files of the standard library, RubyGems and Bundler of the CRuby it runs on. RubyGems and Bundler are those of CRuby, unchanged. From then on an app needs no CRuby:

```
export PATH="<directory>/bin:$PATH"
bundle install
bin/rails server
```

rbenv takes it as a version when `<directory>` is one of its own, and switches to it by `.ruby-version` like to any other:

```
bundle picoruby install "$(rbenv root)/versions/picoruby-4.1.0-gems"
rbenv local picoruby-4.1.0-gems
```

Its gems are apart from those of CRuby. It compiles no C extension: a gem whose extension is built into PicoRuby runs with that, and `gem install` warns of another. After an update of the plugin run the command again. It replaces the files it made and keeps the installed gems. Building PicoRuby still takes CRuby.


### Using a PicoRuby of your own

To use another build, write a build config for PicoRuby and build with it, where `<picoruby>` is a checkout of PicoRuby:

```
rake -C <picoruby> MRUBY_CONFIG=<your build config>
```

Put the resulting `<picoruby>/bin/picoruby` on `PATH`, or set the environment variable `PICORUBY` to its path.

The build config needs the following.

- Start from PicoRuby's `build_config/default.rb`. It has what picoruby-bundler uses and defines `MRB_USE_REFINEMENTS`, so that `Module#refine` and `using` exist as in CRuby.
- Leave out each built-in gem that has the same name as a CRuby library your app needs and that the build initializes at boot. On PicoRuby, `require "<name>"` takes such a gem without looking at your gems. A built-in gem the build initializes on require (`lazy_init`), as `default.rb` does `picoruby-logger`, `picoruby-drb`, `picoruby-uri` and `picoruby-net-http`, is taken only when no file of that name is on `$LOAD_PATH`. A built-in gem `picoruby-<name>` or `mruby-<name>` is required as `<name>`, unless its `mrbgem.rake` sets another `require_name`, and also as each name in its `require_features`; `mruby-task-thread` and `mruby-task-monitor` are also required as `thread` and `monitor`. Leaving out a gem also leaves out the gems only it depends on; a gem that another gem of the build depends on stays in, so leave out that gem too.
- Add the gemboxes of [mrbgems](mrbgems) that your app needs, as `gembox "<path to mrbgems>/cruby-core"`: `cruby-core` has the mrbgems for the language and core classes, `cruby-posix` those for CRuby's libraries on a POSIX system, `rails` the C extensions of the gems that Rails apps use, and `gems` those of other gems. Without `rails`, the build needs neither nokogiri nor herb.
- Define `MRB_USE_ALL_SYMBOLS`, so that `Symbol.all_symbols` exists as in CRuby.

[examples/build_config/host-bundler.rb](examples/build_config/host-bundler.rb) is a build config that loads `default.rb` and defines `MRB_USE_ALL_SYMBOLS`. It leaves out `picoruby-logger`, and the built-in gems that `default.rb` initializes at boot under the names of CRuby libraries that picoruby-bundler and picoruby-polyfill provide: `picoruby-rubygems`, `picoruby-rbconfig`, `picoruby-date`, `picoruby-strscan`, `picoruby-yaml`, `picoruby-json`, `picoruby-sqlite3`, `picoruby-marshal` and `mruby-io-stat`, and `picoruby-prism`, which defines `Prism`. It also leaves out `picoruby-bin-picoirb`, `picoruby-dfu` and `picoruby-rapicco`, which depend on them, and `picoruby-shell` and `picoruby-bin-r2p2`, the shell of R2P2. It replaces `picoruby-regexp` with mruby's `mruby-regexp`, and leaves out `picoruby-regexp-ext` and `picoruby-string-grapheme`, which depend on `picoruby-regexp`. It leaves out `picoruby-net-ntp`, `picoruby-net-websocket`, `picoruby-net-mqtt`, `picoruby-net-http` and `picoruby-drb`, and with them `picoruby-socket`, and adds mruby's `mruby-socket`, whose `BasicSocket`, `IPSocket`, `TCPSocket`, `UDPSocket`, `TCPServer` and `Socket` are subclasses of `IO` as in CRuby. `require "logger"`, `require "uri"` and `require "drb"` load CRuby's `logger`, `uri` and `drb`. picoruby-polyfill adds the `Regexp` and `MatchData` methods and `\X` that `mruby-regexp` lacks. It also adds the mrbgem [mrbgems/picoruby-prism-native](mrbgems/picoruby-prism-native), which defines `PrismNative`. `require "prism"` gives the Prism built into PicoRuby, as described below. A PicoRuby of your own with another version of it, `PRISM_VERSION` in `<picoruby>/mrbgems/mruby-compiler/vendor/prism/include/prism/version.h`, needs that version pinned in the `Gemfile`, as `gem "prism", "<version>"`. It also adds the mrbgem [mrbgems/picoruby-posix-native](mrbgems/picoruby-posix-native), which defines `PosixNative`, through which picoruby-polyfill gives PicoRuby `File::Stat`, the platform's values of `File::Constants`, `IO::SEEK_DATA` and `IO::SEEK_HOLE`, `io/nonblock`, the `pgroup:` option of `spawn`, `sleep` in the child of `fork` and `exec` of a program that runs longer than the scheduler tick. [mrbgems/picoruby-scale](mrbgems/picoruby-scale) keeps `require`, `Class#subclasses` and the GC fast in a program of the size of a Rails app. [mrbgems/picoruby-core-gaps](mrbgems/picoruby-core-gaps) brings `**nil`, `Array#+`, `Array#-` and `Array#grep` to CRuby's behavior. [mrbgems/picoruby-encoding-iconv](mrbgems/picoruby-encoding-iconv) gives `String` the encodings that `iconv` of the C library knows, such as Shift_JIS, ISO-2022-JP and UTF-16. [mrbgems/picoruby-openssl-ssl](mrbgems/picoruby-openssl-ssl) adds a TLS 1.2 client, `OpenSSL::SSL::SSLSocket`, with which Net::HTTP reads `https` URLs. [mrbgems/picoruby-frame-native](mrbgems/picoruby-frame-native) defines `FrameNative`, with which picoruby-polyfill runs the bindex gem, so that the development error pages of Rails and their console work, and gives backtraces the labels of CRuby. [mrbgems/picoruby-herb-native](mrbgems/picoruby-herb-native), [mrbgems/picoruby-nokogiri-native](mrbgems/picoruby-nokogiri-native), [mrbgems/picoruby-fiddle-native](mrbgems/picoruby-fiddle-native), [mrbgems/picoruby-racc-native](mrbgems/picoruby-racc-native), [mrbgems/picoruby-bcrypt-native](mrbgems/picoruby-bcrypt-native), [mrbgems/picoruby-psych-native](mrbgems/picoruby-psych-native), [mrbgems/picoruby-ruby-ll-native](mrbgems/picoruby-ruby-ll-native), [mrbgems/picoruby-oga-native](mrbgems/picoruby-oga-native), [mrbgems/picoruby-date-native](mrbgems/picoruby-date-native), [mrbgems/picoruby-syslog-native](mrbgems/picoruby-syslog-native), [mrbgems/picoruby-sqlite3-native](mrbgems/picoruby-sqlite3-native), [mrbgems/picoruby-json-native](mrbgems/picoruby-json-native), [mrbgems/picoruby-msgpack-native](mrbgems/picoruby-msgpack-native), [mrbgems/picoruby-ox-native](mrbgems/picoruby-ox-native), [mrbgems/picoruby-redcarpet-native](mrbgems/picoruby-redcarpet-native) and [mrbgems/picoruby-redcloth-native](mrbgems/picoruby-redcloth-native) have the C extensions of herb, nokogiri, fiddle, racc, bcrypt, psych, ruby-ll, oga, date, syslog, sqlite3, json, msgpack, ox, redcarpet and RedCloth, on the part of CRuby's C API that [mrbgems/picoruby-cruby-api](mrbgems/picoruby-cruby-api) implements. The build of nokogiri compiles the libxml2 and libxslt in the nokogiri gem and needs `tar`, `xz`, `patch` and `make`. The build of fiddle needs libffi and its headers (`libffi-dev` on Debian and Ubuntu), and leaves fiddle out without them.

## Usage

```
bundle picoruby exec <command> [args]
```

`<command>` can be a file path, a gem's command name, or a command name on `PATH`. A Ruby script runs on PicoRuby. Any other command runs as it is, and `ruby` in it starts PicoRuby, as `bundle picoruby exec ruby test.rb` does, and `bundle exec <command>` in it runs `<command>` as `bundle picoruby exec <command>` does.

A program on PicoRuby gets its bundle as on CRuby: `bundler/setup` takes `BUNDLE_GEMFILE`, else the nearest `Gemfile` from the current directory upward. That `Gemfile` does not need the plugin line, so `bundle picoruby exec rails new <app>` can install and set up the new app. To run `bundle picoruby exec` in an app from its own directory, its `Gemfile` needs the lines from "Installing the plugin".

`require "prism"` and `require "ripper"` use the parser in PicoRuby, Prism 2.1.0, whichever version of the [prism](https://rubygems.org/gems/prism) gem your bundle has. `bundle install` puts the Ruby files of 2.1.0 in `.bundle/picoruby`. So the prism gem needs no pin, but what a later version added is not there, and `bundle picoruby doctor` names the gems of the bundle that ask for a later one.

Rails 8.2 renders ERB with the [herb](https://rubygems.org/gems/herb) gem, which has a C extension. The PicoRuby of `bundle picoruby build` has the extension of herb 0.11.3 built in, and an app with another version of herb gets a `LoadError` that names both versions. Pin it in the `Gemfile` with `gem "herb", "0.11.3"`, or set `config.action_view.erb_implementation = :erubi` in `config/application.rb`.

Rails cleans HTML and makes its development error pages with [nokogiri](https://rubygems.org/gems/nokogiri), which has a C extension too. The PicoRuby of `bundle picoruby build` has the extension of nokogiri 1.19.8 built in, which runs with every 1.19.x.

[fiddle](https://rubygems.org/gems/fiddle) calls C functions of shared libraries. The extension of 1.1.9 is built in.

If something does not run, `bundle picoruby doctor` tells you whether everything needed to run on PicoRuby is in place.

Gems with C extensions run only when PicoRuby is built with the extension: bcrypt, date, ffi, fiddle, herb, json, msgpack, nokogiri, oga, ox, psych, racc, redcarpet, RedCloth, ruby-ll, sqlite3 and syslog. An extension runs with every version of its gem that has the same major and minor number, and with 0.x only the version that is built in. For another version `require` raises a `LoadError` that names both; pin the gem in the `Gemfile` then, as with `gem "msgpack", "~> 1.8.0"`.

What still differs from CRuby is listed under [Known limitations](https://github.com/bash0C7/picoruby-polyfill#known-limitations) in the README of picoruby-polyfill.

## Examples

| App | What the app needs | Start |
| --- | --- | --- |
| Script | Nothing | `bundle picoruby exec hello.rb` |
| Rack app (Sinatra and others) | `gem "rackup"` in the `Gemfile` | `bundle picoruby exec rackup config.ru` |
| Rails | Nothing | `bundle picoruby exec bin/rails server` |

To create a new Rails app, run `rails new <app> -m <picoruby-bundler>/examples/rails/template.rb`, then `bundle picoruby build` in the app. The app's `Gemfile` has the lines from "Installing the plugin", and `bin/rails server` starts the server on PicoRuby through `bundle picoruby exec`.

[examples/rubicure](examples/rubicure) is a script that uses the [rubicure](https://github.com/sue445/rubicure) gem. Run `bundle install` and `bundle picoruby build` in it, then `bundle picoruby exec ruby precure.rb`.

## Environment variables

| Name | Meaning |
| --- | --- |
| `PICORUBY` | Path of the PicoRuby binary to use, also the one that `bundle picoruby install` copies. Defaults to the binary `bundle picoruby build` made, then to `picoruby` on `PATH` |
| `PICORUBY_HEAP_SIZE` | PicoRuby's heap size in KB. Defaults to `131072`. A PicoRuby on the libc allocator, as `bundle picoruby build` makes it, ignores it |

## License

MIT (`LICENSE`), except for `picoruby/lib/rubygems/specification.rb`, which is derived from `lib/rubygems/specification.rb` of [RubyGems](https://github.com/ruby/rubygems) and is under RubyGems' MIT license (`LICENSE.rubygems`).
