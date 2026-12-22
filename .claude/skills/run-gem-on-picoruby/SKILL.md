---
name: run-gem-on-picoruby
description: Use in picoruby-bundler to run a gem, framework, test runner or app on PicoRuby and find every difference from CRuby. Requests such as "make X run on PicoRuby", "get rspec/minitest/test-unit through", "Sinatra/Rails fails on PicoRuby", or in Japanese 「XをPicoRubyで動かしたい」「rspecを通したい」「RailsがPicoRubyで落ちる」. The steps from peeling the gaps one by one and listing them all, to routing each to this repository, picoruby-polyfill or a picoruby-polyfill issue and adding a test that compares the results.
---

# Run a gem on PicoRuby and find its differences

The goal is to list every difference that must close before the gem gives the same result as on CRuby. Do not stop at the first gap; peel them all.

## 0. Prepare

- Run `rake picoruby` in this repository. `<binary>` is `test/cache/picoruby/<revision>/build/host/bin/picoruby` of this repository, where `<revision>` is `PICORUBY_REVISION` in `lib/bundler/picoruby.rb`.
- Let `<dir>` be the directory holding a `Gemfile` with the gem. Add the two lines from "Installing the plugin" in README to that `Gemfile`. To try a change to picoruby-polyfill, point the gem at a local checkout with `BUNDLE_GEMFILE=<dir>/Gemfile bundle config set --local local.picoruby-polyfill <checkout>` and add `branch: "main"` to its line.
- Run `BUNDLE_GEMFILE=<dir>/Gemfile bundle install`, which writes the files of `<dir>/.bundle/picoruby`.

## 1. Run side by side with CRuby

Run the same command with `<dir>` as the working directory, on CRuby and on PicoRuby.

```
BUNDLE_GEMFILE=<dir>/Gemfile bundle exec <command> [args]
PICORUBY=<binary> BUNDLE_GEMFILE=<dir>/Gemfile bundle picoruby exec <command> [args]
```

Write the comparison as a Ruby script in `tmp/` that starts both with `Open3.capture2e(env, *command, chdir: dir)` and puts their output and exit status side by side.

## 2. Peel the gaps one by one

When PicoRuby stops, find the line that causes it with "Tracing a difference" in CLAUDE.md. To move on to the next gap, write a stand-in that avoids only this gap in a wrapper and run again. Repeat until the result matches CRuby.

- Put the wrapper at `tmp/<topic>/<command>`, with the same file name as the original command. Gems can branch on the file name of `$0` (rspec takes the DRb path when `$0` is not `rspec`).
- After its stand-ins, the wrapper does what the original command does (for rspec, `require "rspec/core"` and `RSpec::Core::Runner.invoke`).
- Pass the wrapper's path to `bundle picoruby exec` in place of `<command>`. File paths are looked up before gem command names.

Example (rspec):

| Order | Gap | Stand-in in the wrapper |
| --- | --- | --- |
| 1 | `rescue` does not call `===` on a module | Swap rspec-support's constant for `Exception` |
| 2 | `SecurityError` is missing | Define the class |
| 3 | `ripper` is missing | Put a stub whose `Ripper.sexp` returns nil first on `$LOAD_PATH` |

## 3. Route the gaps

| Gap | Goes to |
| --- | --- |
| How the files of `.bundle/picoruby` are written, or Bundler, RubyGems, RbConfig or the Rack handler on PicoRuby | This repository, following "Where changes go" in CLAUDE.md |
| Any other CRuby standard library, C extension, or core class or method | The close-gap skill in picoruby-polyfill |
| Needs a change to PicoRuby itself or mruby, or a new component | An issue in picoruby-polyfill, filed with its file-gap-issue skill |

## 4. Add a test that compares the results

- For a test runner, put a sample (one passing and one failing test) in `test/frameworks` and add it to `FRAMEWORKS` as described in "Samples in `test/frameworks`" in DEVELOPMENT.md. If gaps sent to issues remain, write the reason and the issue number in `test/frameworks/unsupported.txt`.
- For a library, write tests for each method used: in this repository's `test/stdlib` for Bundler, RubyGems and RbConfig, and in picoruby-polyfill's `test/polyfillability` for the rest. Write the reason and the issue number for methods that cannot match in `<name>_unsupported.txt`.
- For an app that runs as a server, add a script that sends the same requests to both and prints the responses side by side, as `test/sinatra` does. Stop servers after finding their PID with `lsof -nP -iTCP:<port> -sTCP:LISTEN`.
