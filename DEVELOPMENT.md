# Developing picoruby-bundler

Where each kind of difference goes, how to trace a difference, and the checks to run before a commit are in CLAUDE.md.

## Layout

This repository is the Bundler plugin gem `bundler-picoruby`. The gem ships `plugins.rb`, `lib/`, `picoruby/lib/`, `picoruby/bin/`, `examples/build_config/` and `mrbgems/`, as listed in `spec.files` of `bundler-picoruby.gemspec`.

| Part | Runs on | In the gem | Role |
| --- | --- | --- | --- |
| `plugins.rb`, `lib/bundler/picoruby.rb` | CRuby | Yes | Writes the files of `.bundle/picoruby` on every `bundle install`. Provides the `bundle picoruby` subcommands |
| `lib/bundler/picoruby/*.rb` | CRuby | Yes | The scripts that a program on PicoRuby starts on CRuby: `setup_bundle.rb` writes the files of one bundle, `ask_rubygems.rb` answers a call of RubyGems, `bundle.rb` runs Bundler with the `picoruby` subcommand in it |
| `picoruby/lib` | PicoRuby | Yes | `bundler/setup`, `rubygems` and `rbconfig` for PicoRuby, and the Rack handler `rackup/handler/picoruby`. File names match CRuby's feature names |
| `picoruby/bin/ruby.rb` | PicoRuby | Yes | The main program of `bin/ruby`. Applies the options that `bin/ruby` read (`-w`, `-W`, `-W0`, `-W1`, `-W2`, `-I`, `-r`, `-e`) and `RUBYOPT`, then runs the script |
| `picoruby/bin/bundle.rb` | PicoRuby | Yes | The script `Gem.bin_path("bundler", "bundle")` returns. Execs `.bundle/picoruby/bin/bundle` with its arguments |
| `examples/build_config/host-bundler.rb` | PicoRuby build | Yes | The build config of `bundle picoruby build`. Loads PicoRuby's `build_config/default.rb`, defines `MRB_USE_ALL_SYMBOLS`, removes the gems named below under the regular expression engine, the socket library and the built-in libraries, raises the limit of the call depth, and adds the four gemboxes below |
| `mrbgems/cruby-core.gembox` | PicoRuby build | Yes | The mrbgems for the language and core classes of CRuby, which need no operating system beyond a C library with `iconv`: `mruby-regexp`, `mruby-os-memsize`, `picoruby-time-native`, `picoruby-cruby-core`, `picoruby-strscan-mruby-regexp`, `picoruby-prism-native`, `picoruby-scale`, `picoruby-core-gaps`, `picoruby-encoding-iconv`, `picoruby-frame-native`, `picoruby-date-native`, `picoruby-json-native` and `picoruby-psych-native` |
| `mrbgems/cruby-posix.gembox` | PicoRuby build | Yes | The mrbgems for CRuby's libraries on a POSIX system: `picoruby-mbedtls`, `mruby-socket`, `hal-task-poll`, `picoruby-thread-inside-c`, `picoruby-posix-native`, `picoruby-openssl-ssl` and `picoruby-fiddle-native` |
| `mrbgems/rails.gembox` | PicoRuby build | Yes | The C extensions of the gems that Rails apps use: `picoruby-herb-native`, `picoruby-nokogiri-native`, `picoruby-racc-native`, `picoruby-bcrypt-native` and `picoruby-sqlite3-native` |
| `mrbgems/gems.gembox` | PicoRuby build | Yes | The C extensions of other gems: `picoruby-ruby-ll-native`, `picoruby-oga-native`, `picoruby-syslog-native`, `picoruby-msgpack-native`, `picoruby-ox-native`, `picoruby-redcarpet-native` and `picoruby-redcloth-native` |
| `mrbgems/picoruby-prism-native` | PicoRuby build | Yes | The mrbgem that defines `PrismNative`, `SyntaxError` with CRuby's message and `Ripper` |
| `mrbgems/picoruby-strscan-mruby-regexp` | PicoRuby build | Yes | The mrbgem that runs PicoRuby's `StringScanner` on `mruby-regexp` |
| `mrbgems/picoruby-ffi-native` | PicoRuby build | Yes | The mrbgem that builds the C extension of the ffi gem |
| `mrbgems/picoruby-gem-engines` | PicoRuby build | Yes | The mrbgem that has gems which ask for `RUBY_ENGINE` or expect `Ractor` take the code that runs on PicoRuby: concurrent-ruby, nio4r, thread_safe and sidekiq |
| `mrbgems/hal-task-poll` | PicoRuby build | Yes | The port of `mruby-task` whose scheduler waits for file descriptors, and `IOWatch`, by which `IO.select` names them |
| `mrbgems/picoruby-thread-inside-c` | PicoRuby build | Yes | The mrbgem with which a thread waits for another inside a block that a C function calls, and `require` for a file that another thread is loading |
| `mrbgems/picoruby-encoding-iconv` | PicoRuby build | Yes | The mrbgem that converts a `String` to and from the encodings of `iconv` |
| `mrbgems/picoruby-posix-native` | PicoRuby build | Yes | The mrbgem that defines `PosixNative` |
| `mrbgems/picoruby-scale` | PicoRuby build | Yes | The mrbgem that keeps `Class#subclasses`, the search of `require` and the GC fast in a program of the size of a Rails app |
| `mrbgems/picoruby-cruby-core` | PicoRuby build | Yes | The mrbgem that has, in Ruby, what the core classes of mruby and the built-in gems lack of CRuby's |
| `mrbgems/picoruby-time-native` | PicoRuby build | Yes | The mrbgem that defines `Time` |
| `mrbgems/picoruby-core-gaps` | PicoRuby build | Yes | The mrbgem that corrects the VM, the compiler and the C code of mruby's core where gems meet a difference |
| `mrbgems/picoruby-openssl-ssl` | PicoRuby build | Yes | The mrbgem that adds the TLS client of the openssl gem, `OpenSSL::SSL::SSLContext` and `SSLSocket`, and `OpenSSL::X509::Store` |
| `mrbgems/picoruby-frame-native` | PicoRuby build | Yes | The mrbgem that defines `FrameNative`, the bindings of the frames on the call stack, and gives the frames of a backtrace CRuby's labels |
| `mrbgems/picoruby-cruby-api` | PicoRuby build | Yes | The part of CRuby's C API that the C extensions below use, implemented on mruby |
| `mrbgems/picoruby-herb-native` | PicoRuby build | Yes | The mrbgem that defines `HerbNative`, the C extension of the herb gem on mruby |
| `mrbgems/picoruby-nokogiri-native` | PicoRuby build | Yes | The mrbgem that defines `NokogiriNative`, the C extension of the nokogiri gem on mruby, with its libxml2, libxslt and gumbo |
| `mrbgems/picoruby-fiddle-native` | PicoRuby build | Yes | The mrbgem that defines `FiddleNative`, the C extension of the fiddle gem on mruby, with the libffi of the machine |
| `mrbgems/picoruby-racc-native` | PicoRuby build | Yes | The mrbgem that defines `RaccNative`, the C extension of the racc gem on mruby |
| `mrbgems/picoruby-bcrypt-native` | PicoRuby build | Yes | The mrbgem that defines `BcryptNative`, the C extension of the bcrypt gem on mruby |
| `mrbgems/picoruby-psych-native` | PicoRuby build | Yes | The mrbgem that defines `PsychNative`, the C extension of the psych gem on mruby, with libyaml |
| `mrbgems/picoruby-ruby-ll-native` | PicoRuby build | Yes | The mrbgem that defines `RubyLLNative`, the C extension of the ruby-ll gem on mruby |
| `mrbgems/picoruby-oga-native` | PicoRuby build | Yes | The mrbgem that defines `OgaNative`, the C extension of the oga gem on mruby |
| `mrbgems/picoruby-date-native` | PicoRuby build | Yes | The mrbgem that defines `DateNative`, the C extension of the date gem on mruby |
| `mrbgems/picoruby-json-native` | PicoRuby build | Yes | The mrbgem that defines `JsonNative`, the C extensions of the json gem 2.18.0, 2.21.2 and 3.3.2 on mruby |
| `mrbgems/picoruby-syslog-native` | PicoRuby build | Yes | The mrbgem that defines `SyslogNative`, the C extension of the syslog gem on mruby |
| `mrbgems/picoruby-msgpack-native` | PicoRuby build | Yes | The mrbgem that defines `MsgpackNative`, the C extension of the msgpack gem on mruby |
| `mrbgems/picoruby-ox-native` | PicoRuby build | Yes | The mrbgem that defines `OxNative`, the C extension of the ox gem on mruby |
| `mrbgems/picoruby-redcarpet-native` | PicoRuby build | Yes | The mrbgem that defines `RedcarpetNative`, the C extension of the redcarpet gem on mruby |
| `mrbgems/picoruby-redcloth-native` | PicoRuby build | Yes | The mrbgem that defines `RedClothNative`, the C extension of the RedCloth gem on mruby |
| `mrbgems/picoruby-sqlite3-native` | PicoRuby build | Yes | The mrbgem that defines `Sqlite3Native`, the C extension of the sqlite3 gem on mruby, with the SQLite of `picoruby-sqlite3` |
| `examples/rails` | CRuby | No | An example Rails app template |
| `examples/rubicure` | CRuby and PicoRuby | No | An example script app that uses the rubicure gem |
| `test` | CRuby and PicoRuby | No | Runs the same code on CRuby and PicoRuby and compares the results |
| `tools` | CRuby | No | Development scripts |
| `upstream` | mruby | No | Fixes for mruby that are kept as patches and have not been proposed to it. [upstream/mruby/README.md](upstream/mruby/README.md) lists them |

