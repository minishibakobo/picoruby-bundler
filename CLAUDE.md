# picoruby-bundler

Usage is in README.md; the layout and the shape of tests are in DEVELOPMENT.md. Read both in full before starting work.

## Goal

Grow the mruby ecosystem, with the gems that exist for CRuby as its entrance. Find what stops those gems on PicoRuby and lower each hurdle in the place where it helps the most programs, so that both the gems and PicoRuby come close to running unmodified and PicoRuby itself stays small.

A standard Rails app is the main measure: it uses most of CRuby's standard library and meets every kind of hurdle found so far. The bar is that the gem or app works: the same return values, output, exception classes and exit status as CRuby. The wording of an error message may differ.

Do not make fixes tailored to a particular gem or framework. Fix the behavior that differs, not the gem that showed it. For example, when `Bundler.require` behaved differently for a gem without a file of its name, do not handle that gem alone; follow every branch of CRuby's `Bundler::Runtime#require` and match each one.

## How to clear a hurdle

Take the first of these that works.

1. **Make it for PicoRuby.** When no gem depends on the tool or library, make a small one that keeps the way of writing people know and states what it does not support. [picorake](https://github.com/bash0C7/picorake), which reads Rakefiles, is the model. When other gems depend on it, make it run as it is.
2. **Leave the difference as the specification.** For example, a `String` is in UTF-8 or BINARY only.
3. **Narrow it.** Support the part that gems call, not the whole library.
4. **Fix it where it belongs.** An mrbgem, PicoRuby or mruby, a small gem loaded at run time, or the gem that relies on the behavior. For speed, or for the mruby/c VM, [spinel-mrbgem](https://github.com/bash0C7/spinel-mrbgem) turns Ruby code into native code.
5. **Put it in picoruby-polyfill for now**, only to see whether something runs, under the rules of its CLAUDE.md.

- What is not supported raises a clear error. It never gives a wrong result silently.
- Signatures, encryption and HTML sanitizing can be narrowed, but what remains has to be correct.
- Prefer a form that also works on a microcontroller. Boards differ widely, so working at a practical level on a host PC is enough. Speed and fitting a small board are separate work.
- Sockets, processes, databases and other parts made for a PC can stay for a host PC only. Keep them in mrbgems apart from the ones a board can use, so that each group can become a gembox.

## Where changes go

Edit only this repository and picoruby-polyfill (https://github.com/bash0C7/picoruby-polyfill). Do not patch the checkout of PicoRuby or mruby, or an installed gem. A fix that belongs there is proposed to its repository as a pull request, which is opened only when the owner of this repository asks for it. Until then it is kept as a patch in `upstream`. Such a proposal never blocks work here: take the next step of the order meanwhile, and remove it when the fix has arrived.

| Kind of difference | Place |
| --- | --- |
| How the files of `.bundle/picoruby` are written, or a `bundle picoruby` subcommand | `lib/bundler/picoruby.rb` |
| Which bundle a program on PicoRuby gets | `picoruby/lib/picoruby_bundler.rb` |
| What a program on PicoRuby asks RubyGems or Bundler on CRuby | `lib/bundler/picoruby/*.rb` |
| Bundler, RubyGems, RbConfig or the Rack handler behaves differently on PicoRuby | `picoruby/lib/<feature>.rb`, named after CRuby's feature name |
| A `ruby` command line that a program on PicoRuby starts runs differently | `picoruby/bin/ruby.rb` |
| Any other CRuby standard library, C extension, or core class or method is missing or behaves differently | The place that "How to clear a hurdle" gives. An mrbgem goes in `mrbgems/` |
| The VM semantics or the compiler differs, and a gem or an app fails because of it | `corrections.rb` of `picoruby-core-gaps` |
| A built-in gem's C code differs, or nothing is known to fail | An issue in picoruby-polyfill, filed with its file-gap-issue skill. A test here that it stops is skipped with the reason and `bash0C7/picoruby-polyfill#<number>` in `unsupported.txt` |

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
- Write no comments in code. Put the reasons in the commit message body. Pass the changed Ruby files to `ruby tools/check_no_comments.rb <file>...` and confirm `0 comments`.
- Write development tools in Ruby. Read code structure with Prism.
