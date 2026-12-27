# The mrbgems

How the mrbgems of this directory work and why they are made that way. What each one is for is in the table under "Layout" in [DEVELOPMENT.md](../DEVELOPMENT.md).

## Built-in gems that are left out, replaced or added to

The regular expression engine of the build is `mruby-regexp`, the gem under `<picoruby>/mrbgems/picoruby-mruby/lib/mruby/mrbgems` that mruby ships, in place of `picoruby-regexp` (the Pike VM in `lib/regex_engine.c`). `host-bundler.rb` deletes `picoruby-regexp` from `gems`, deletes the gems of `default.rb` that depend on it (`picoruby-regexp-ext`, `picoruby-string-grapheme`, which depends on `picoruby-regexp-ext`, `picoruby-date`, `picoruby-strscan` and `picoruby-rubygems`), and adds `mruby-regexp` with `gemdir`. `picoruby-metaprog`, which also depends on `picoruby-regexp`, is in the build only on mruby/c. `require "regexp"` still loads: `picoruby-require` lists the name of each `mruby-<name>` gem of the build as `<name>` in `prebuilt_gems`. `mruby-regexp` has no `\X`, and `MatchData` lacks `byteoffset`, `deconstruct` and `deconstruct_keys`, which `picoruby-regexp` defines; `regexp.rb` of `picoruby-cruby-core` supplies them.

The socket library of the build is `mruby-socket`, from the same directory, in place of `picoruby-socket`. `picoruby-socket` makes `BasicSocket` a subclass of `Object` and `TCPSocket`, `UDPSocket` and `TCPServer` its direct subclasses, has no `IPSocket`, and a class cannot be reopened with another superclass, so CRuby's tree cannot be built on it in Ruby. `mruby-socket` builds CRuby's tree on `IO`. Only `picoruby-net-ntp`, `picoruby-net-websocket`, `picoruby-net-mqtt`, `picoruby-net-http` and `picoruby-drb` depend on `picoruby-socket`; `host-bundler.rb` deletes the five from `gems`, so `picoruby-socket` is not pulled in as a dependency, and adds `mruby-socket` with `gemdir`. `picoruby-socket` itself is not in `gems` when the build config runs, and `MRuby::Gem::List#delete` raises for it. In `default.rb`, `picoruby-mbedtls` comes into the build as a dependency of `picoruby-digest`, `picoruby-openssl` and `picoruby-net-websocket`, which `host-bundler.rb` deletes; `cruby-posix.gembox` adds it, since `picoruby-openssl-ssl` needs it.

`default.rb` initializes at boot built-in gems under the names of CRuby libraries that picoruby-bundler (`rubygems`, `rbconfig`) and the mrbgems here (`date`, `strscan` and `File::Stat`) provide, and `require` takes a gem initialized at boot without looking at `$LOAD_PATH`. `host-bundler.rb` deletes them: `picoruby-rubygems`, `picoruby-rbconfig`, `picoruby-date`, `picoruby-strscan` and `mruby-io-stat`, and `picoruby-yaml`, whose `YAML` takes the place of psych's and reads neither block scalars nor more than one document. `picoruby-date` and `picoruby-strscan` depend on `picoruby-regexp`, whose place `mruby-regexp` takes in this build. It deletes `picoruby-bin-picoirb`, which depends on `picoruby-rubygems` and `picoruby-rbconfig`, `picoruby-dfu` and `picoruby-rapicco`, which depend on `picoruby-yaml`, and `picoruby-shell` and `picoruby-bin-r2p2`, the shell of R2P2, which a program run through picoruby-bundler does not use. `default.rb` initializes `picoruby-logger`, `picoruby-drb`, `picoruby-uri` and `picoruby-net-http` on require (`lazy_init`) and defines `PICORB_REQUIRE_LOAD_PATH_FIRST`, so `require` loads a file of that name on `$LOAD_PATH` before it initializes the gem. `picoruby-uri` stays in the build, and `require "uri"` loads CRuby's `uri` from the standard library directory, which `setup.rb` puts on `$LOAD_PATH`. `host-bundler.rb` deletes `picoruby-logger`: CRuby's `logger` is a bundled gem, on `$LOAD_PATH` only when the lock has it, and without it `require "logger"` raises `LoadError` on PicoRuby as on CRuby.

