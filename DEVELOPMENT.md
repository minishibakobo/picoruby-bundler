# Developing picoruby-bundler

Where each kind of difference goes, how to trace a difference, and the checks to run before a commit are in CLAUDE.md.

## Layout

This repository is the Bundler plugin gem `bundler-picoruby`. The gem ships `plugins.rb`, `lib/`, `picoruby/`, `examples/build_config/` and `mrbgems/`, as listed in `spec.files` of `bundler-picoruby.gemspec`.

| Part | Runs on | In the gem | Role |
| --- | --- | --- | --- |
| `plugins.rb`, `lib/bundler/picoruby.rb` | CRuby | Yes | Writes the files of `.bundle/picoruby` on every `bundle install`. Provides the `bundle picoruby` subcommands |
| `lib/bundler/picoruby/*.rb` | CRuby | Yes | The scripts that a program on PicoRuby starts on CRuby: `setup_bundle.rb` writes the files of one bundle, `ask_rubygems.rb` answers a call of RubyGems, `bundle.rb` runs Bundler with the `picoruby` subcommand in it |
| `picoruby/lib` | PicoRuby | Yes | `bundler/setup`, `rubygems` and `rbconfig` for PicoRuby, and the Rack handler `rackup/handler/picoruby`. File names match CRuby's feature names |
| `picoruby/bin/ruby.rb` | PicoRuby | Yes | The main program of `bin/ruby`. Applies the options that `bin/ruby` read (`-w`, `-W`, `-W0`, `-W1`, `-W2`, `-I`, `-r`, `-e`) and `RUBYOPT`, then runs the script |
| `picoruby/bin/bundle.rb` | PicoRuby | Yes | The script `Gem.bin_path("bundler", "bundle")` returns. Execs `.bundle/picoruby/bin/bundle` with its arguments |
| `lib/bundler/picoruby/install.rb` | CRuby | Yes | `bundle picoruby install` |
| `picoruby/prefix` | PicoRuby | Yes | The files of a directory that `bundle picoruby install` makes: `boot.rb` and `rubygems/defaults/mruby.rb` |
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
| `upstream` | mruby and PicoRuby | No | Fixes that are kept as patches and have not been proposed. [upstream/mruby/README.md](upstream/mruby/README.md) and [upstream/picoruby/README.md](upstream/picoruby/README.md) list them |

### Files under `.bundle/picoruby`

| File | Depends on | Contents |
| --- | --- | --- |
| `boot.rb` | The plugin | Reads `boot.literals`, puts `LIBS` and then `prism-<version>/lib` of the running PicoRuby's Prism in front of `$LOAD_PATH` and CRuby's standard library directories (`STDLIB`) after it, and requires `rubygems` |
| `boot.literals` | The same | The constants of `PicorubyBundler`: `HOME` (this directory), `CRUBY`, the paths of the scripts above, `LIBS` and `STDLIB`. `LIBS` holds `picoruby/lib` in the plugin's installed directory |
| `prism-<version>` | The plugin | `lib` of the prism gem at `PRISM_VERSION`, the version of the Prism in PicoRuby at `PICORUBY_REVISION` |
| `rbconfig.literals`, `rubygems.literals` | The CRuby that ran `bundle install` | `RbConfig`, the RubyGems paths and the default gems |
| `bin/ruby`, `bin/bundle` | The same | The commands that a process on PicoRuby finds as `ruby` and `bundle` |
| `bundles/<absolute path of a Gemfile>/bundle.literals`, `rubygems.literals` | One `Gemfile` and its `Gemfile.lock` | The bundle's load path, the gems `Bundler.require` requires, the environment variables Bundler sets, and the gem specs |

Nothing outside `bundles` names an app's gems. PicoRuby boots with `picoruby -r .bundle/picoruby/boot.rb <script>` and has no bundle until `bundler/setup` is required.

