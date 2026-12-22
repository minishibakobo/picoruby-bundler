# picoruby-bundler

Usage is in README.md; the layout and the shape of tests are in DEVELOPMENT.md. Read both in full before starting work.

## Goal

Use PicoRuby in place of CRuby to run pure Ruby gems without changing them. The bar is the same behavior as CRuby: return values, output, exception classes and messages, and exit status.

Do not make fixes tailored to a particular gem or framework. Treat a difference found through one gem as one instance of its kind, and fix the whole kind. For example, when `Bundler.require` behaved differently for a gem without a file of its name, do not handle that gem alone; follow every branch of CRuby's `Bundler::Runtime#require` and match each one.

## Where changes go

Change only this repository and picoruby-polyfill (https://github.com/bash0C7/picoruby-polyfill). Do not change PicoRuby itself, mruby, or installed gems.

| Kind of difference | Place |
| --- | --- |
| How the files of `.bundle/picoruby` are written, or a `bundle picoruby` subcommand | `lib/bundler/picoruby.rb` |
| Which bundle a program on PicoRuby gets | `picoruby/lib/picoruby_bundler.rb` |
| What a program on PicoRuby asks RubyGems or Bundler on CRuby | `lib/bundler/picoruby/*.rb` |
| Bundler, RubyGems, RbConfig or the Rack handler behaves differently on PicoRuby | `picoruby/lib/<feature>.rb`, named after CRuby's feature name |
| A `ruby` command line that a program on PicoRuby starts runs differently | `picoruby/bin/ruby.rb` |
| Any other CRuby standard library, C extension, or core class or method is missing or behaves differently | picoruby-polyfill, following its CLAUDE.md |
| The VM semantics, the compiler, or a built-in gem's C code differs | An issue in picoruby-polyfill, filed with its file-gap-issue skill. A test here that it stops is skipped with the reason and `bash0C7/picoruby-polyfill#<number>` in `unsupported.txt` |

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

- Run the whole suite with `rake test`. The only SKIPs allowed are those with a reason in `unsupported.txt`.
- Write no comments in code. Put the reasons in the commit message body. Pass the changed Ruby files to `ruby tools/check_no_comments.rb <file>...` and confirm `0 comments`.
- Write development tools in Ruby. Read code structure with Prism.