`Prism` is PicoRuby's own `picoruby-prism`, which calls the parser inside `mruby-compiler` and reads its result with the Ruby files of the prism gem of the same version, from `$LOAD_PATH`. The format of the result changes with the version, so the files of the prism gem in the bundle, or of the one in CRuby's standard library, end with `Invalid serialization` when they are of another version. `bundle install` therefore unpacks `lib` of the prism gem at `PRISM_VERSION` into `.bundle/picoruby`, and `boot.rb` puts it before the gems. An update of `PICORUBY_REVISION` that brings another Prism also changes `PRISM_VERSION` and `PRISM_SHA256`. `require "ripper"` loads `ripper.rb` of `picoruby-prism-native`: `Ripper` is `Prism::Translation::Ripper` of that gem with what CRuby's `Ripper` has and the translation lacks.

`StringScanner` is PicoRuby's own `picoruby-strscan`. That gem depends on `picoruby-regexp`, whose `Regexp` this build does not have, so `picoruby-strscan-mruby-regexp` compiles its files and adds the methods it calls on a `Regexp` and a `String` of `picoruby-regexp`: `Regexp#__smatch` and `String#__binary?`. A gem of PicoRuby that lacks something is supplemented in this way, by an mrbgem that adds to it, and not replaced.

`CRubyFeatures` in `features.rb` of `picoruby-cruby-core` answers a `require` with a block instead of a file. Each mrbgem registers the features it stands for in `mrblib/extension.rb`, such as `CRubyFeatures.register("racc/cparse") { ... }` for the C extension of racc. The block runs at the first `require`. `CRubyFeatures.load_extension` raises `LoadError` when the gem has another version than its extension in the binary.

## Core classes in Ruby

`picoruby-cruby-core` holds, in Ruby, the methods and behavior of CRuby's core classes that mruby and the built-in gems lack, and needs no operating system beyond what those gems do. It is compiled into the binary, so an app does not parse it at boot, and a backtrace shows its methods as core methods. The tests are in `test/core`. `mrbgem.rake` lists the files in the order they are loaded in. `method_owner.rb` moves methods to the class that owns them in CRuby.

An argument that CRuby converts with `to_str`, `to_int` or `to_hash` goes through `CRubyCoreConvert` (`implicit_conversion.rb`), which raises the `TypeError` and `RangeError` of CRuby's `StringValue`, `NUM2LONG` and `NUM2INT`.

`regexp.rb` brings `Regexp`, `MatchData` and `String#split` to CRuby's behavior on a PicoRuby whose `Regexp` is `mruby-regexp`, the engine of picoruby-bundler's `examples/build_config/host-bundler.rb`. It defines `MatchData#bytebegin`, `byteend`, `match` and `match_length`, `byteoffset`, `deconstruct` and `deconstruct_keys` where they are missing, and `named_captures(symbolize_names:)`. It defines `Regexp::FIXEDENCODING` and `NOENCODING`, `Regexp.try_convert`, `Regexp.linear_time?`, `Regexp.timeout`, `Regexp.timeout=`, `Regexp#timeout`, `Regexp#~`, `Regexp#encoding` and `Regexp#fixed_encoding?`. The timeouts are stored and returned; no match is stopped by them. `Regexp.linear_time?` answers from the source: false when it has a backreference, a subexpression call, an absence operator or a conditional. `Regexp#initialize` takes `timeout:`, copies the source String, converts it with `to_str`, and refuses option letters other than `imxunes`. For a pattern with `\X`, `Regexp#options` and `Regexp#encoding` answer from the source as written and its `u` and `n` flags, not from the pattern `\X` expands to; for any other pattern `Regexp#encoding` is the one `mruby-regexp` defines. `\p{Default_Ignorable_Code_Point}`, which `mruby-regexp` does not know, is replaced by its code points. `Regexp#inspect` escapes `/`, `Regexp.escape` and `Regexp.quote` take a Symbol, and `String#split` yields the parts to a block. A `Regexp` is frozen, also one that `Regexp.new` or `dup` makes, and one of a subclass is not.

