---
name: run-rubygem-on-picoruby
description: Use in picoruby-bundler to run a RubyGem, framework, test runner or app on PicoRuby and find every difference from CRuby that stops it. Requests such as "make X run on PicoRuby", "get rspec/minitest/test-unit through", "Sinatra/Rails fails on PicoRuby", or in Japanese 「XをPicoRubyで動かしたい」「rspecを通したい」「RailsがPicoRubyで落ちる」. The steps from peeling the gaps one by one and listing them all, to routing each to the place in this repository or the report and adding a test that compares the results.
---

# Run a RubyGem on PicoRuby and find its differences

The goal is to list every difference that must close before the RubyGem gives the same result as on CRuby. Do not stop at the first gap; peel them all.

## 0. Prepare

Run `rake picoruby_home` in this repository. It makes `test/generated/ruby`, a directory with `ruby`, `gem` and `bundle` of PicoRuby. Let `<dir>` be a directory below `tmp/` with a `Gemfile` that has the RubyGem. Run `bundle install` there with CRuby, and again with `<repository>/test/generated/ruby/bin` in front of `PATH`.

## 1. Run side by side with CRuby

Run the same command in `<dir>`, once as it is and once with that `PATH`.

```
bundle exec <command> [args]
PATH="<repository>/test/generated/ruby/bin:$PATH" bundle exec <command> [args]
```

Write the comparison as a Ruby script in `tmp/` that starts both with `Open3.capture2e` and puts their output and exit status side by side.

## 2. Peel the gaps one by one

When PicoRuby stops, find the line that causes it with "Tracing a difference" in CLAUDE.md. To move on to the next gap, write a stand-in that avoids only this gap in a file of `tmp/`, load it with `ruby -r`, and run again. Repeat until the result matches CRuby.

## 3. Route the gaps

| Gap | Goes to |
| --- | --- |
| One that this repository can close | The close-gap skill |
| Needs a change to PicoRuby itself or mruby, or a new component | The report to the person who asked, with the code that shows it and the line that causes it. An issue is made when they decide to fix it |

## 4. Add a test that compares the results

Add a `<name>_test.rb` to `test/core` for each mechanism that was fixed, as described under "Tests" in DEVELOPMENT.md. Add no list of RubyGem packages or apps: `test/apps` has only the app that `rails new` makes.
