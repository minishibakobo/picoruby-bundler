# The mrbgems

`examples/build_config/host-bundler.rb`, the build config of `bundle picoruby build`, adds these mrbgems to PicoRuby. Each closes differences from CRuby without which an app of `test/apps` fails.

| mrbgem | Gembox | What it does |
| --- | --- | --- |
| `picoruby-cruby-core` | `cruby-core` | Methods of CRuby's core classes, in Ruby |
| `picoruby-core-gaps` | `cruby-core` | What Ruby code cannot reach: corrections of the VM and the compiler, and methods in C |
| `picoruby-strscan-mruby-regexp` | `cruby-core` | PicoRuby's `StringScanner` on the `Regexp` of this build |
| `picoruby-frame-native` | `cruby-core` | CRuby's labels in a backtrace, and the bindings of the running frames |
| `picoruby-cruby-api` | `cruby-core` | CRuby's C API, for the C extensions of gems |
| `hal-task-poll` | `cruby-posix` | A scheduler that waits for file descriptors while no thread can run |
| `picoruby-thread-inside-c` | `cruby-posix` | Threads that wait inside a block that a C function calls |
| `picoruby-posix-native` | `cruby-posix` | Processes and files of a POSIX system |

## Built-in gems that are left out or replaced

`mruby-regexp`, which mruby ships, takes the place of `picoruby-regexp`, and `mruby-socket` that of `picoruby-socket`. The gemboxes add the two. `host-bundler.rb` takes these out of what `default.rb` of PicoRuby has:

| Gems | Reason |
| --- | --- |
| `picoruby-regexp`, `picoruby-regexp-ext`, `picoruby-string-grapheme` | They are `picoruby-regexp` or depend on it |
| `picoruby-net-http`, `picoruby-net-ntp`, `picoruby-net-mqtt`, `picoruby-net-websocket`, `picoruby-drb` | They depend on `picoruby-socket` |
| `picoruby-rubygems`, `picoruby-date`, `picoruby-strscan`, `picoruby-sqlite3`, `picoruby-yaml`, `picoruby-prism`, `picoruby-openssl`, `picoruby-digest`, `picoruby-zlib`, `mruby-stringio` | `require` would take them instead of the library of CRuby or the gem of that name |
| `picoruby-bin-picoirb`, `picoruby-dfu`, `picoruby-rapicco`, `picoruby-shell`, `picoruby-bin-r2p2` | They depend on one of the above |

`require` of such a library loads what CRuby loads: the Ruby files of the gem and the extension that its `extconf.rb` builds.

`StringScanner` is PicoRuby's own. `picoruby-strscan` depends on `picoruby-regexp`, so `picoruby-strscan-mruby-regexp` compiles its files and adds `Regexp#__smatch`, which it calls. `StringScanner#captures`, `#named_captures` and `#getch` of a character outside ASCII are missing.

## Core classes in Ruby

`picoruby-cruby-core` is compiled into the binary. `mrbgem.rake` lists its files in the order they are loaded in.

- `features.rb` has `CRubyFeatures`, which answers a `require` with a block instead of a file. `CRubyFeatures.register` names the feature. The block runs at the first `require`. `ripper` is one: it is the translation that the prism gem has. A `require` of a file that another thread is loading waits for it, as on CRuby. PicoRuby alone answers `false` at once, and `bundle install` with its download threads then met a half-loaded file. `load(file, true)` evaluates the file in a module, which Bundler does with a plugin. A name that a file in one of the directories of `$LOAD_PATH` has answered is not searched again, so a gem that comes in front of a library that Bundler has loaded does not load it twice.
- `implicit_conversion.rb` has `CRubyCoreConvert`, by which an argument goes through `to_str` or `to_hash`.
- `cruby_tables.rb`, next to `mrbgem.rake`, asks the CRuby that builds PicoRuby for the names of its encodings and for the characters of `\p{Default_Ignorable_Code_Point}`, which `mruby-regexp` does not know. The tables go into the build directory.
- `encode.rb` converts UTF-8 to UTF-16 or UTF-32. A `String` is in UTF-8 or BINARY only. One in another encoding is BINARY and keeps the name in an instance variable, which `force_encoding` sets. A conversion that is not supported raises `Encoding::ConverterNotFoundError`.
- `marshal.rb` gives `Marshal.dump` of PicoRuby the argument for an IO.
- `range.rb` has `Range#bsearch` for a range of two Integers.

## The VM and the compiler