`Regexp#initialize` replaces each `\X` outside a character class by `CRubyCoreGraphemeBreak::SOURCE`, which `grapheme_break.rb` defines, and `Regexp#source`, `to_s` and `inspect` still show `\X`. `tools/gen_grapheme_break.rb` writes `grapheme_break.rb` from the running CRuby: the code point ranges of `\p{Grapheme_Cluster_Break=...}`, `Extended_Pictographic`, `Regional_Indicator` and `InCB=...`, arranged as `node_extended_grapheme_cluster` of CRuby 4.1.0's `regparse.c` arranges them. The file is required on the first `\X`.

`Hash#fetch` reads the element without calling `[]`, which a subclass may define with `fetch`. `Kernel#warn` prints nothing while `$VERBOSE` is `nil`.

`stringio.rb` makes `StringIO#read` with a length return a BINARY string, as CRuby's does. The rest of `StringIO` is the built-in `mruby-stringio`.

`module.rb` lets a module whose `append_features` calls `super` be included into a singleton class, which `Module#append_features` of mruby refuses, and makes `const_get` and `const_defined?` take a class path that starts with `::` and refuse a malformed path with CRuby's message.

`Symbol#to_s` is `Symbol#name` (`symbol.rb` of `picoruby-core-gaps`), so it returns a frozen String.

A subclass of `Module` gets a `new` that calls `Module#initialize` first, also when its own `initialize` calls no `super`. A module of mruby has no table of methods before that call, and a class that included it did not see the methods defined later.

`copy.rb` gives `clone` the argument `freeze:` and passes it to an `initialize_clone` that the class defines. A frozen object copied by `clone(freeze: false)`, or by a `clone(freeze:)` whose `initialize_clone` the class defines, does not keep its singleton methods.

`set_core.rb` removes the built-in `Set` of `mruby-set`, whose order is that of its hash table, and defines `Set` and `Enumerable#to_set` on a `Hash`, so a `Set` keeps the order its elements were added in, as in CRuby. `Set#instance_variables` leaves out `@hash`, by which psych sees that a `Set` is one of the core.

`picoruby-time-native` is `Time`, in place of the one of `picoruby-time`, which has microseconds and turns a time zone object into an offset. `time_native.c` holds seconds, nanoseconds and what is left below them as a fraction, since CRuby keeps a `Float` exactly: `Time.at(1.7) - Time.at(1)` is 0.7. It has what is called often, `strftime` included. `mrblib/time.rb` has the arguments that take parsing and the zone objects, which answer `utc_to_local` and `local_to_utc` as those of Active Support and tzinfo do. The offset of a local time comes from `localtime_r`. A time in a gap or an overlap of the clock is read as CRuby reads it.

`hash.rb` and `range.rb` replace methods that mruby has in Ruby and that differ. `Hash#delete_if`, `select!` and the like called the `delete` and `[]` that a subclass overrides, and `Range#cover?` of a range answered whether the two overlap.

`marshal.rb` is `Marshal` in CRuby's format, in place of `picoruby-marshal`, which was made for dRuby: that one has no `Struct`, `Range`, `Time` or links, and wrote an integer past 64 bits as another number without an error. The output is the same as CRuby's byte for byte, except for what mruby does not have, such as a String in US-ASCII and nanoseconds.

`coverage.rb` is a `Coverage` that measures nothing and says so on stderr. Many gems require simplecov at the start of their tests, which then run.

`env.rb` hands `ENV` a copy of what it is given. The C code of `picoruby-env` reads up to a null byte, which a part of a longer String does not have at its end.

`zlib.rb` makes the built-in `Zlib::Inflate#inflate` yield its output to a block, which Net::HTTP reads compressed responses with, and gives `Zlib::GzipReader` the `external_encoding:` with which RubyGems opens a gem.