`rbconfig` and `rubygems` in `picoruby/lib` read `rbconfig.literals` and `rubygems.literals`, which hold CRuby's `RbConfig`, the RubyGems paths and the default gems at `bundle install`. `bundler/setup` replaces the specs with those of the `rubygems.literals` of the bundle. Each line of these files is one Ruby literal (`Hash#inspect` of values made only of hashes, arrays, strings, integers, `true`, `false` and `nil`), and PicoRuby reads them with `eval`, one line at a time. `rbconfig.literals` is one line, the hash of `TOPDIR`, `DESTDIR`, `CONFIG` and `MAKEFILE_CONFIG`. `rubygems.literals` has the hash of `VERSION`, `dir`, `path`, `default_dir`, `ruby_version` (`Gem.ruby_version` as a String), `constants` and `win_patterns` on its first line and one spec on each following line. The specs of a bundle are those Bundler resolved, followed by the default gems of CRuby that the bundle does not replace, in the order of `Gem::Specification.all` under `bundle exec`. Each spec holds the values of its readers as CRuby answers them. `rubygems` builds `Gem::Specification` from them with `Gem::Specification.from_record` (`picoruby/lib/rubygems/specification.rb`) and puts the specs of the bundle in `Gem.loaded_specs`. `Gem::Specification` has CRuby's constants, attributes and methods, so `Gem::Specification.new(name = nil, version = nil) { |s| ... }`, `Gem::Specification.load` and the setters work as on CRuby. A spec built from a record has no file list, test file list or certificate chain, so its `files`, `test_files`, `cert_chain` and `lib_files`, and the methods that read them, raise `NotImplementedError`. `Gem::Specification.find_by_path` and `find_inactive_by_path` search these specs with `contains_requirable_file?`, and `Gem.try_activate` activates the one that has the file and puts it in `Gem.loaded_specs`. It requires CRuby's `rubygems/deprecate`, `exceptions`, `target_rbconfig`, `basic_specification` and `stub_specification`, autoloads the other pure Ruby files that CRuby autoloads, and takes the data constants of `Gem` (`DEFAULT_HOST`, `RUBYGEMS_DIR` and others) from `rubygems.literals`. CRuby's `rubygems.rb`, `rubygems/specification.rb`, `rubygems/defaults.rb` and `rubygems/win_platform.rb` are entered in `$LOADED_FEATURES`, so a `require_relative` of them does not replace these definitions. In `rbconfig.literals`, `bindir`, `ruby_install_name`, `RUBY_INSTALL_NAME` and `EXEEXT` name `.bundle/picoruby/bin/ruby`, so `RbConfig.ruby` and `Gem.ruby` on PicoRuby start PicoRuby. `bin/ruby` reads CRuby's options `-I`, `-r`, `-w` and `-W` into the environment variables `PICORUBY_RUBY_INCLUDES`, `PICORUBY_RUBY_FEATURES` and `PICORUBY_RUBY_VERBOSE`, and runs `picoruby -r .bundle/picoruby/boot.rb -r <plugin>/picoruby/bin/ruby.rb` with the `-e` options, `--` and the script with its arguments, using the binary in `PICORUBY`, or, when `PICORUBY` is unset, the binary `bundle picoruby build` made when it exists, else `picoruby` on `PATH`. `ruby.rb` deletes those variables from `ENV`, applies them and `RUBYOPT`, and checks that the script exists, so the script runs as PicoRuby's main program. `bin/bundle` is a shell script for the `bundle` that a process on PicoRuby starts through `PATH` or `Gem.bin_path`. It runs Bundler's `bundle`, at `BUNDLE_BIN_PATH` when that is set, with the CRuby that ran `bundle install` (`RbConfig.ruby`), passing its arguments as they are, except that `exec` and `e` become `picoruby exec` through `lib/bundler/picoruby/bundle.rb`, which provides the subcommand without a plugin line, so `bundle exec <command>` is `bundle picoruby exec <command>`. `bundle picoruby exec` sets `PICORUBY` to the absolute path of the binary it runs, and puts `.bundle/picoruby/bin` in front of `PATH` before it finds the command. It runs a Ruby script with `bin/ruby`, and execs any other command as it is. A Ruby script is a file whose first line is a shebang naming `ruby`, or a file without a shebang whose first 256 bytes hold no NUL byte.