### Files under `.bundle/picoruby`

| File | Depends on | Contents |
| --- | --- | --- |
| `boot.rb` | The plugin and the polyfill gems | Reads `boot.literals`, puts `LIBS` and then `prism-<version>/lib` of the running PicoRuby's Prism in front of `$LOAD_PATH` and CRuby's standard library directories (`STDLIB`) after it, and requires the `picoruby_require` feature in each gem's `metadata` and `rubygems` |
| `boot.literals` | The same | The constants of `PicorubyBundler`: `HOME` (this directory), `CRUBY`, the paths of the scripts above, `LIBS` and `STDLIB`. `LIBS` holds `picoruby/lib` in the plugin's installed directory, and, for each gem whose gemspec sets `picoruby_load_path` in `metadata`, that directory of the gem |
| `prism-<version>` | The plugin | `lib` of the prism gem at `PRISM_VERSION`, the version of the Prism in PicoRuby at `PICORUBY_REVISION` |
| `rbconfig.literals`, `rubygems.literals` | The CRuby that ran `bundle install` | `RbConfig`, the RubyGems paths and the default gems |
| `bin/ruby`, `bin/bundle` | The same | The commands that a process on PicoRuby finds as `ruby` and `bundle` |
| `bundles/<absolute path of a Gemfile>/bundle.literals`, `rubygems.literals` | One `Gemfile` and its `Gemfile.lock` | The bundle's load path, the gems `Bundler.require` requires, the environment variables Bundler sets, and the gem specs |

Nothing outside `bundles` names an app's gems. PicoRuby boots with `picoruby -r .bundle/picoruby/boot.rb <script>` and has no bundle until `bundler/setup` is required.

### Choosing the bundle

`picoruby/lib/bundler/setup.rb` calls `PicorubyBundler.setup` (`picoruby/lib/picoruby_bundler.rb`), which takes the `Gemfile` by CRuby's rule: `BUNDLE_GEMFILE`, else the nearest `gems.rb` or `Gemfile` from the current directory upward. When the `Gemfile`, its lock file or `.bundle/config` is newer than the files in `bundles/<Gemfile>`, or when the lock file or one of those files is missing, it runs `setup_bundle.rb` on CRuby. That script requires CRuby's `bundler/setup`, so an error of Bundler is printed and ends the program as on CRuby, and writes the files with the plugin's own `Bundler::Picoruby.write_bundle`, so the `Gemfile` needs no plugin line. `PicorubyBundler.setup` then puts the bundle's directories on `$LOAD_PATH`, its specs in `Gem.loaded_specs` and its variables in `ENV`, and a child process started through `RbConfig.ruby` picks the same bundle again.

`RUBYOPT` is read by `picoruby/bin/ruby.rb`, so the `-rbundler/setup` that Bundler puts there works as on CRuby. `bundle picoruby exec` sets the environment as `bundle exec` does and starts `bin/ruby`.

`ruby.rb` compiles the script with `Sandbox#compile` and runs it with `Sandbox#run_inline`, as `require` does, instead of leaving it to the `picoruby` binary. So an `alias` of a global variable works in the script too, `DATA` is there, an uncaught error is printed in CRuby's format after the `at_exit` blocks, a subclass of `SystemExit` ends the process with its status, and a script whose last value is an exception object ends with 0. A script given straight to `picoruby -r .bundle/picoruby/boot.rb` has none of these.

Without a bundle, `require` of a file that only an installed gem has, `Gem.try_activate`, `Gem.bin_path`, `Gem.activate_bin_path` and `Gem.activate_and_load_bin_path` ask RubyGems on CRuby through `ask_rubygems.rb`, which returns the value or the error and the specs it activated. In a bundle they answer from the bundle's specs.

Bundler itself runs on CRuby. `Gem.bin_path("bundler", "bundle")` returns `picoruby/bin/bundle.rb`, so `"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`, which `rails new` runs, reaches CRuby's Bundler, and `exec` in place of `install` runs the command on PicoRuby.

### Why the bundle is cached per Gemfile

These designs choose the bundle at run time.

| Design | Depends on | Code | Tests | Run time |
| --- | --- | --- | --- | --- |
| A. Read and resolve the `Gemfile` on PicoRuby | Bundler's DSL, lock file parser, sources and materialization, on PicoRuby, following each Bundler version | The largest: Bundler's own files and what they need of RubyGems | Every kind of source and platform needs a comparison with CRuby | One process, with all of Bundler loaded |
| B. Ask CRuby on every start | The public API of the installed Bundler | The smallest: `setup_bundle.rb` printing its result | Compare the child's output with CRuby's | CRuby's `bundler/setup` on every start: 0.26 s for an app `rails new` generates |
| C. Ask CRuby and keep the answer per `Gemfile` until a source file is newer | The same as B, and file times | B and the check of the file times | The same as B, and the stale and missing files | B on the first start, then 0.05 s |
| D. Have every `bundle install` write the files | A plugin line in each `Gemfile`, or a plugin installed for the user | No code at run time | Needs an install for each case | As C |

picoruby-bundler uses C. D does not work for an app whose `Gemfile` has no plugin line, which is what `rails new` generates. A duplicates Bundler. C differs from B in one method, `PicorubyBundler.read`, and `rails new` and the programs it runs start PicoRuby often enough for the difference to count.

A file time that goes backward, as when an older `Gemfile.lock` is restored with its time, is not noticed. `bundle install` on CRuby writes the files again.

### Building PicoRuby

`plugins.rb` takes the registration of an older version of the plugin away. Bundler registers a plugin under the directory of its version, and refuses the command `picoruby` when the same plugin comes from another directory.

`bundle picoruby build` builds PicoRuby in `.bundle/picoruby/src` of the app. It clones `PICORUBY_REPOSITORY` there with `--filter=blob:none` when the directory is not a git checkout, fetches when `PICORUBY_REVISION` is missing, checks out `PICORUBY_REVISION`, and initializes the submodules in `PICORUBY_SUBMODULES` and theirs with `--depth 1`: the ones the host build compiles (`picoruby-mruby/lib/mruby`, `mruby-compiler` with its Prism, `mruby-bin-mrbc` and `picoruby-machine/lib/estalloc`). It then runs `rake -m -j <processors> -C <source> MRUBY_CONFIG=examples/build_config/host-bundler.rb` with the CRuby that runs Bundler, outside the bundle's environment, so the binary is `<source>/build/host/bin/picoruby`. rake does not see every change that asks for a new object file: a define, or a header of another revision. So `<source>/build` holds the digest of `PICORUBY_REVISION`, the build configs, the gemboxes and the Ruby files at the top of each mrbgem in `build_rules.sha256`, and is removed when the digest differs. With `ccache` on `PATH` the compiler runs through it, and what is compiled again is only what differs. The sources of the gems and libraries are downloaded once into `~/.cache/picoruby-bundler`, or `$XDG_CACHE_HOME/picoruby-bundler`, and their SHA256 is checked on each use. `Bundler::Picoruby.binary`, which `bundle picoruby exec` and `bundle picoruby doctor` run, is the binary in `PICORUBY`, else that built binary when it exists, else `picoruby` on `PATH`.

| Build | Directory in `<source>` | Command |
| --- | --- | --- |
| release | `build` | `bundle picoruby build`, or `rake picoruby` here |
| profile | `build-profile` | `bundle picoruby build --profile`, or `rake picoruby:profile` here |
| clean | `build-clean` | `rake picoruby:verify` here, which builds from the start and checks that the release binary is the same byte for byte |