`picoruby-encoding-iconv` gives `String` the encodings other than UTF-8 and BINARY. mruby has a flag for those two only, so such a string is BINARY and has its name in an instance variable, which `force_encoding` sets and `encoding` reads. `encode` goes by way of UTF-8 through `iconv` of the C library, so there are no tables here. `tables.rb` has the names that `iconv` spells otherwise and the few characters on which its tables and CRuby's differ, such as the dash of Shift_JIS. `japanese.rb` makes CP50220, CP50221 and CP51932, which `iconv` lacks, from Windows-31J by arithmetic. `transcoder.rb` does the same for the characters past U+FFFF of GB18030, which the `iconv` of macOS lacks. `iconv` converts some characters for which CRuby raises, such as `¢` to Shift_JIS. Methods that count characters, and regular expressions, read the bytes of such a string: convert it to UTF-8 first, as `File.read(path, encoding: "Shift_JIS:UTF-8")` does.

## The VM, the compiler and the GC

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

`picoruby-scale` replaces what takes time in proportion to the size of the program. A Rails app has hundreds of thousands of objects and more than a hundred load paths:

- `Class#subclasses` of `mruby-class-ext` runs a full GC before it reads the heap. The one here reads the heap without it. While the GC marks, live objects it has not reached look dead, so in that state it reads the heap as `mruby-class-ext` does.
- `Kernel#__require_find` of `picoruby-require` calls `File.expand_path` for each file name on each load path. The one here joins the two and calls `stat`, and skips the load paths without the directory of the name.
- `GC.interval_ratio` starts at 108. mruby starts at 200, where the heap fills before a generational collection is due, and each time it fills mruby runs a full GC once a tenth of the heap may be garbage.

## Parser, errors and backtraces

`PrismNative.parse_errors_format(source, options, format)` calls `pm_serialize_parse_errors_format` and returns `[level, buffer]`, from which `syntax_error.rb` makes the message of a `SyntaxError`. `options` is the String that `Prism.dump_options` of the gem builds. The Prism takes memory from `global_mrb` of `mruby-compiler`, so the function sets it to the calling `mrb_state` for the call and restores it afterwards.

`syntax_error.rb` makes `Sandbox#compile`, and so `require` and `load`, raise `SyntaxError` with CRuby's message for a file that does not parse, where PicoRuby raises `RuntimeError` ("compile failed").

`alias $new $old` compiles to a call of `Kernel#__alias_global_variable`, a correction of the compiler, which has no code for the node. `global_alias.c` of `picoruby-core-gaps` makes `$new` a virtual global variable of mruby, the kind `$~` is, whose getter and setter go to `$old`. Such a getter does not learn the name it is called for, so there is a fixed number of them, 128, and one more alias raises. An alias of `$&` and the like asks the `$~` of the method that reads it.

`FrameNative.bindings` answers a `Binding` for each frame of the running method calls written in Ruby, the innermost first. `Kernel#binding` gives only the caller's.

mruby keeps only the name of the method for each frame of a backtrace, and leaves out the frames of core methods written in Ruby. `src/backtrace_labels.c` includes mruby's `backtrace.c`, whose object `mrbgem.rake` takes out of `libmruby.a`, and puts CRuby's label (`Foo#bar`, `block in Foo#bar`, `<class:Foo>`) in the place of the name. A frame is one of a core method if it is a C function, was compiled into the binary, or comes from a file whose path starts with an entry of `FrameNative.core_paths`. Of the core methods between two frames of the program, the outermost one is shown, at the line of its caller, and before it `each` when the outermost one is a method of `Enumerable`.

## Threads

`Thread`, `Monitor` and the rest of `thread` and `monitor` are PicoRuby's built-in `mruby-task-thread` and `mruby-task-monitor`. `cooperative_io.rb` lets the other threads run while one waits for an IO; it counts the threads with `Thread.__by_task` and waits with `IO.__task_select`, the `IO.select` that blocks, both of `mruby-task-thread`. `thread.rb` names `Monitor` also `Thread::Monitor`, where CRuby has it, and lets `Thread#thread_variable_set` with `nil` delete the variable.

Where a C function lies between the running code and the task scheduler, as in a file that `autoload` loads, `Thread.pass` and the waits of `cooperative_io.rb` do not switch threads; the wait blocks the process until the IO is ready.