`corrections.rb` of `picoruby-core-gaps` lists, for a C file of mruby or `mruby-compiler`, lines that decide a behavior and what takes their place. `mrbgem.rake` writes the corrected copy into the build directory and compiles it in place of the original. The checkout stays as it is. The build stops when a line is not in the file exactly once, so an update of PicoRuby that changes the line is seen.

- `BEGIN { }` compiles.
- `alias $new $old` compiles to a call of `Kernel#__alias_global_variable`. `global_alias.c` makes `$new` a virtual variable whose getter and setter go to `$old`. There are 128 of them, and one more raises.
- `ruby2_keywords` marks the hash of the keywords, and a call that spreads it passes keywords.
- `rescue` calls a `===` that the class or module defines.

## Backtraces and bindings

mruby keeps the name of the method for each frame of a backtrace. `backtrace_labels.c` of `picoruby-frame-native` includes mruby's `backtrace.c`, whose object `mrbgem.rake` takes out of the build, and puts CRuby's label in the place of the name, such as `Foo#bar`, `block in Foo#bar` or `<class:Foo>`. Rails reads them.

`FrameNative.bindings` has a `Binding` for each frame written in Ruby, the innermost first. An extension gets them through `rb_debug_inspector_open`.

## Threads

`Thread`, `Queue` and `Monitor` are PicoRuby's own. All threads run on one thread of the system.

`hal-task-poll` is the port of `mruby-task` for POSIX with `poll` in place of the sleep of the idle scheduler. `IOWatch.start(thread, reads, writes)` has a thread woken when one of the descriptors is ready.

mruby raises a `ThreadError` when a thread waits inside a block that a C function calls, as Bundler does for its workers in the block of a `Hash.new`. `Thread.__run_others` of `picoruby-thread-inside-c` runs the other threads there, on top of the one that waits. When nothing can wake that one any more, it gets a `ThreadError`.

## Files and processes

| Of `PosixNative` | What it does |
| --- | --- |
| `spawn(command, in, out, err, pgroup)` | Runs `/bin/sh -c command` on the three descriptors, closes the others and gives the pid |
| `stop_tick` | Stops the interval timer that drives the scheduler. It would stay through `exec` and end the new program with `SIGALRM` |
| `OPEN_FLAGS` | The value of the platform and that of `mruby-io` for each `O_*` |

`process_system.rb` has `Kernel#system`, `Process.spawn` and `Process.exec` on these. `io.rb` refuses to open a file in an encoding other than UTF-8 and BINARY. `File.chown` is in C, and `io/wait` is a feature that is always there. `io_constants.rb` gives `File::Constants` the values of the platform.

## C extensions of gems

`RUBY_ENGINE` is `"ruby"` for programs. PicoRuby's own methods go on seeing `"mruby"` (`engine.rb` of `picoruby-cruby-api`).

### How one is built

`lib/bundler/picoruby/extensions.rb` runs the `extconf.rb` of the gem unchanged on CRuby and then `make`. `RUBYOPT=-rpicoruby_target` loads a file that changes the keys of `RbConfig` that name the headers, the library and the suffix of an extension, `mrbso`. The headers are those of the CRuby that runs. `headers.rb` writes changed copies of a few of them in front: where a macro reads the memory of an object, it calls a function of `picoruby-cruby-api`. The build of PicoRuby stops when a rule for that finds nothing.

`functions.rb` reads the prototypes of these headers. `methods.txt` has the functions that equal a method, and `src` the others. Each function that the headers declare and neither of the two has becomes one that raises `NotImplementedError` with its name. `CRubyApi.exports` lists the functions that are there. `extensions.rb` makes from it the library that `have_func` links with, and `bundle picoruby doctor` compares it with what an extension calls.

A digest of the changed headers, the platform and the names of the functions names the directory in which built extensions are kept, so a PicoRuby with another C API builds them again.

### How one runs

`require` finds `<name>.mrbso` through `extensions.rb` in `mrblib`, and `load.c` opens it and runs its `Init` function. A `VALUE` is an integer tagged as CRuby tags it, and differs from an `mrb_value`. An Integer or a Float that mruby keeps in an object is passed as that object, so that the GC sees it.

CRuby's GC scans the C stack for what an extension keeps in a variable. mruby keeps all that a C function made until that function returns to Ruby. When it has made more than 4096 objects, `collect` in `cruby_api.c` scans the stack of the call and lets go what no word of it names. A build with `MRB_GC_STRESS` does so each time.

mruby's GC has no mark function for a data object. `cruby_api.c` runs the `dmark` of an extension at the end of each call from Ruby, after a block of C code and in `collect`, and keeps what it marks in a hidden instance variable.

`rb_thread_call_without_gvl` runs the function on a thread of the system while the other threads of PicoRuby go on.