`bundle picoruby install` is `lib/bundler/picoruby/install.rb`. It takes the real path of the directory, as CRuby does for its own `RbConfig`: RubyGems compares the directory of the gems, whose real path it takes, with that of `RbConfig`, and puts the commands of gems into `bin` only when they are the same. It copies the Ruby files of the running CRuby, without its shared libraries, and moves the paths of its `RbConfig` to the directory. `lib/picoruby` in the directory has what is PicoRuby's own: `ruby.rb`, `boot.rb` and `rubygems/defaults/mruby.rb`, the file RubyGems loads for an engine of that name. It marks an extension as built instead of compiling it, turns the documentation off, whose generator needs a C extension, and gives the prism gem the Ruby files that fit the parser in PicoRuby. The `rubygems.rb` of `picoruby/lib`, which reads the gems from files written at `bundle install`, is for `bundle picoruby exec` only. `boot.rb` is loaded by `ruby.rb` and not with `-r`: the main thread of mruby is that of the first file which asks for it, and a program whose main thread has ended does not exit while another waits.

`examples/rails/template.rb` is a Rails app template. It writes two places in the generated app:

- `Gemfile`: the plugin line
- `bin/rails`: lines that, when CRuby gets `server` or `s` as the first argument, set `BUNDLE_GEMFILE` to the app's `Gemfile` unless it is set and exec `bundle picoruby exec bin/rails` with the same arguments, so that `bin/rails` runs on PicoRuby

### Choosing the bundle

`picoruby/lib/bundler/setup.rb` calls `PicorubyBundler.setup` (`picoruby/lib/picoruby_bundler.rb`), which takes the `Gemfile` by CRuby's rule: `BUNDLE_GEMFILE`, else the nearest `gems.rb` or `Gemfile` from the current directory upward. When the `Gemfile`, its lock file or `.bundle/config` is newer than the files in `bundles/<Gemfile>`, or when the lock file or one of those files is missing, it runs `setup_bundle.rb` on CRuby. That script requires CRuby's `bundler/setup`, so an error of Bundler is printed and ends the program as on CRuby, and writes the files with the plugin's own `Bundler::Picoruby.write_bundle`, so the `Gemfile` needs no plugin line. `PicorubyBundler.setup` then puts the bundle's directories on `$LOAD_PATH`, its specs in `Gem.loaded_specs` and its variables in `ENV`, and a child process started through `RbConfig.ruby` picks the same bundle again.

`RUBYOPT` is read by `picoruby/bin/ruby.rb`, so the `-rbundler/setup` that Bundler puts there works as on CRuby. `bundle picoruby exec` sets the environment as `bundle exec` does and starts `bin/ruby`.

`ruby.rb` compiles the script with `Sandbox#compile` and runs it with `Sandbox#run_inline`, as `require` does, instead of leaving it to the `picoruby` binary. So an `alias` of a global variable works in the script too, `DATA` is there, an uncaught error is printed in CRuby's format after the `at_exit` blocks, a subclass of `SystemExit` ends the process with its status, and a script whose last value is an exception object ends with 0. A script given straight to `picoruby -r .bundle/picoruby/boot.rb` has none of these.

Without a bundle, `require` of a file that only an installed gem has, `Gem.try_activate`, `Gem.bin_path`, `Gem.activate_bin_path` and `Gem.activate_and_load_bin_path` ask RubyGems on CRuby through `ask_rubygems.rb`, which returns the value or the error and the specs it activated. In a bundle they answer from the bundle's specs.