`picoruby-thread-inside-c` lets a thread wait inside a block that a C function calls, as Bundler waits for its workers in the block of a `Hash.new`. mruby raises a `ThreadError` there, since a thread has no C stack of its own to be left with. `Thread.__run_others` takes the waiting thread out of the queue of the scheduler and runs one slice of another on top of it, until what it waits for is there. A thread that waits below another cannot go on before that one has finished, so when nothing else can wake the upper one it gets a `ThreadError`. `require.rb` keeps the files being loaded with the thread that loads each. Another thread that requires one waits for it, but for a file that waits for its own.

`nio4r.rb` of `picoruby-gem-engines` empties the pipe that wakes `NIO::Selector#select`. The Ruby code of nio4r reads as many bytes as `stat.size` says, which is 0 for a pipe on Linux, so `select` returned at once from the first wakeup on and the event loop of Action Cable took a whole CPU.

## Files, processes and signals

`PosixNative` has the POSIX functions that no built-in gem of the host build hands to Ruby. `picoruby-posix-native` depends on `mruby-io`, reads `struct mrb_io` and the `MRB_O_*` values from its `include/mruby/io.h`, and defines these module functions. Each raises the `SystemCallError` of `errno` when the call fails.

| Module function | Calls | Returns |
| --- | --- | --- |
| `stat(path)`, `lstat(path)`, `fstat(fd)` | `stat`, `lstat`, `fstat`, and on Linux `statx` with `STATX_BTIME` for the birth time | Array of `dev`, `ino`, `mode`, `nlink`, `uid`, `gid`, `rdev`, `size`, `blksize`, `blocks`, the seconds and nanoseconds of `atime`, `mtime`, `ctime` and the birth time (`nil` where neither `struct stat` nor `statx` gives one), and the `major` and `minor` of `dev` and `rdev` |
| `strerror(errno)` | `strerror` | String |
| `fcntl(fd, cmd, arg)` | `fcntl` | Integer |
| `lseek(fd, offset, whence)` | `lseek` | Integer offset |
| `read_pending(io)` | none: `buf->len` of the IO's `struct mrb_io` | Integer, the bytes the IO has read ahead |
| `take_character(io, at_end)` | none: takes one UTF-8 character out of `buf` | String, or `nil` when `buf` is empty or holds only the start of a character. With `at_end` that start is returned. A byte that begins no character is one by itself |
| `read_ahead(io)` | `read` behind the bytes in `buf` | Integer, the bytes read, 0 at the end, or `nil` when the descriptor has nothing yet |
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

The files in `mrblib` of `picoruby-posix-native` define the methods of `File`, `IO`, `Process` and `Kernel` on these functions. `file_stat.rb` builds `File::Stat`, `File.stat`, `File.lstat`, `File#lstat`, `IO#stat` and the times of `File.atime`, `mtime`, `ctime` and `birthtime` and of `File#atime` and the rest from `stat`, `lstat` and `fstat`. `io_constants.rb` gives `File::Constants` the platform's `O_*` values, leaves out the names the platform lacks, and turns an integer mode back into `mruby-io`'s `MRB_O_*` values where `IO.sysopen`, `IO#initialize` and `IO.popen` take it, since `io_mode_to_flags` in `mruby-io` reads those. It defines `IO::SEEK_DATA` and `IO::SEEK_HOLE` and seeks with them through `lseek`. `io/nonblock.rb` reads and sets `O_NONBLOCK` through `fcntl`. The `wait` family in `io_wait.rb`, `IO#readpartial` and the reads of `cooperative_io.rb` ask `PosixNative.read_pending` how much the IO has read ahead. `IO#getc` of `mruby-io` reads once more when it finds the start of a character, without waiting, so `cooperative_io.rb` takes characters with `PosixNative.take_character` and waits for the rest of one before each `PosixNative.read_ahead`. A regular file has nothing to wait for and keeps the `getc` of `mruby-io`. `Process.spawn` starts the child with `PosixNative.spawn`, which takes `pgroup:`, and `Process.setpgid`, `getpgid` and `getpgrp` call it too.

`Kernel#system` and `spawn` in `process_system.rb` start the command with `PosixNative.spawn` on the descriptors of the parent, after flushing `STDOUT` and `STDERR`, so the output of the command and of the program keep their order and the command reads the parent's standard input.