The profile build differs from the release build in the link only, which keeps the symbols. The machine code is the same, so what is measured on it holds for the release build. The same sources give the same binary in any directory.

`host-bundler.rb` compiles with `-O3`. `default.rb` takes `-Os` for microcontrollers, and caches of 256 methods and 64 constants, which a Rails app does not fit. `host-bundler.rb` raises them with `MRB_METHOD_CACHE_SIZE` and the like. `MRB_HIGH_PROFILE` of mruby has no effect, since PicoRuby defines `MRB_BASELINE_PROFILE`, which `mrbconf.h` reads first.

`Bundler::Picoruby` puts a directory of a gem in front of `$LOAD_PATH` when its `metadata` has `picoruby_load_path`, and requires its `picoruby_require`. No gem sets them now. They are for a stand-in that has to be tried before it has a place; the CLAUDE.md of picoruby-polyfill (https://github.com/bash0C7/picoruby-polyfill) says when.

`rbconfig` and `rubygems` in `picoruby/lib` read `rbconfig.literals` and `rubygems.literals`, which hold CRuby's `RbConfig`, the RubyGems paths and the default gems at `bundle install`. `bundler/setup` replaces the specs with those of the `rubygems.literals` of the bundle. Each line of these files is one Ruby literal (`Hash#inspect` of values made only of hashes, arrays, strings, integers, `true`, `false` and `nil`), and PicoRuby reads them with `eval`, one line at a time. `rbconfig.literals` is one line, the hash of `TOPDIR`, `DESTDIR`, `CONFIG` and `MAKEFILE_CONFIG`. `rubygems.literals` has the hash of `VERSION`, `dir`, `path`, `default_dir`, `ruby_version` (`Gem.ruby_version` as a String) and `constants` on its first line and one spec on each following line. The specs of a bundle are those Bundler resolved, followed by the default gems of CRuby that the bundle does not replace, in the order of `Gem::Specification.all` under `bundle exec`. Each spec holds the values of its readers as CRuby answers them. `rubygems` builds `Gem::Specification` from them with `Gem::Specification.from_record` (`picoruby/lib/rubygems/specification.rb`) and puts the specs of the bundle in `Gem.loaded_specs`. `Gem::Specification` has CRuby's constants, attributes and methods, so `Gem::Specification.new(name = nil, version = nil) { |s| ... }`, `Gem::Specification.load` and the setters work as on CRuby. A spec built from a record has no file list, test file list or certificate chain, so its `files`, `test_files`, `cert_chain` and `lib_files`, and the methods that read them, raise `NotImplementedError`. `Gem::Specification.find_by_path` and `find_inactive_by_path` search these specs with `contains_requirable_file?`, and `Gem.try_activate` activates the one that has the file and puts it in `Gem.loaded_specs`. It requires CRuby's `rubygems/deprecate`, `exceptions`, `target_rbconfig`, `basic_specification` and `stub_specification`, autoloads the other pure Ruby files that CRuby autoloads, and takes the data constants of `Gem` (`DEFAULT_HOST`, `RUBYGEMS_DIR` and others) from `rubygems.literals`. CRuby's `rubygems.rb`, `rubygems/specification.rb`, `rubygems/defaults.rb` and `rubygems/win_platform.rb` are entered in `$LOADED_FEATURES`, so a `require_relative` of them does not replace these definitions. In `rbconfig.literals`, `bindir`, `ruby_install_name`, `RUBY_INSTALL_NAME` and `EXEEXT` name `.bundle/picoruby/bin/ruby`, so `RbConfig.ruby` and `Gem.ruby` on PicoRuby start PicoRuby. `bin/ruby` reads CRuby's options `-I`, `-r`, `-w` and `-W` into the environment variables `PICORUBY_RUBY_INCLUDES`, `PICORUBY_RUBY_FEATURES` and `PICORUBY_RUBY_VERBOSE`, and runs `picoruby -r .bundle/picoruby/boot.rb -r <plugin>/picoruby/bin/ruby.rb` with the `-e` options, `--` and the script with its arguments, using the binary in `PICORUBY`, or, when `PICORUBY` is unset, the binary `bundle picoruby build` made when it exists, else `picoruby` on `PATH`. `ruby.rb` deletes those variables from `ENV`, applies them and `RUBYOPT`, and checks that the script exists, so the script runs as PicoRuby's main program. `bin/bundle` is a shell script for the `bundle` that a process on PicoRuby starts through `PATH` or `Gem.bin_path`. It runs Bundler's `bundle`, at `BUNDLE_BIN_PATH` when that is set, with the CRuby that ran `bundle install` (`RbConfig.ruby`), passing its arguments as they are, except that `exec` and `e` become `picoruby exec` through `lib/bundler/picoruby/bundle.rb`, which provides the subcommand without a plugin line, so `bundle exec <command>` is `bundle picoruby exec <command>`. `bundle picoruby exec` sets `PICORUBY` to the absolute path of the binary it runs, and puts `.bundle/picoruby/bin` in front of `PATH` before it finds the command. It runs a Ruby script with `bin/ruby`, and execs any other command as it is. A Ruby script is a file whose first line is a shebang naming `ruby`, or a file without a shebang whose first 256 bytes hold no NUL byte.

The regular expression engine of the build is `mruby-regexp`, the gem under `<picoruby>/mrbgems/picoruby-mruby/lib/mruby/mrbgems` that mruby ships, in place of `picoruby-regexp` (the Pike VM in `lib/regex_engine.c`). `host-bundler.rb` deletes `picoruby-regexp` from `gems`, deletes the gems of `default.rb` that depend on it (`picoruby-regexp-ext`, `picoruby-string-grapheme`, which depends on `picoruby-regexp-ext`, `picoruby-date`, `picoruby-strscan` and `picoruby-rubygems`), and adds `mruby-regexp` with `gemdir`. `picoruby-metaprog`, which also depends on `picoruby-regexp`, is in the build only on mruby/c. `require "regexp"` still loads: `picoruby-require` lists the name of each `mruby-<name>` gem of the build as `<name>` in `prebuilt_gems`. `mruby-regexp` has no `\X`, and `MatchData` lacks `byteoffset`, `deconstruct` and `deconstruct_keys`, which `picoruby-regexp` defines; picoruby-polyfill (`picoruby/lib/picoruby_polyfill/regexp.rb`) supplies them.

The socket library of the build is `mruby-socket`, from the same directory, in place of `picoruby-socket`. `picoruby-socket` makes `BasicSocket` a subclass of `Object` and `TCPSocket`, `UDPSocket` and `TCPServer` its direct subclasses, has no `IPSocket`, and a class cannot be reopened with another superclass, so CRuby's tree cannot be built on it in Ruby. `mruby-socket` builds CRuby's tree on `IO`. Only `picoruby-net-ntp`, `picoruby-net-websocket`, `picoruby-net-mqtt`, `picoruby-net-http` and `picoruby-drb` depend on `picoruby-socket`; `host-bundler.rb` deletes the five from `gems`, so `picoruby-socket` is not pulled in as a dependency, and adds `mruby-socket` with `gemdir`. `picoruby-socket` itself is not in `gems` when the build config runs, and `MRuby::Gem::List#delete` raises for it. In `default.rb`, `picoruby-mbedtls` comes into the build as a dependency of `picoruby-digest`, `picoruby-openssl` and `picoruby-net-websocket`, which `host-bundler.rb` deletes; picoruby-polyfill's `digest` and `openssl` require it, so `host-bundler.rb` adds it with `gem core:`.

`default.rb` initializes at boot built-in gems under the names of CRuby libraries that picoruby-bundler (`rubygems`, `rbconfig`) and the mrbgems here (`date`, `strscan` and `File::Stat`) provide, and `require` takes a gem initialized at boot without looking at `$LOAD_PATH`. `host-bundler.rb` deletes them: `picoruby-rubygems`, `picoruby-rbconfig`, `picoruby-date`, `picoruby-strscan` and `mruby-io-stat`, and `picoruby-yaml`, whose `YAML` takes the place of psych's and reads neither block scalars nor more than one document. `picoruby-date` and `picoruby-strscan` depend on `picoruby-regexp`, whose place `mruby-regexp` takes in this build. It deletes `picoruby-bin-picoirb`, which depends on `picoruby-rubygems` and `picoruby-rbconfig`, `picoruby-dfu` and `picoruby-rapicco`, which depend on `picoruby-yaml`, and `picoruby-shell` and `picoruby-bin-r2p2`, the shell of R2P2, which a program run through picoruby-bundler does not use. `default.rb` initializes `picoruby-logger`, `picoruby-drb`, `picoruby-uri` and `picoruby-net-http` on require (`lazy_init`) and defines `PICORB_REQUIRE_LOAD_PATH_FIRST`, so `require` loads a file of that name on `$LOAD_PATH` before it initializes the gem. `picoruby-uri` stays in the build, and `require "uri"` loads CRuby's `uri` from the standard library directory, which `setup.rb` puts on `$LOAD_PATH`. `host-bundler.rb` deletes `picoruby-logger`: CRuby's `logger` is a bundled gem, on `$LOAD_PATH` only when the lock has it, and without it `require "logger"` raises `LoadError` on PicoRuby as on CRuby.

`Prism` is PicoRuby's own `picoruby-prism`, which calls the parser inside `mruby-compiler` and reads its result with the Ruby files of the prism gem of the same version, from `$LOAD_PATH`. The format of the result changes with the version, so the files of the prism gem in the bundle, or of the one in CRuby's standard library, end with `Invalid serialization` when they are of another version. `bundle install` therefore unpacks `lib` of the prism gem at `PRISM_VERSION` into `.bundle/picoruby`, and `boot.rb` puts it before the gems. An update of `PICORUBY_REVISION` that brings another Prism also changes `PRISM_VERSION` and `PRISM_SHA256`. `require "ripper"` loads `ripper.rb` of `picoruby-prism-native`: `Ripper` is `Prism::Translation::Ripper` of that gem with what CRuby's `Ripper` has and the translation lacks.

`StringScanner` is PicoRuby's own `picoruby-strscan`. That gem depends on `picoruby-regexp`, whose `Regexp` this build does not have, so `picoruby-strscan-mruby-regexp` compiles its files and adds the methods it calls on a `Regexp` and a `String` of `picoruby-regexp`: `Regexp#__smatch` and `String#__binary?`. A gem of PicoRuby that lacks something is supplemented in this way, by an mrbgem that adds to it, and not replaced.

`CRubyFeatures` in `features.rb` of `picoruby-cruby-core` answers a `require` with a block instead of a file. Each mrbgem registers the features it stands for in `mrblib/extension.rb`, such as `CRubyFeatures.register("racc/cparse") { ... }` for the C extension of racc. The block runs at the first `require`. `CRubyFeatures.load_extension` raises `LoadError` when the gem has another version than its extension in the binary.

`PrismNative.parse_errors_format(source, options, format)` calls `pm_serialize_parse_errors_format` and returns `[level, buffer]`, from which `syntax_error.rb` makes the message of a `SyntaxError`. `options` is the String that `Prism.dump_options` of the gem builds. The Prism takes memory from `global_mrb` of `mruby-compiler`, so the function sets it to the calling `mrb_state` for the call and restores it afterwards.

`syntax_error.rb` makes `Sandbox#compile`, and so `require` and `load`, raise `SyntaxError` with CRuby's message for a file that does not parse, where PicoRuby raises `RuntimeError` ("compile failed").

`alias $new $old` compiles to a call of `Kernel#__alias_global_variable`, a correction of the compiler, which has no code for the node. `global_alias.c` of `picoruby-core-gaps` makes `$new` a virtual global variable of mruby, the kind `$~` is, whose getter and setter go to `$old`. Such a getter does not learn the name it is called for, so there is a fixed number of them, 128, and one more alias raises. An alias of `$&` and the like asks the `$~` of the method that reads it.

`PosixNative` has the POSIX functions that no built-in gem of the host build hands to Ruby. `picoruby-posix-native` depends on `mruby-io`, reads `struct mrb_io` and the `MRB_O_*` values from its `include/mruby/io.h`, and defines these module functions. Each raises the `SystemCallError` of `errno` when the call fails.

| Module function | Calls | Returns |
| --- | --- | --- |
| `stat(path)`, `lstat(path)`, `fstat(fd)` | `stat`, `lstat`, `fstat`, and on Linux `statx` with `STATX_BTIME` for the birth time | Array of `dev`, `ino`, `mode`, `nlink`, `uid`, `gid`, `rdev`, `size`, `blksize`, `blocks`, the seconds and nanoseconds of `atime`, `mtime`, `ctime` and the birth time (`nil` where neither `struct stat` nor `statx` gives one), and the `major` and `minor` of `dev` and `rdev` |
| `strerror(errno)` | `strerror` | String |
| `fcntl(fd, cmd, arg)` | `fcntl` | Integer |
| `lseek(fd, offset, whence)` | `lseek` | Integer offset |
| `read_pending(io)` | none: `buf->len` of the IO's `struct mrb_io` | Integer, the bytes the IO has read ahead |
| `setpgid(pid, pgid)`, `getpgid(pid)`, `getpgrp` | `setpgid`, `getpgid`, `getpgrp` | Integer |
| `getgroups` | `getgroups` | Array of Integer |
| `spawn(command, in, out, err, pgroup)` | `fork`, then in the child `setpgid(0, pgroup)` when `pgroup` is not `nil`, `dup2` of the three descriptors, closing the rest from 3, and `execl("/bin/sh", "sh", "-c", command)`, as `mrb_hal_io_spawn_process` of `mruby-io` does | Integer pid. A failed `setpgid` in the child reaches the parent through a close-on-exec pipe and is raised there |
| `stop_tick` | `getitimer` and `setitimer` of `ITIMER_REAL`: keeps the interval timer that drives the scheduler tick and stops it | `nil` |
| `resume_tick` | `setitimer` of `ITIMER_REAL` with the timer `stop_tick` kept, or the one the process had when it last forked | `nil` |
| `trap` | `sigaction`: has a signal caught for `Signal.trap` (`true`), ignored (a Symbol), dropped (`nil`) or left to the system (`false`). With a third argument `true` it leaves a signal that is not at the default of the system | whether it was set |

`PIPE` is dropped from the start, as CRuby does, so a write to a connection that the other side has closed raises `Errno::EPIPE`. The default of the system ends the process, and a program started from this one has that again.

`picoruby-machine` catches `SIGINT` only. `signal.rb` traps the others: the handler of a signal runs in a task of its own while the main task is suspended, as that of `SIGINT` does, so a wait for an IO or a `sleep` goes on after it. `HUP`, `QUIT`, `USR1`, `USR2` and `TERM` without a handler raise `SignalException` in the main task, so `ensure` and `at_exit` run, and `bin/ruby` then ends the process with the signal, as CRuby does.

The interval timer of `ITIMER_REAL` stays through `execve` and is cleared in the child of `fork`. `process_system.rb` calls `stop_tick` before `exec`, so that the program run does not get `SIGALRM`, and `resume_tick` in the child of `fork` and `IO.popen("-")`, so that `sleep` returns there. `picoruby-posix-native` keeps the parent's timer with `pthread_atfork`.

Its constants are `OPEN_FLAGS`, a Hash from each name of `MRB_O_*` whose `O_*` the platform defines, and `BINARY` and `SHARE_DELETE`, to the pair of the platform's value (0 for `BINARY` and `SHARE_DELETE` where the platform lacks them) and the `MRB_O_*` value; `F_GETFL` and `F_SETFL`; `SEEK_DATA`, `SEEK_HOLE` and `EHWPOISON` where the platform defines them; and `STATX`, `true`, where `statx` gives the birth time.

The files in `mrblib` of `picoruby-posix-native` define the methods of `File`, `IO`, `Process` and `Kernel` on these functions. `file_stat.rb` builds `File::Stat`, `File.stat`, `File.lstat`, `File#lstat`, `IO#stat` and the times of `File.atime`, `mtime`, `ctime` and `birthtime` and of `File#atime` and the rest from `stat`, `lstat` and `fstat`. `io_constants.rb` gives `File::Constants` the platform's `O_*` values, leaves out the names the platform lacks, and turns an integer mode back into `mruby-io`'s `MRB_O_*` values where `IO.sysopen`, `IO#initialize` and `IO.popen` take it, since `io_mode_to_flags` in `mruby-io` reads those. It defines `IO::SEEK_DATA` and `IO::SEEK_HOLE` and seeks with them through `lseek`. `io/nonblock.rb` reads and sets `O_NONBLOCK` through `fcntl`. The `wait` family in `io_wait.rb`, `IO#readpartial` and the reads of `cooperative_io.rb` ask `PosixNative.read_pending` how much the IO has read ahead. `Process.spawn` starts the child with `PosixNative.spawn`, which takes `pgroup:`, and `Process.setpgid`, `getpgid` and `getpgrp` call it too.

`Thread`, `Monitor` and the rest of `thread` and `monitor` are PicoRuby's built-in `mruby-task-thread` and `mruby-task-monitor`. `cooperative_io.rb` lets the other threads run while one waits for an IO; it counts the threads with `Thread.__by_task` and waits with `IO.__task_select`, the `IO.select` that blocks, both of `mruby-task-thread`.

Where a C function lies between the running code and the task scheduler, as in a file that `autoload` loads, `Thread.pass` and the waits of `cooperative_io.rb` do not switch threads; the wait blocks the process until the IO is ready.

`Kernel#system` and `spawn` in `process_system.rb` start the command with `PosixNative.spawn` on the descriptors of the parent, after flushing `STDOUT` and `STDERR`, so the output of the command and of the program keep their order and the command reads the parent's standard input.

`host-bundler.rb` sets `MRB_CALL_LEVEL_MAX` to 10000. mruby's default of 512 calls is less than the depth of a Rails request that renders nested HTML with herb, and CRuby allows about 10000. 512 also keeps calls that nest through C from running off the machine stack, so the build defines `MRB_USE_C_STACK_CHECK`, and `picoruby-posix-native` sets the limit at boot to the stack size `getrlimit` gives (at most 256 MB) less 1 MB. A call that passes either limit raises `SystemStackError`.

`picoruby-cruby-core` holds, in Ruby, the methods and behavior of CRuby's core classes that mruby and the built-in gems lack, and needs no operating system beyond what those gems do. It is compiled into the binary, so an app does not parse it at boot, and a backtrace shows its methods as core methods. The tests are in `test/polyfillability` of picoruby-polyfill. `mrbgem.rake` lists the files in the order they are loaded in. `method_owner.rb` moves methods to the class that owns them in CRuby.

An argument that CRuby converts with `to_str`, `to_int` or `to_hash` goes through `CRubyCoreConvert` (`implicit_conversion.rb`), which raises the `TypeError` and `RangeError` of CRuby's `StringValue`, `NUM2LONG` and `NUM2INT`.

`regexp.rb` brings `Regexp`, `MatchData` and `String#split` to CRuby's behavior on a PicoRuby whose `Regexp` is `mruby-regexp`, the engine of picoruby-bundler's `examples/build_config/host-bundler.rb`. It defines `MatchData#bytebegin`, `byteend`, `match` and `match_length`, `byteoffset`, `deconstruct` and `deconstruct_keys` where they are missing, and `named_captures(symbolize_names:)`. It defines `Regexp::FIXEDENCODING` and `NOENCODING`, `Regexp.try_convert`, `Regexp.linear_time?`, `Regexp.timeout`, `Regexp.timeout=`, `Regexp#timeout`, `Regexp#~`, `Regexp#encoding` and `Regexp#fixed_encoding?`. The timeouts are stored and returned; no match is stopped by them. `Regexp.linear_time?` answers from the source: false when it has a backreference, a subexpression call, an absence operator or a conditional. `Regexp#initialize` takes `timeout:`, copies the source String, converts it with `to_str`, and refuses option letters other than `imxunes`. For a pattern with `\X`, `Regexp#options` and `Regexp#encoding` answer from the source as written and its `u` and `n` flags, not from the pattern `\X` expands to; for any other pattern `Regexp#encoding` is the one `mruby-regexp` defines. `\p{Default_Ignorable_Code_Point}`, which `mruby-regexp` does not know, is replaced by its code points. `Regexp#inspect` escapes `/`, `Regexp.escape` and `Regexp.quote` take a Symbol, and `String#split` yields the parts to a block.

`Regexp#initialize` replaces each `\X` outside a character class by `CRubyCoreGraphemeBreak::SOURCE`, which `grapheme_break.rb` defines, and `Regexp#source`, `to_s` and `inspect` still show `\X`. `tools/gen_grapheme_break.rb` writes `grapheme_break.rb` from the running CRuby: the code point ranges of `\p{Grapheme_Cluster_Break=...}`, `Extended_Pictographic`, `Regional_Indicator` and `InCB=...`, arranged as `node_extended_grapheme_cluster` of CRuby 4.0.5's `regparse.c` arranges them. The file is required on the first `\X`.

`Hash#fetch` reads the element without calling `[]`, which a subclass may define with `fetch`. `Kernel#warn` prints nothing while `$VERBOSE` is `nil`.

`stringio.rb` makes `StringIO#read` with a length return a BINARY string, as CRuby's does. The rest of `StringIO` is the built-in `mruby-stringio`.

`module.rb` lets a module whose `append_features` calls `super` be included into a singleton class, which `Module#append_features` of mruby refuses, and makes `const_get` and `const_defined?` take a class path that starts with `::` and refuse a malformed path with CRuby's message.

A subclass of `Module` gets a `new` that calls `Module#initialize` first, also when its own `initialize` calls no `super`. A module of mruby has no table of methods before that call, and a class that included it did not see the methods defined later.

`copy.rb` gives `clone` the argument `freeze:` and passes it to an `initialize_clone` that the class defines. A frozen object copied by `clone(freeze: false)`, or by a `clone(freeze:)` whose `initialize_clone` the class defines, does not keep its singleton methods.

`set_core.rb` removes the built-in `Set` of `mruby-set`, whose order is that of its hash table, and defines `Set` and `Enumerable#to_set` on a `Hash`, so a `Set` keeps the order its elements were added in, as in CRuby. `Set#instance_variables` leaves out `@hash`, by which psych sees that a `Set` is one of the core.

`picoruby-time-native` is `Time`, in place of the one of `picoruby-time`, which has microseconds and turns a time zone object into an offset. `time_native.c` holds seconds, nanoseconds and what is left below them as a fraction, since CRuby keeps a `Float` exactly: `Time.at(1.7) - Time.at(1)` is 0.7. It has what is called often, `strftime` included. `mrblib/time.rb` has the arguments that take parsing and the zone objects, which answer `utc_to_local` and `local_to_utc` as those of Active Support and tzinfo do. The offset of a local time comes from `localtime_r`. A time in a gap or an overlap of the clock is read as CRuby reads it.

`hash.rb` and `range.rb` replace methods that mruby has in Ruby and that differ. `Hash#delete_if`, `select!` and the like called the `delete` and `[]` that a subclass overrides, and `Range#cover?` of a range answered whether the two overlap.

`marshal.rb` is `Marshal` in CRuby's format, in place of `picoruby-marshal`, which was made for dRuby: that one has no `Struct`, `Range`, `Time` or links, and wrote an integer past 64 bits as another number without an error. The output is the same as CRuby's byte for byte, except for what mruby does not have, such as a String in US-ASCII and nanoseconds.

`coverage.rb` is a `Coverage` that measures nothing and says so on stderr. Many gems require simplecov at the start of their tests, which then run.

`bundle picoruby install` is `lib/bundler/picoruby/install.rb`. It copies the Ruby files of the running CRuby, without its shared libraries, and moves the paths of its `RbConfig` to the directory. `lib/picoruby` in the directory has what is PicoRuby's own: `ruby.rb`, `boot.rb` and `rubygems/defaults/mruby.rb`, the file RubyGems loads for an engine of that name. It marks an extension as built instead of compiling it, turns the documentation off, whose generator needs a C extension, and gives the prism gem the Ruby files that fit the parser in PicoRuby. The `rubygems.rb` of `picoruby/lib`, which reads the gems from files written at `bundle install`, is for `bundle picoruby exec` only. `boot.rb` is loaded by `ruby.rb` and not with `-r`: the main thread of mruby is that of the first file which asks for it, and a program whose main thread has ended does not exit while another waits.

`env.rb` hands `ENV` a copy of what it is given. The C code of `picoruby-env` reads up to a null byte, which a part of a longer String does not have at its end.

`zlib.rb` makes the built-in `Zlib::Inflate#inflate` yield its output to a block, which Net::HTTP reads compressed responses with, and gives `Zlib::GzipReader` the `external_encoding:` with which RubyGems opens a gem.

`picoruby-thread-inside-c` lets a thread wait inside a block that a C function calls, as Bundler waits for its workers in the block of a `Hash.new`. mruby raises a `ThreadError` there, since a thread has no C stack of its own to be left with. `Thread.__run_others` takes the waiting thread out of the queue of the scheduler and runs one slice of another on top of it, until what it waits for is there. A thread that waits below another cannot go on before that one has finished, so when nothing else can wake the upper one it gets a `ThreadError`. `require.rb` keeps the files being loaded with the thread that loads each. Another thread that requires one waits for it, but for a file that waits for its own.

`picoruby-core-gaps` closes differences of mruby's core that Ruby code cannot reach. `corrections.rb` lists, for each C file of mruby and `mruby-compiler`, the lines that decide the behavior and what takes their place. `mrbgem.rake` writes the corrected copy into the build directory, compiles it in place of the original and leaves the checkout as it is. It aborts when a line is not in the file exactly once, so an update of PicoRuby that changes the line is seen. An entry is for what mruby gives no way to change from an mrbgem, neither a method to define, a `hal-*` gem nor a define. It goes when mruby has the fix or such a way.

- `[1, a: 2]` and `return 1, a: 2` keep the hash. The compiler of PicoRuby drops it without an error.
- `a, b = object`, `|a, b|` and `rescue Matcher` call `to_ary` and a `===` that a module defines.
- A call to a private or protected method from outside goes to `method_missing` when the class defines it. A method defined at the top level of a file is private. `script_visibility.c` does this without a change of mruby: it gives the frame that runs a file, and that of the main script, the visibility that mruby gives the frame of its own programs.
- `Hash.ruby2_keywords_hash` and `ruby2_keywords` mark a hash that a later splat passes as keywords, as Active Job does with the arguments of a job. The mark is a flag of the hash, read where a method takes its arguments.
- Comparing a number with an object in `max`, `min` and `sort` calls `<=>`, which asks `coerce`, and a `String` compared with an object that has `to_str` asks that object.
- `dup` of a class with a prepended module does not share the methods of the original. `Module#initialize_copy` copies the chain that mruby left shared.
- A pending switch of threads that has to wait for a C function to return is checked at one remembered frame, not by a walk over all frames at each instruction. It was 19% of a Rails request.
- The GC looks up the instance variables of every `Proc` only while a `Proc` has one, not from the first one on. The ffi gem gives one to the `Proc` of a callback, to keep the callback for as long as the `Proc` lives.
- When no thread can run, the scheduler waits in `poll` for the sockets that `IO.select` watches and wakes the thread at once. mruby sleeps for a tick of 4 milliseconds. `hal-task-poll` does it: mruby takes a gem of the name `hal-task-*` in place of the port of `mruby-task`, and this one is the POSIX port with another wait.

- `**nil` passes no keywords, and `**` calls `to_hash`.
- `Array#+`, `-`, `|`, `&`, `union`, `difference`, `intersection`, `concat`, `replace` and `flatten` call `to_ary`, which the relations of Active Record have.
- `Array#grep` is in C, so that the `$~` of its match is the one of the method that calls it, and the block reads `$1`. In the Ruby version of mruby the match belongs to `grep`.
- A `Regexp` has up to 254 groups, where `mruby-regexp` stops at 31. One with `\g`, or with `\k<name>` of a group past the 31st, keeps that limit, since those hold the groups in a mask of 32 bits. `\p{XID_Start}`, `\p{XID_Continue}`, `\p{ID_Start}` and `\p{ID_Continue}` are read as the general categories they are made of, which leaves about 20 characters such as `·` out or in. `\p{Alphabetic}`, `\p{Uppercase}`, `\p{Lowercase}` and `\p{White_Space}` are read as the POSIX classes. The limit is in a header, so all of `mruby-regexp` is compiled with the corrected copy of it.
- A method takes more than 31 keywords. The count has 5 bits in the compiled code, and only whether it is 0 matters to a call. `Method#parameters` lists the first 31, and `super` without arguments in such a method is an error of the compiler.
- `BEGIN { }` runs where it stands, which is the start of the program in the code that pry checks a line with. CRuby also moves one from further down to the start.
- A method in C calls `to_str`, `to_ary`, `to_hash` or `to_int` on an argument that has it, in `mrb_get_args`, and the `TypeError` has CRuby's message. The Ruby code of mruby's gems still wants an Integer itself.
- `rescue` without a class catches `::StandardError`. The compiler looked the name up where the clause stands, so in a module that defines its own `StandardError`, as liquid does, nothing was caught.
- `eval` takes 0 as the line of a first line that is a comment, as ERB passes it.
- `String#<<` calls `to_str`, and an ASCII-only string takes the encoding of what is appended to it.
- `string.to_enum(:scan, regexp).map { $~ }` reads the match in the block. mruby keeps `$~` for each method, and `scan` is called by the methods of `Enumerator`, so `match_scope.c` hands the match on to the method that called them.
- `Array#hash` and `Hash#hash` differ for different symbols. mruby takes the lower half of the hash of an element, which is the same for all symbols, so dry-schema, which caches by such a hash, got the key of another field.

- `# frozen_string_literal: true` freezes the literals of a file, and the same text is the same object in all such files, as in CRuby. The compiler emits `OP_LOADL` for them, which mruby has for numbers and gives `nil` for a string. `frozen_text.c` keeps one string for each text until the process ends, as mruby does for a symbol, and remembers the last ones by their place in the code. The parts of a string with `#{}` are read the same way, so interpolation makes fewer objects.
- The messages of errors that mruby raises in C are CRuby's: `FrozenError`, a comparison that fails, an operand that cannot be coerced, missing and unknown keywords, and a call of a private method. `messages.c` has what they share. A bare name that is neither a variable nor a method raises `NameError`: the compiler emits `OP_SSEND0` for `x` only and `OP_SSEND` for `x()`, and `method_missing` looks at the instruction of its caller, so a call that succeeds costs nothing.
- `f(**options)` with an empty `options` passes no argument to a method without keywords. It raised `ArgumentError`, and tilt calls each template so.
- `Struct` classes hand on the keywords of a `ruby2_keywords` method, and `Proc#ruby2_keywords` marks the block.
- `super` in an `inspect` that a subclass of `Hash` or `Array` overrides is not taken for a recursion.
- Two strings of the same bytes above ASCII in different encodings are not equal, also as keys of a `Hash`. A key of a subclass of `String` keeps its class.
- `alias_method` in a module finds the methods of `Object`, such as `sprintf`.
- A call in a chain over several lines has the line of its method name in a backtrace.
- `Proc#parameters` and `Method#parameters` give `:keyreq` for a required keyword. mruby gives `:key` for all.
- A `String` keeps the name of an encoding other than UTF-8 and BINARY, and what is cut out of it or joined with it has the name too. Joining two strings whose encodings do not go together raises `Encoding::CompatibilityError`. `encoding_name.c` has the rules, and `corrections.rb` calls them from the four functions of `string.c` that all others use. They cost a test of one flag for a string without a name.

`picoruby-encoding-iconv` gives `String` the encodings other than UTF-8 and BINARY. mruby has a flag for those two only, so such a string is BINARY and has its name in an instance variable, which `force_encoding` sets and `encoding` reads. `encode` goes by way of UTF-8 through `iconv` of the C library, so there are no tables here. `tables.rb` has the names that `iconv` spells otherwise and the few characters on which its tables and CRuby's differ, such as the dash of Shift_JIS. `japanese.rb` makes CP50220, CP50221 and CP51932, which `iconv` lacks, from Windows-31J by arithmetic. `iconv` converts some characters for which CRuby raises, such as `¢` to Shift_JIS. Methods that count characters, and regular expressions, read the bytes of such a string: convert it to UTF-8 first, as `File.read(path, encoding: "Shift_JIS:UTF-8")` does.

`io_transcode.rb` of `picoruby-posix-native` converts on reading and writing. It extends only an `IO` that has such an encoding, so the others do not pay for it.

`picoruby-openssl-ssl` is a TLS client over the Mbed TLS that `picoruby-mbedtls` already builds. `src/tls_native.c` defines `TLSNative` and `mrblib/ssl.rb` the classes of the openssl gem on it. The certificate chain, its dates and the host name are checked as Net::HTTP asks. The roots are `SSL_CERT_FILE` or the file of the system. The handshake is TLS 1.2, since the configuration of `picoruby-mbedtls` has no TLS 1.3. `host-bundler.rb` names `include/tls_user_config.h` as `MBEDTLS_USER_CONFIG_FILE`, which Mbed TLS reads after its configuration: servers send records of 16 KB, where the configuration for microcontrollers takes 8 KB, and without `MBEDTLS_HAVE_TIME_DATE` the dates of a certificate are not checked.

`mbedtls_binary.rb` marks what `MbedTLS::Digest` and `MbedTLS::Cipher` return as BINARY, as CRuby marks digests and ciphertexts, so that a slice of them counts bytes. The built-in `digest` and `openssl` are written over these two classes.

`openssl` is the built-in `picoruby-openssl`, with `OpenSSL::SSL` and `X509::Store` from `picoruby-openssl-ssl` of picoruby-bundler. PicoRuby defines `OpenSSL` at boot, so `openssl_classes.rb` is loaded at boot too. It defines `OpenSSL::Cipher#iv_len=` and the classes of `X509` and `PKey` that gems name, compare with and rescue. Calling `new` of those classes raises `NotImplementedError`.

`picoruby-scale` replaces what takes time in proportion to the size of the program. A Rails app has hundreds of thousands of objects and more than a hundred load paths:

- `Class#subclasses` of `mruby-class-ext` runs a full GC before it reads the heap. The one here reads the heap without it. While the GC marks, live objects it has not reached look dead, so in that state it reads the heap as `mruby-class-ext` does.
- `Kernel#__require_find` of `picoruby-require` calls `File.expand_path` for each file name on each load path. The one here joins the two and calls `stat`, and skips the load paths without the directory of the name.
- `GC.interval_ratio` starts at 108. mruby starts at 200, where the heap fills before a generational collection is due, and each time it fills mruby runs a full GC once a tenth of the heap may be garbage.

`thread_safe.rb` and `sidekiq.rb` of `picoruby-gem-engines` define a constant in the module of the gem before its file is loaded, and the file finds it there first: a `RUBY_ENGINE` of `"ruby"`, and a `Ractor` that has only `current` and `main`. `Ractor` itself stays undefined, since Rails and other gems freeze their objects for it when it is there.

`nio4r.rb` of `picoruby-gem-engines` empties the pipe that wakes `NIO::Selector#select`. The Ruby code of nio4r reads as many bytes as `stat.size` says, which is 0 for a pipe on Linux, so `select` returned at once from the first wakeup on and the event loop of Action Cable took a whole CPU.

`picoruby-cruby-api` lets the C extension of a gem compile unchanged into PicoRuby. `include/ruby.h` and the headers in `include/ruby` declare the part of CRuby's C API that the extensions use, and `src/cruby_api.c` implements it on mruby. A `VALUE` there is an integer tagged as CRuby tags it, since C code written for CRuby compares it with `Qnil` and the like, whose values differ from those of an `mrb_value`. An Integer or a Float that mruby keeps in an object is passed as that object, so that the GC sees it. The mrbgem of an extension calls `cruby_api_load(mrb, Init_name)`, which runs the `Init` function of the extension. Its `mrbgem.rake` uses `extension.rb`: `CRubyExtension.unpack` fetches the gem at the version it names from rubygems.org with `gem fetch` and checks its SHA256, and `CRubyExtension.compile` compiles the C files of the gem unchanged.

CRuby's GC finds what an extension keeps in a C variable, since it scans the C stack. mruby's does not, so an object made in a C function is kept until that function returns to Ruby, also when a callback of `rb_hash_foreach` made it. An extension that calls `rb_hash_foreach` on data of any size names the callback that keeps no object in the define `CRUBY_API_CALLBACK_KEEPS_NOTHING`, and what that one made may go after each element. json does so for the elements of the objects it writes.

What an extension reads out of an array, a hash, an instance variable or `$~` is kept until the call returns as well. The date gem holds the last match in a C variable while it matches other patterns, and without this the GC took it.

mruby's GC has no mark function for a data object, so the `dmark` of an extension cannot run while it marks. At the end of each call from Ruby into an extension, `cruby_api.c` runs the `dmark` of the receiver, the arguments and the objects wrapped during the call, and keeps the objects they mark in a hidden instance variable, where the GC finds them. What was marked before a call stays alive until the call returns, also when a nested call replaces the list. An extension that changes what an object marks in a call that touches the object in none of these ways would need more.

`picoruby-herb-native` builds the C extension of the herb gem, the default ERB implementation of Rails 8.2, into PicoRuby. It compiles `ext/herb` and `src` of the gem. Prism is the one in `mruby-compiler`, of the same version as in the herb gem, and every call from Ruby sets `global_mrb` as `picoruby-prism-native` does.

`picoruby-nokogiri-native` does the same for nokogiri, with `ext/nokogiri` and `gumbo-parser/src`. The gem of the `ruby` platform also has the sources of libxml2 and libxslt and nokogiri's patches for them. `mrbgem.rake` builds both as static libraries with the options of nokogiri's own `extconf.rb`, except that zlib and lzma are left out, so a compressed XML file cannot be read. Their output goes to `libraries.log` in the build directory of the mrbgem.

`picoruby-fiddle-native` compiles `ext/fiddle` with the libffi that `pkg-config` finds, or the one in the SDK of macOS. Without libffi the build prints a warning and `FiddleNative` is not defined. `picoruby-racc-native` compiles `ext/racc/cparse`. `picoruby-bcrypt-native` compiles the C files of `ext/mri` that the `extconf.rb` of bcrypt names, without its assembler for 32-bit x86. `picoruby-ruby-ll-native` and `picoruby-oga-native` compile `ext/c` of the gem. `picoruby-json-native` compiles `ext/json/ext` of three versions of json, whose `Init` functions get the version in their names, and takes the place of `picoruby-json`. `picoruby-sqlite3-native` compiles `ext/sqlite3` with the SQLite source that `picoruby-sqlite3` of PicoRuby has, under the options of the sqlite3 gem, and takes the place of `picoruby-sqlite3`, whose `SQLite3` is a class. `picoruby-psych-native` compiles `ext/psych` and the libyaml 0.2.5 it downloads from the releases of yaml/libyaml.

`picoruby-msgpack-native`, `picoruby-ox-native`, `picoruby-redcarpet-native` and `picoruby-redcloth-native` compile the extension of their gem as it is. msgpack and ox ask in `extconf.rb` for functions of CRuby, and `mrbgem.rake` defines the answers.

`rb_define_alloc_func` gives the class an `allocate` that runs the function of the extension and a `new` that calls it (`mrblib/allocation.rb`), so an extension that keeps the `self` of its allocation in its data, as `MessagePack::Packer` does, has the object the program gets. `dup` and `clone` of mruby do not go through `allocate`; the data of such a copy is made when the extension first asks for it.

`rb_str_new` makes a BINARY string and `rb_utf8_str_new` a UTF-8 one, and `rb_str_append` and `rb_enc_str_buf_cat` take the encoding of what they append as CRuby does. `RSTRING_PTR` gives a string that ends in a NUL, for which a string that shares the bytes of a longer one is copied. The functions for `rb_mutex_*` do nothing, since a thread is not switched inside C code.

`picoruby-ffi-native` builds the C extension of the ffi gem in the same way, with which ruby-vips and other gems call shared libraries. A callback runs on the thread of PicoRuby only: one from a thread that the library started ends the process with a message.

`picoruby-sqlite3-native` waits for a locked database outside SQLite. A busy handler runs in a callback of C, where a task cannot switch, so a `sleep` there also stopped the thread that held the lock until the time was over. The callback answers `false` at once, and `Statement#step` and `to_a` call the handler of the program and try again. `execute_batch2` still waits in the callback, since its statements before the locked one have run.

`HerbNative.load`, `NokogiriNative.load`, `FiddleNative.load` and `RaccNative.load` define what the extensions define, and `VERSION` in each is the version of the gem. `mrblib/extension.rb` calls `load` where the gem requires its extension. An extension is taken for every version of the gem with the same major and minor number, since a patch release rarely changes what its Ruby and C code expect of each other; for 0.x it is the exact version. `ruby tools/extension_updates.rb` lists the extensions with a newer release and its SHA256. To follow a new version, change `version` and the SHA256 in `mrbgem.rake` (and the versions of libxml2 and libxslt, as in the gem's `dependencies.yml`), and add to `picoruby-cruby-api` what the compiler reports as missing.

`FrameNative.bindings` answers a `Binding` for each frame of the running method calls written in Ruby, the innermost first. `Kernel#binding` gives only the caller's.

mruby keeps only the name of the method for each frame of a backtrace, and leaves out the frames of core methods written in Ruby. `src/backtrace_labels.c` includes mruby's `backtrace.c`, whose object `mrbgem.rake` takes out of `libmruby.a`, and puts CRuby's label (`Foo#bar`, `block in Foo#bar`, `<class:Foo>`) in the place of the name. A frame is one of a core method if it is a C function, was compiled into the binary, or comes from a file whose path starts with an entry of `FrameNative.core_paths`. Of the core methods between two frames of the program, the outermost one is shown, at the line of its caller, and before it `each` when the outermost one is a method of `Enumerable`.

These are the alternatives to building the extension of herb that were left out: a parser in Ruby repeats more than 40000 lines of C that change with each version, and a serialization between C and Ruby needs code for each of the node and error classes that `ext/herb/nodes.c` and `error_helpers.c` already have.

`examples/rails/template.rb` is a Rails app template. It writes two places in the generated app:

- `Gemfile`: the plugin line
- `bin/rails`: lines that, when CRuby gets `server` or `s` as the first argument, set `BUNDLE_GEMFILE` to the app's `Gemfile` unless it is set and exec `bundle picoruby exec bin/rails` with the same arguments, so that `bin/rails` runs on PicoRuby

`bundle picoruby polyfills` lists, for each directory in `LIBS`, its files and the gem or standard library files each one hides on `$LOAD_PATH`.

## Tests

```
rake test
```

With `PICORUBY` unset, each task first runs `rake picoruby`, which builds PicoRuby at `PICORUBY_REVISION` in `test/cache/picoruby/<revision>` as `bundle picoruby build` does, and runs the tests with that binary. The build is made once and reused: `rake picoruby` rebuilds only when `examples/build_config/host-bundler.rb` or a file under `mrbgems` is newer than the binary. `rake picoruby:clean` removes the builds of other revisions under `test/cache/picoruby`. `PICORUBY=<binary> rake test` runs the tests with another binary. Files the tests generate go to `test/generated`; `tmp` is for investigation probes.

| Task | What it checks |
| --- | --- |
| `rake test:stdlib` | Runs each test in `test/stdlib` on CRuby and PicoRuby, and checks that both exit 0, print no `NG` line and the same standard output, and that every name in `<name>_methods.txt` is checked |
| `rake test:frameworks` | Runs the minitest, test-unit and rspec samples in `test/frameworks` on CRuby and PicoRuby, and checks that the result of each test, the summary line and the exit status match |
| `rake test:prefix` | Runs `bundle picoruby install` into a temporary directory and `ruby`, `gem` and `bundle` of it, with a `PATH` whose CRuby fails when it is started. It needs the network |
| `rake test:sinatra` | Starts the Sinatra app in `test/sinatra` on CRuby and on PicoRuby, runs `sinatra_probe.rb` against each, and checks that the two outputs match after the normalization described under "Sinatra" |

Each task runs `bundle install` on its `Gemfile` first. Before running `test/stdlib/run.rb`, `test/frameworks/run.rb` or `test/sinatra/run.rb` directly, run `BUNDLE_GEMFILE=<Gemfile> bundle install` with `test/stdlib/bundler_require_fixtures/Gemfile`, `test/frameworks/Gemfile` or `test/sinatra/Gemfile`. Each test in `test/stdlib` is stopped after `RUN_TIMEOUT` seconds (default 120). To run some of them, list their names.

```
ruby test/stdlib/run.rb <name> [<name>...]
ruby test/frameworks/run.rb <framework> [<framework>...]
```

`test/stdlib/bundler_require_fixtures/Gemfile` has picoruby-polyfill as a gem from a Git repository. To test with a local checkout of it, run the following with that `Gemfile`.

```
BUNDLE_GEMFILE=<Gemfile> bundle config set --local local.picoruby-polyfill <checkout>
```

### Tests in `test/stdlib`

A test consists of the following files. Adding `<name>` to `NAMES` in `test/stdlib/run.rb` makes `rake test:stdlib` run it.

| File | Contents |
| --- | --- |
| `<name>_test.rb` | After `require_relative "check"`, a series of `check(label, expected) { ... }` and `check_raises(label, klass, message)`, ending with `check_finish`. Prints `ok <label>` on a match and `NG <label>: ...` otherwise |
| `<name>_methods.txt` | The names of the methods and classes checked, one per line. CRuby's output needs an `ok` line whose label starts with that name as its first word. A list of a CRuby library's API is written by `dump_methods.rb`; a list of the behaviors one fix changes is written with its test |
| `<name>_unsupported.txt` | Names from `<name>_methods.txt` that PicoRuby cannot match, as `<name>: <reason>`. These names need no `ok` line |

Values that vary by OS or machine are printed rather than written as expected values. `run.rb` compares CRuby's and PicoRuby's output line by line.

`ruby test/stdlib/dump_methods.rb [<dir>]` writes `rubygems_methods.txt`, `specification_methods.txt`, `rubygems_constants_methods.txt` and `rbconfig_methods.txt` from the running CRuby into `test/stdlib`, or into `<dir>`.

`run.rb` writes the files of `.bundle/picoruby` for `bundler_require_fixtures/Gemfile` into `test/generated/stdlib`, as `bundle install` does for an app. PicoRuby loads `test/stdlib/setup.rb` before each test, which boots from there and sets up that bundle. The `bundler_require` test runs `Bundler.require` over the gems of that `Gemfile`: CRuby's Bundler on CRuby, and `picoruby/lib/bundler/setup.rb` on PicoRuby.

### Samples in `test/frameworks`

`FRAMEWORKS` in `test/frameworks/run.rb` holds, for each tool, the command to start (`command`), a lambda that extracts each test's result from the output (`results`), and a regular expression for the summary line (`summary`). The samples `minitest_sample.rb`, `test_unit_sample.rb` and `rspec_sample_spec.rb` each have one passing and one failing test.

A tool listed in `test/frameworks/unsupported.txt` as `<tool>: <reason>` is skipped with its reason printed.

`EXEC_CHECKS` in `test/frameworks/run.rb` runs commands that start `ruby`, directly or through `bundle exec`, under `bundle picoruby exec`, and checks that each prints PicoRuby's `RUBY_ENGINE`. `NESTED_CHECKS` runs commands that start a gem's command through `bundle exec` under `bundle picoruby exec` and under `bundle exec`, and checks that the output and the exit status match. `BUILT_CHECKS` puts a link to the binary under test where `bundle picoruby build` leaves its binary in `test/frameworks`, runs `bundle picoruby exec ruby` and `.bundle/picoruby/bin/ruby` with `PICORUBY` unset and no `picoruby` on `PATH`, and checks that each prints PicoRuby's `RUBY_ENGINE`.

### Sinatra

`test/sinatra/run.rb` starts the Sinatra app `test/sinatra/config.ru` on CRuby and on PicoRuby with the same Rack handler (`picoruby/lib/rackup/handler/picoruby.rb`), each on a free localhost port, and waits up to `BOOT_TIMEOUT` seconds (default 60) for each to accept connections. It then runs `sinatra_probe.rb` against each, which sends a request to each route in `config.ru` and prints the responses, and stops both servers. The servers' output is in `test/generated/sinatra/<cruby|picoruby>.log` and is printed when a server does not start.

The two servers are started as follows, where the ports are chosen at run time.

```
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle picoruby exec rackup -o 127.0.0.1 -p <port> test/sinatra/config.ru
BUNDLE_GEMFILE=test/sinatra/Gemfile bundle exec rackup -r ./picoruby/lib/rackup/handler/picoruby.rb -s picoruby -o 127.0.0.1 -p <port> test/sinatra/config.ru
```

Before comparing, `run.rb` replaces these parts of the output, and nothing else:

| Part | Replaced with |
| --- | --- |
| `hello from <ruby or mruby> <version>` in the `/` response | `hello from ENGINE VERSION` |
| `"engine":"<ruby or mruby>"` in the `/json` response | `"engine":"ENGINE"` |
| `http://127.0.0.1:<port>/` in the `Location` of `/redirect` | `http://127.0.0.1:PORT/` |

`run.rb` also asks each server for `/` while another connection sends nothing, and ends it with `TERM`.

`env["rack.hijack"]` hands the socket to the app, which Action Cable takes for a WebSocket, and the handler leaves it open.

The handler answers each request in the main thread, one at a time. A thread for each connection reads the request and writes the response, so a client that is slow or sends nothing holds up no other. On `INT` and `TERM` it stops accepting, answers what it has read, for at most 5 seconds, and returns.

The task prints `PASS sinatra` when the outputs match. Otherwise it prints `FAIL sinatra` with the differing lines and both outputs and exits 1.

## Tools

To find what takes time, measure with `tools/rack_benchmark.rb`, find the function and the line with `tools/profile.rb`, change one thing, build, and measure the two binaries in turn several times. Compare the smallest times: on a shared machine the same binary varies by 30%. Take a change back when it does not show.

| Script | What it does |
| --- | --- |
| `PATHS=/posts,/posts.json REQUESTS=200 bundle picoruby exec bin/rails runner <here>/tools/rack_benchmark.rb` | In a Rails app, prints the CPU time of a request to each path without a server: the median and five measurements |
| `PICORUBY=<profile build> ruby tools/profile.rb [--from-start] [--top <n>] [--lines <function>] -- <command>` | Runs the command, takes a sample of the running C function each millisecond of CPU time and prints the share of each, and of each source line of one function. Samples begin when the program sets `ENV["PROFILE_ON"]`, as `rack_benchmark.rb` does after its warm-up, or with `--from-start` at the start. Linux only |
| `tools/check_no_comments.rb <file>...` | Prints the comment lines in the given Ruby files and exits 1 if there are any |