Under `bundle picoruby exec`, Bundler itself runs on CRuby. `Gem.bin_path("bundler", "bundle")` returns `picoruby/bin/bundle.rb`, so `"#{Gem.ruby}" "#{Gem.bin_path("bundler", "bundle")}" install`, which `rails new` runs, reaches CRuby's Bundler, and `exec` in place of `install` runs the command on PicoRuby.

### Why the bundle is cached per Gemfile

These designs choose the bundle at run time.

| Design | Depends on | Code | Tests | Run time |
| --- | --- | --- | --- | --- |
| A. Read and resolve the `Gemfile` on PicoRuby | Bundler's DSL, lock file parser, sources and materialization, on PicoRuby, following each Bundler version | The largest: Bundler's own files and what they need of RubyGems | Every kind of source and platform needs a comparison with CRuby | One process, with all of Bundler loaded |
| B. Ask CRuby on every start | The public API of the installed Bundler | The smallest: `setup_bundle.rb` printing its result | Compare the child's output with CRuby's | CRuby's `bundler/setup` on every start: 0.26 s for an app `rails new` generates |
| C. Ask CRuby and keep the answer per `Gemfile` until a source file is newer | The same as B, and file times | B and the check of the file times | The same as B, and the stale and missing files | B on the first start, then 0.05 s |
| D. Have every `bundle install` write the files | A plugin line in each `Gemfile`, or a plugin installed for the user | No code at run time | Needs an install for each case | As C |

`bundle picoruby exec` uses C. D does not work for an app whose `Gemfile` has no plugin line, which is what `rails new` generates. A duplicates Bundler. C differs from B in one method, `PicorubyBundler.read`, and `rails new` and the programs it runs start PicoRuby often enough for the difference to count.

A file time that goes backward, as when an older `Gemfile.lock` is restored with its time, is not noticed. `bundle install` on CRuby writes the files again.

`bundle picoruby install` is A with nothing of its own: RubyGems and Bundler run on PicoRuby unchanged. `bundler/setup` of the example Rails app takes about 0.4 s there and 0.1 s with C, measured on Linux. So `exec`, which starts PicoRuby for each command that a program starts, keeps C.

### Building PicoRuby

`plugins.rb` takes the registration of an older version of the plugin away. Bundler registers a plugin under the directory of its version, and refuses the command `picoruby` when the same plugin comes from another directory.

`bundle picoruby build` builds PicoRuby in `.bundle/picoruby/src` of the app. It clones `PICORUBY_REPOSITORY` there with `--filter=blob:none` when the directory is not a git checkout, fetches when `PICORUBY_REVISION` is missing, checks out `PICORUBY_REVISION`, and initializes the submodules in `PICORUBY_SUBMODULES` and theirs with `--depth 1`: the ones the host build compiles (`picoruby-mruby/lib/mruby`, `mruby-compiler` with its Prism, `mruby-bin-mrbc` and `picoruby-machine/lib/estalloc`). It then runs `rake -m -j <processors> -C <source> MRUBY_CONFIG=examples/build_config/host-bundler.rb` with the CRuby that runs Bundler, outside the bundle's environment, so the binary is `<source>/build/host/bin/picoruby`. `<source>/build/build_inputs.json` records what went into the binary, and a build whose inputs are the same is skipped without starting mruby's rake: `BuildInputs` (`lib/bundler/picoruby/build_inputs.rb`) takes the contents, not the times, of the files of `mrbgems` and `examples/build_config`, the revision of PicoRuby and any change in its checkout, the CRuby, the version of the compiler, the variables that the build reads, and the headers and libraries of the system. When only sources differ, they get a new file time and rake builds what depends on them. rake does not see every other change that asks for a new object file, such as a define, so then, and after a build that failed, `<source>/build` is removed first. With `ccache` on `PATH` the compiler runs through it, told to know the compiler by its contents, and what is compiled again is only what differs. The sources of the gems and libraries are downloaded once into `~/.cache/picoruby-bundler`, or `$XDG_CACHE_HOME/picoruby-bundler`, and their SHA256 is checked on each use. `Bundler::Picoruby.binary`, which `bundle picoruby exec` and `bundle picoruby doctor` run, is the binary in `PICORUBY`, else that built binary when it exists, else `picoruby` on `PATH`.