A child closes the files of the parent from 3 up before it runs the command. Linux has a call for it. Elsewhere `spawn` here and `IO.popen` of `mruby-io` close each number up to the limit of open files, which can be a million on macOS, so both ask `posix_native_sysconf` for the limit, which answers with the highest number that `/dev/fd` lists. `mrbgem.rake` of `picoruby-posix-native` has `mruby-io` compiled with a define that names it in place of `sysconf`.

`io_transcode.rb` of `picoruby-posix-native` converts on reading and writing. It extends only an `IO` that has such an encoding, so the others do not pay for it.

## TLS and encryption

`picoruby-openssl-ssl` is a TLS client over the Mbed TLS that `picoruby-mbedtls` already builds. `src/tls_native.c` defines `TLSNative` and `mrblib/ssl.rb` the classes of the openssl gem on it. The certificate chain, its dates and the host name are checked as Net::HTTP asks. The roots are `SSL_CERT_FILE` or the file of the system. The handshake is TLS 1.2, since the configuration of `picoruby-mbedtls` has no TLS 1.3. `host-bundler.rb` names `include/tls_user_config.h` as `MBEDTLS_USER_CONFIG_FILE`, which Mbed TLS reads after its configuration: servers send records of 16 KB, where the configuration for microcontrollers takes 8 KB, and without `MBEDTLS_HAVE_TIME_DATE` the dates of a certificate are not checked.

`mbedtls_binary.rb` marks what `MbedTLS::Digest` and `MbedTLS::Cipher` return as BINARY, as CRuby marks digests and ciphertexts, so that a slice of them counts bytes. The built-in `digest` and `openssl` are written over these two classes. `digest_arguments.rb` makes them take only a String, or what `to_str` gives, as data and as a key, so that `nil` raises `TypeError` as on CRuby and is not the empty String.

`openssl` is the built-in `picoruby-openssl`, with `OpenSSL::SSL` and `X509::Store` from `picoruby-openssl-ssl` of picoruby-bundler. PicoRuby defines `OpenSSL` at boot, so `openssl_classes.rb` is loaded at boot too. It defines `OpenSSL::Cipher#iv_len=` and the classes of `X509` and `PKey` that gems name, compare with and rescue. Calling `new` of those classes raises `NotImplementedError`.

## C extensions of gems

`thread_safe.rb` and `sidekiq.rb` of `picoruby-gem-engines` define a constant in the module of the gem before its file is loaded, and the file finds it there first: a `RUBY_ENGINE` of `"ruby"`, and a `Ractor` that has only `current` and `main`. `Ractor` itself stays undefined, since Rails and other gems freeze their objects for it when it is there. `unicode_normalize.rb` of `picoruby-cruby-core` does the same for CRuby's `unicode_normalize/normalize.rb`, which keeps its caches with `Ractor.store_if_absent`: the private constant `UnicodeNormalize::Ractor` keeps them for the process.

`picoruby-cruby-api` lets the C extension of a gem compile unchanged into PicoRuby. `include/ruby.h` and the headers in `include/ruby` declare the part of CRuby's C API that the extensions use, and `src/cruby_api.c` implements it on mruby. A `VALUE` there is an integer tagged as CRuby tags it, since C code written for CRuby compares it with `Qnil` and the like, whose values differ from those of an `mrb_value`. An Integer or a Float that mruby keeps in an object is passed as that object, so that the GC sees it. The mrbgem of an extension calls `cruby_api_load(mrb, Init_name)`, which runs the `Init` function of the extension. Its `mrbgem.rake` uses `extension.rb`: `CRubyExtension.unpack` downloads the gem at the version it names from rubygems.org and checks its SHA256, and `CRubyExtension.compile` compiles the C files of the gem unchanged. `gem fetch` is not used, since it reads the index of all gems each time.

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

These are the alternatives to building the extension of herb that were left out: a parser in Ruby repeats more than 40000 lines of C that change with each version, and a serialization between C and Ruby needs code for each of the node and error classes that `ext/herb/nodes.c` and `error_helpers.c` already have.
