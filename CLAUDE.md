# picoruby-bundler

Usage is in README.md; the layout and the shape of tests are in DEVELOPMENT.md. Read both in full before starting work. How the mrbgems work is in mrbgems/README.md; read the sections of the ones you change.

## Goal

Grow the mruby ecosystem, with the gems that exist for CRuby as its entrance. Find what stops those gems on PicoRuby and lower each hurdle in the place where it helps the most programs, so that both the gems and PicoRuby come close to running unmodified and PicoRuby itself stays small.

A standard Rails app is the main measure and comes first: it uses most of CRuby's standard library and meets every kind of hurdle found so far. The bar is that the gem or app works: the same return values, output, exception classes and exit status as CRuby. The wording of an error message may differ.

Fix a difference when a gem, an app or a test that someone wants to run fails because of it. When nothing is known to fail, leave it. An issue is only for what is decided to be fixed.

The work on differences is shared:

- Who uses a gem or an app checks it with `bundle picoruby doctor` and deals with what it reports on their side. It reports what is not set up and the functions that a C extension calls and PicoRuby lacks. It does not see a difference in how Ruby code behaves; running the program on both shows that.
- This repository goes on closing differences by their structure, for all gems, those that stop a standard Rails app first.

Keep no list of differences, in a document or in a test. The tests compare with CRuby what they run.

Do not make fixes tailored to a particular gem or framework. Fix the behavior that differs, not the gem that showed it. For example, when `Bundler.require` behaves differently for one gem, do not handle that gem and do not write the method again; make CRuby's Bundler run as it is.

Never add code that makes up for one class, one method or one constant at a time. Classes and methods go on changing, so a fix that lists names and follows them never ends. Close a difference in the mechanism that it comes from, in a form that names none of them and works for all. When no such form is found, stop and tell the person who asked. Do not fill the gap one by one.

## How to clear a hurdle

Take the first of these that works.

1. **Use what CRuby uses.** RubyGems, Bundler and the standard library of CRuby, the Ruby files of the gem, and its C extension, built by its own `extconf.rb`. When the extension meets a gap, close it in `picoruby-cruby-api`, for all extensions.
2. **Make it for PicoRuby.** When no gem depends on the tool or library, make a small one that keeps the way of writing people know and states what it does not support. [picorake](https://github.com/minishibakobo/picorake), which reads Rakefiles, is the model. When other gems depend on it, make it run as it is.
3. **Leave the difference as the specification.** For example, a `String` is in UTF-8 or BINARY only.
4. **Narrow it.** Let the mechanism cover less than CRuby does. Do not pick classes or methods by name.
5. **Fix the mechanism where it belongs.** An mrbgem here, or a small gem loaded at run time. For speed, or for the mruby/c VM, [spinel-mrbgem](https://github.com/minishibakobo/spinel-mrbgem) turns Ruby code into native code.

When none of these works without going class by class or method by method, stop and tell the person who asked.

- Make what a change here leaves unsupported raise a clear error. PicoRuby itself does not always do so: where it differs from CRuby and nothing here closes the difference, the result can differ without an error.
- Signatures, encryption and HTML sanitizing can be narrowed, but what remains has to be correct.
- Prefer a form that also works on a microcontroller. Boards differ widely, so working at a practical level on a host PC is enough. Speed and fitting a small board are separate work.
- Sockets, processes, databases and other parts made for a PC can stay for a host PC only. Keep them in mrbgems apart from the ones a board can use, so that each group can become a gembox.

## Where changes go

Edit only this repository. Do not patch the checkout of PicoRuby or mruby, or an installed gem. Send no pull request, issue or comment to their repositories, and propose none: close the gap here, by the next step of the order that works.

| Kind of difference | Place |
| --- | --- |
| A `bundle picoruby` subcommand | `lib/bundler/picoruby.rb`, `install` in `lib/bundler/picoruby/install.rb` |
| How the `ruby` of PicoRuby starts, or RbConfig on PicoRuby | `picoruby/ruby.rb` and `picoruby/boot.rb` |
| What RubyGems and Bundler do on PicoRuby | `picoruby/rubygems/defaults/ruby.rb` |
| A C extension calls a function of CRuby's C API that is missing or behaves differently | `methods.txt` of `picoruby-cruby-api` when the function equals a method, else its `src` |
| How a C extension is built, or what `bundle picoruby doctor` says of it | `lib/bundler/picoruby/extensions.rb` |
| Any other part of CRuby's standard library or core is missing or behaves differently | The mechanism that the difference comes from, in the place that "How to clear a hurdle" gives. An mrbgem goes in `mrbgems/`. No code for the one class, method or constant |
| No mechanism is found that closes it for all | Nowhere. Tell the person who asked |
| The VM semantics or the compiler differs, and a gem or an app fails because of it | `corrections.rb` of `picoruby-core-gaps` |
| Nothing is known to fail | Nowhere |

Of the C API, implement only a function that a gem called and was stopped by. Do not keep a function that nothing calls. The build finds the functions that CRuby's headers declare and nothing here defines, and makes each of them raise `NotImplementedError` with its name.

Do not keep in the repository what goes stale with a version of CRuby or of a gem, such as a table, a list of methods or a lock file. Read it from the CRuby that runs, or write it at build time.

## Tracing a difference

- Run the same probe on CRuby and PicoRuby and show the difference in their output before fixing it.
- Follow the source that decides the behavior line by line and find the line that causes it. With `<picoruby>` as the PicoRuby checkout that `rake picoruby` makes in `test/cache/picoruby/<revision>`, the main places are:
  - Ruby parts of PicoRuby's built-in gems: `<picoruby>/mrbgems/<gem>/mrblib`
  - mruby's VM: `<picoruby>/mrbgems/picoruby-mruby/lib/mruby/src/vm.c`
  - PicoRuby's compiler: `<picoruby>/mrbgems/mruby-compiler/src/codegen.c`
- In a control experiment, change one variable only.
- Probes and stand-ins (stubs, swapped constants) used only to investigate one difference go in `tmp/` and are never used as the fix. Tools that also serve other investigations go in `tools/` and are committed.

## Tests

- Every fix comes with a test in the shape described under "Tests" in DEVELOPMENT.md.
- That its own test fails without it is no reason to keep a fix. A gem or an app has to fail.

## Before a commit

- Run the whole suite with `rake test`, and `rake picoruby:verify` after a change of `mrbgems`, the build config or the build.
- Write no comments in code. Put the reasons in the commit message body. `rake test:static`, a part of `rake test`, checks this and what RuboCop's `Lint` finds in the files for CRuby. An intended line gets an entry with its reason in `test/static/allowed.txt`; do not turn a cop off.
- Write development tools in Ruby. Read code structure with Prism.