| Build | Directory in `<source>` | Command |
| --- | --- | --- |
| release | `build` | `bundle picoruby build`, or `rake picoruby` here |
| profile | `build-profile` | `bundle picoruby build --profile`, or `rake picoruby:profile` here |
| clean | `build-clean` | `rake picoruby:verify` here, which builds from the start in the C locale, as a container without `LANG` does, and checks that the release binary is the same byte for byte. The result is kept for the same inputs and binary |

The profile build differs from the release build in the link only, which keeps the symbols. The machine code is the same, so what is measured on it holds for the release build. The same sources give the same binary in any directory. On macOS the linker ignores `-s` and writes the paths of the object files, so `host-bundler.rb` passes `-S` there.

`host-bundler.rb` compiles with `-O3`. `default.rb` takes `-Os` for microcontrollers, and caches of 256 methods and 64 constants, which a Rails app does not fit. `host-bundler.rb` raises them with `MRB_METHOD_CACHE_SIZE` and the like. `MRB_HIGH_PROFILE` of mruby has no effect, since PicoRuby defines `MRB_BASELINE_PROFILE`, which `mrbconf.h` reads first.

`host-bundler.rb` sets `MRB_CALL_LEVEL_MAX` to 10000. mruby's default of 512 calls is less than the depth of a Rails request that renders nested HTML with herb, and CRuby allows about 10000. 512 also keeps calls that nest through C from running off the machine stack, so the build defines `MRB_USE_C_STACK_CHECK`, and `picoruby-posix-native` sets the limit at boot to the stack size `getrlimit` gives (at most 256 MB) less 1 MB. A call that passes either limit raises `SystemStackError`.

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

[examples/build_config/host-bundler.rb](examples/build_config/host-bundler.rb) is the build config of `bundle picoruby build` and a starting point for one of your own. [mrbgems/README.md](mrbgems/README.md) says which built-in gems it leaves out or replaces and why.

## Tests

```
rake test
```

With `PICORUBY` unset, each task first runs `rake picoruby`, which builds PicoRuby at `PICORUBY_REVISION` in `test/cache/picoruby/<revision>` as `bundle picoruby build` does, and runs the tests with that binary. The build is made once and reused: `rake picoruby` builds only when an input of it differs, as described under "Building PicoRuby". `rake test` runs `test:static`, then `test:compile`, then the others side by side, and `test/core/run.rb` and `test/stdlib/run.rb` run as many of their tests at a time as there are processors, or `JOBS`. The output has the order of the list. `rake picoruby:clean` removes the builds of other revisions under `test/cache/picoruby`. `PICORUBY=<binary> rake test` runs the tests with another binary. Files the tests generate go to `test/generated`; `tmp` is for investigation probes.

