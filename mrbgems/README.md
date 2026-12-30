# The mrbgems

`examples/build_config/host-bundler.rb`, the build config of `bundle picoruby build`, adds these mrbgems to PicoRuby. Each closes a difference from CRuby in the mechanism that it comes from. None adds or replaces a method for one class at a time, so a class, a method or a constant that PicoRuby lacks is missing.

| mrbgem | Gembox | What it does |
| --- | --- | --- |
| `picoruby-core-gaps` | `cruby-core` | Corrections of the VM and the compiler |
| `picoruby-frame-native` | `cruby-core` | CRuby's labels in a backtrace, and the bindings of the running frames |
| `picoruby-cruby-api` | `cruby-core` | CRuby's C API, for the C extensions of RubyGem packages |
| `hal-task-poll` | `cruby-posix` | A scheduler that waits for file descriptors while no thread can run |
| `picoruby-thread-inside-c` | `cruby-posix` | The other threads run while a C function of an extension waits |

## Built-in mrbgems that are left out or replaced

`mruby-regexp`, which mruby ships, takes the place of `picoruby-regexp`, and `mruby-socket` that of `picoruby-socket`. The gemboxes add the two. `host-bundler.rb` takes these out of what `default.rb` of PicoRuby has:

| mrbgems | Reason |
| --- | --- |
| `picoruby-regexp`, `picoruby-regexp-ext`, `picoruby-string-grapheme` | They are `picoruby-regexp` or depend on it |
| `picoruby-net-http`, `picoruby-net-ntp`, `picoruby-net-mqtt`, `picoruby-net-websocket`, `picoruby-drb` | They depend on `picoruby-socket` |
| `picoruby-rubygems`, `picoruby-date`, `picoruby-strscan`, `picoruby-sqlite3`, `picoruby-yaml`, `picoruby-prism`, `picoruby-openssl`, `picoruby-digest`, `picoruby-zlib`, `mruby-stringio` | `require` would take them instead of the library of CRuby or the RubyGem of that name |
| `picoruby-bin-picoirb`, `picoruby-dfu`, `picoruby-rapicco`, `picoruby-shell`, `picoruby-bin-r2p2` | They depend on one of the above |

`require` of such a library loads what CRuby loads: the Ruby files of the RubyGem and the extension that its `extconf.rb` builds.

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

An extension that calls `rb_thread_call_without_gvl` waits inside a C function. `Thread.__run_others` of `picoruby-thread-inside-c` runs the other threads there, on top of the one that waits.

## C extensions of RubyGem packages

### How one is built

`lib/bundler/picoruby/extensions.rb` runs the `extconf.rb` of the RubyGem unchanged on CRuby and then `make`. `RUBYOPT=-rpicoruby_target` loads a file that changes the keys of `RbConfig` that name the headers, the library and the suffix of an extension, `mrbso`. The headers are those of the CRuby that runs. `headers.rb` writes changed copies of a few of them in front: where a macro reads the memory of an object, it calls a function of `picoruby-cruby-api`. The build of PicoRuby stops when a rule for that finds nothing.

`functions.rb` reads the prototypes of these headers. `methods.txt` has the functions that equal a method, and `src` the others. Each function that the headers declare and neither of the two has becomes one that raises `NotImplementedError` with its name. `CRubyApi.exports` lists the functions that are there. `extensions.rb` makes from it the library that `have_func` links with, and `bundle picoruby doctor` compares it with what an extension calls.

A digest of the changed headers, the platform and the names of the functions names the directory in which built extensions are kept, so a PicoRuby with another C API builds them again.

### How one runs

`require` finds `<name>.mrbso` through `extensions.rb` in `mrblib`, and `load.c` opens it and runs its `Init` function. A `VALUE` is an integer tagged as CRuby tags it, and differs from an `mrb_value`. An Integer or a Float that mruby keeps in an object is passed as that object, so that the GC sees it.

CRuby's GC scans the C stack for what an extension keeps in a variable. mruby keeps all that a C function made until that function returns to Ruby. When it has made more than 4096 objects, `collect` in `cruby_api.c` scans the stack of the call and lets go what no word of it names. A build with `MRB_GC_STRESS` does so each time.

mruby's GC has no mark function for a data object. `cruby_api.c` runs the `dmark` of an extension at the end of each call from Ruby, after a block of C code and in `collect`, and keeps what it marks in a hidden instance variable.

`rb_thread_call_without_gvl` runs the function on a thread of the system while the other threads of PicoRuby go on.

A trace point is not supported: to enable one for a raise raises `NotImplementedError`.
