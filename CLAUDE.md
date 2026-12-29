# picoruby-bundler

Usage is in README.md; the layout and the shape of tests are in DEVELOPMENT.md. Read both in full before starting work. How the mrbgems work is in mrbgems/README.md; read the sections of the ones you change.

## Goal

Grow the mruby ecosystem, with the gems that exist for CRuby as its entrance. Find what stops those gems on PicoRuby and lower each hurdle in the place where it helps the most programs, so that both the gems and PicoRuby come close to running unmodified and PicoRuby itself stays small.

A standard Rails app is the main measure: it uses most of CRuby's standard library and meets every kind of hurdle found so far. The bar is that the gem or app works: the same return values, output, exception classes and exit status as CRuby. The wording of an error message may differ.

Fix a difference when a gem, an app or a test that someone wants to run fails because of it. When nothing is known to fail, record it in an issue, close the issue as not planned, and reopen it when a real failure turns up.

Do not make fixes tailored to a particular gem or framework. Fix the behavior that differs, not the gem that showed it. For example, when `Bundler.require` behaved differently for a gem without a file of its name, do not handle that gem alone; follow every branch of CRuby's `Bundler::Runtime#require` and match each one.

## How to clear a hurdle

Take the first of these that works.

1. **Use what CRuby uses.** The Ruby files of the gem and its C extension, built by its own `extconf.rb`. When the extension meets a gap, close it in `picoruby-cruby-api`, for all extensions.
2. **Make it for PicoRuby.** When no gem depends on the tool or library, make a small one that keeps the way of writing people know and states what it does not support. [picorake](https://github.com/minishibakobo/picorake), which reads Rakefiles, is the model. When other gems depend on it, make it run as it is.
3. **Leave the difference as the specification.** For example, a `String` is in UTF-8 or BINARY only.
4. **Narrow it.** Support the part that gems call, not the whole library.
5. **Fix it where it belongs.** An mrbgem, PicoRuby or mruby, a small gem loaded at run time, or the gem that relies on the behavior. For speed, or for the mruby/c VM, [spinel-mrbgem](https://github.com/minishibakobo/spinel-mrbgem) turns Ruby code into native code.
6. **Record it.** File an issue with the file-gap-issue skill, and add a line to "Known limitations" of README.md when a user can run into it.

- What is not supported raises a clear error. It never gives a wrong result silently.
- Signatures, encryption and HTML sanitizing can be narrowed, but what remains has to be correct.
- Prefer a form that also works on a microcontroller. Boards differ widely, so working at a practical level on a host PC is enough. Speed and fitting a small board are separate work.
- Sockets, processes, databases and other parts made for a PC can stay for a host PC only. Keep them in mrbgems apart from the ones a board can use, so that each group can become a gembox.

## Where changes go

Edit only this repository. Do not patch the checkout of PicoRuby or mruby, or an installed gem. A fix that belongs there is proposed to its repository as a pull request, which is opened only when the owner of this repository asks for it. Until then it is kept as a patch in `upstream`. Such a proposal never blocks work here: take the next step of the order meanwhile, and remove it when the fix has arrived.

| Kind of difference | Place |
| --- | --- |
| How the files of `.bundle/picoruby` are written, or a `bundle picoruby` subcommand | `lib/bundler/picoruby.rb` |
| Which bundle a program on PicoRuby gets | `picoruby/lib/picoruby_bundler.rb` |
| What a program on PicoRuby asks RubyGems or Bundler on CRuby | `lib/bundler/picoruby/*.rb` |
| Bundler, RubyGems or RbConfig behaves differently on PicoRuby | `picoruby/lib/<feature>.rb`, named after CRuby's feature name |
| What RubyGems and Bundler do in a directory of `bundle picoruby install` | `picoruby/prefix/rubygems/defaults/mruby.rb` |
| A `ruby` command line that a program on PicoRuby starts runs differently | `picoruby/bin/ruby.rb` |
| A C extension calls a function of CRuby's C API that is missing or behaves differently | `methods.txt` of `picoruby-cruby-api` when the function equals a method, else its `src`. The check goes in `test/extension` |
| How a C extension is built, or what `bundle picoruby doctor` says of it | `lib/bundler/picoruby/extensions.rb` |
| Any other CRuby standard library, or core class or method is missing or behaves differently | The place that "How to clear a hurdle" gives. An mrbgem goes in `mrbgems/` |
| The VM semantics or the compiler differs, and a gem or an app fails because of it | `corrections.rb` of `picoruby-core-gaps` |
| A built-in gem's C code differs, or nothing is known to fail | An issue in this repository, filed with the file-gap-issue skill. A test here that it stops is skipped with the reason and `#<number>` in `unsupported.txt` |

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

## Before a commit

- Run the whole suite with `rake test`, and `rake picoruby:verify` after a change of `mrbgems`, the build config or the build. The only SKIPs allowed are those with a reason in `unsupported.txt`.
- Write no comments in code. Put the reasons in the commit message body. `rake test:static`, a part of `rake test`, checks this and what RuboCop's `Lint` finds in the files for CRuby. An intended line gets an entry with its reason in `test/static/allowed.txt`; do not turn a cop off.
- Write development tools in Ruby. Read code structure with Prism.