| Task | What it checks |
| --- | --- |
| `rake test:static` | Checks every Ruby file without running it, before anything is built: it parses, has no comment, and each test is in the list of its suite. RuboCop runs with the cops of `Lint` on the files for CRuby. A line that is meant as it is has an entry in `test/static/allowed.txt`, `<file> \| <cop> \| <line> \| <reason>`, and an entry that nothing needs fails |
| `rake test:compile` | Compiles every file that runs on PicoRuby with the `mrbc` of the build, and checks that it refuses the fixtures that are broken on purpose |
| `rake test:build_inputs` | Checks that each input of the build of PicoRuby, and of what `tools/linux_verify.rb` keeps, asks for a new one when it differs, and that a file time alone does not |
| `rake test:core` | Runs each test in `test/core`, those of the core classes, the standard library and the C extensions, as `test:stdlib` does |
| `rake test:stdlib` | Runs each test in `test/stdlib` on CRuby and PicoRuby, and checks that both exit 0, print no `NG` line and the same standard output, and that every name in `<name>_methods.txt` is checked |
| `rake test:frameworks` | Runs the minitest, test-unit and rspec samples in `test/frameworks` on CRuby and PicoRuby, and checks that the result of each test, the summary line and the exit status match |
| `rake test:prefix` | Runs `bundle picoruby install` into a temporary directory and `ruby`, `gem` and `bundle` of it, with a `PATH` whose CRuby fails when it is started. It needs the network |
| `rake test:sinatra` | Starts the Sinatra app in `test/sinatra` on CRuby and on PicoRuby, runs `sinatra_probe.rb` against each, and checks that the two outputs match after the normalization described under "Sinatra" |

`rake test:bundles` runs `bundle install` on each `Gemfile`, one after another, before the tasks that need it. Before running `test/core/run.rb`, `test/stdlib/run.rb`, `test/frameworks/run.rb` or `test/sinatra/run.rb` directly, run `BUNDLE_GEMFILE=<Gemfile> bundle install` with `test/core/Gemfile`, `test/core/json_2/Gemfile`, `test/stdlib/bundler_require_fixtures/Gemfile`, `test/frameworks/Gemfile` or `test/sinatra/Gemfile`. Each test in `test/stdlib` is stopped after `RUN_TIMEOUT` seconds (default 120). To run some of them, list their names.

```
ruby test/core/run.rb <name> [<name>...]
ruby test/stdlib/run.rb <name> [<name>...]
ruby test/frameworks/run.rb <framework> [<framework>...]
```

### Tests in `test/core` and `test/stdlib`

`test/stdlib` has the tests of what `picoruby/lib` stands in for: RubyGems, Bundler and `RbConfig`. All others are in `test/core`. A test consists of the following files. Adding `<name>` to `NAMES` in the `run.rb` beside it makes the task run it.

| File | Contents |
| --- | --- |
| `<name>_test.rb` | After `require_relative "check"`, a series of `check(label, expected) { ... }`, `check_raises(label, klass, message)` and, in `test/core`, `observe(label) { ... }`, which prints the value or the exception for the comparison of the two outputs, ending with `check_finish`, which prints the number of checks. A test that does not reach it, or has none, fails. Prints `ok <label>` on a match and `NG <label>: ...` otherwise |
| `<name>_methods.txt` | The names of the methods and classes checked, one per line. CRuby's output needs an `ok` line whose label starts with that name as its first word. A list of a CRuby library's API is written by `dump_methods.rb`; a list of the behaviors one fix changes is written with its test |
| `<name>_unsupported.txt` | Names from `<name>_methods.txt` that PicoRuby cannot match, as `<name>: <reason>`. These names need no `ok` line |

The tests expect UTF-8, so `run.rb` starts both in `C.UTF-8` when the locale is another one. Values that vary by OS or machine are printed rather than written as expected values. `run.rb` compares CRuby's and PicoRuby's output line by line.

`ruby test/stdlib/dump_methods.rb [<dir>]` writes `rubygems_methods.txt`, `specification_methods.txt`, `rubygems_constants_methods.txt` and `rbconfig_methods.txt` from the running CRuby into `test/stdlib`, or into `<dir>`.

`run.rb` writes the files of `.bundle/picoruby` for `bundler_require_fixtures/Gemfile` into `test/generated/stdlib`, as `bundle install` does for an app. PicoRuby loads `test/stdlib/setup.rb` before each test, which boots from there and sets up that bundle. The `bundler_require` test runs `Bundler.require` over the gems of that `Gemfile`: CRuby's Bundler on CRuby, and `picoruby/lib/bundler/setup.rb` on PicoRuby.

`json_common` runs its script in a child interpreter (`RbConfig.ruby` on CRuby, `PICORUBY` on PicoRuby), so that `json/common` is the first json file the process requires. `sqlite3` runs the sqlite3 gem 2.11.0 on both.

`json` and `json_common` run against json 3.3.2, the default gem of CRuby 4.1.0. `json_2`, `json_common_2` and `json_add` run the same files, and `json_add_test.rb`, against the json 2 of `test/core/json_2/Gemfile`, since json 3 has no `json/add` and many apps still lock json 2. On CRuby these call `gem "json", <version>`; on PicoRuby `setup.rb` puts the gem's `lib` in front of the load path. `JSON_2_VERSION=2.21.2 PICORUBY=<binary> ruby test/core/run.rb json_2 json_common_2 json_add` runs them against another installed version. The method lists are `json_methods.txt` for json 3 and `json_2_methods.txt` for json 2, written by `dump_methods.rb`.

`fiddle` and `ffi` run only on a PicoRuby that defines `FiddleNative` and `FFINative`, which need libffi. On any other, `run.rb` prints `SKIP <name>: <reason>` in place of `PASS` or `FAIL`, and the task still exits 0. `REQUIRED_CONSTANTS` in `run.rb` names the constant and the reason.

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

## Not checked yet

| | macOS 27 on arm64, clang | Linux x86_64, gcc |
| --- | --- | --- |
| `bundle picoruby build`, with the OpenSSL of Homebrew on macOS | Checked | Checked |
| `bundle picoruby install` into the versions of rbenv, then `bundle install`, `bin/rails db:prepare`, `server` and `test` in the example app | Checked | Checked without rbenv |
| `rake test` and `rake picoruby:verify` | Checked | Checked, also without `LANG` and right after a clone |

Not checked: macOS on x86_64, Linux on arm64, and the example app on Linux after `d8669c8`.

## Tools

To find what takes time, measure with `tools/rack_benchmark.rb`, find the function and the line with `tools/profile.rb`, change one thing, build, and measure the two binaries in turn several times. Compare the smallest times: on a shared machine the same binary varies by 30%. Take a change back when it does not show.

| Script | What it does |
| --- | --- |
| `PATHS=/posts,/posts.json REQUESTS=200 bundle picoruby exec bin/rails runner <here>/tools/rack_benchmark.rb` | In a Rails app, prints the CPU time of a request to each path without a server: the median and five measurements |
| `PICORUBY=<profile build> ruby tools/profile.rb [--from-start] [--top <n>] [--lines <function>] -- <command>` | Runs the command, takes a sample of the running C function each millisecond of CPU time and prints the share of each, and of each source line of one function. Samples begin when the program sets `ENV["PROFILE_ON"]`, as `rack_benchmark.rb` does after its warm-up, or with `--from-start` at the start. Linux only |
| `tools/linux_verify.rb [<commit>]` | Builds a commit and runs every test and `picoruby:verify` on it in an empty environment, with a CRuby of its own. Linux only. The verify-linux skill says how to report it |
| `tools/rb_api.rb defs\|calls\|call-names\|gvars\|consts <file-or-dir>... [-- <name>...]` | Lists, with Prism, the methods a Ruby file defines, the calls it makes, the global variables it reads, writes and aliases, or the qualified constants it names, limited to the names after `--` (for `consts`, the names that start with one of them). A directory stands for every `.rb` file under it |
| `tools/api_gap.rb <cruby-api> <picoruby-api> <source>...` | For each method name in CRuby's API list that the sources call, prints whether PicoRuby's list has it too, CRuby's owners, and the number of calls with the first one |
| `tools/native_gems.rb <app>...` | Lists the gems in each app's `Gemfile.lock` that have C extensions or a platform |
| `tools/testunit_faults.rb <log> [<marker>]` | Groups the failures, errors and omissions in test-unit output by cause. With a marker, reads the section of the log from that line to the next line starting with `-- ` |
