---
name: close-gap
description: Close one difference in behavior between PicoRuby and CRuby that a RubyGem or an app fails because of. Requests such as "X does not work on PicoRuby", "the result differs from CRuby", "a NoMethodError/NameError only on PicoRuby", or in Japanese 「PicoRubyだとXが動かない」「CRubyと結果が違う」. The steps from showing the difference in output, finding the line that causes it, choosing where the fix belongs, fixing it with a test, to passing the whole suite and committing.
---

# Close one difference from CRuby

The goal is to close one difference that a RubyGem or an app fails because of, for every RubyGem that meets it. Follow CLAUDE.md for the rules and "Tests" in DEVELOPMENT.md for the tests.

`<home>` is `test/generated/ruby`, the directory with `ruby`, `gem` and `bundle` of PicoRuby that `rake picoruby_home` makes.

## 1. Show the difference in output

Write a minimal probe in `tmp/` and run it on CRuby and PicoRuby. A probe that loads RubyGem packages gets a `Gemfile` beside it and `bundle install` with each of the two.

```
ruby tmp/<probe>.rb
PATH="$PWD/test/generated/ruby/bin:$PATH" ruby tmp/<probe>.rb
```

## 2. Find the line that causes it

Follow the sources listed under "Tracing a difference" in CLAUDE.md line by line. Confirm the cause you read with a control experiment that changes one variable only.

## 3. Fix

Go through "How to clear a hurdle" in CLAUDE.md, choose the place from the table under "Where changes go", and fix the mechanism that the difference comes from, without naming the class, method or constant that showed it. When no such fix is found, stop and tell the person who asked. Leave a difference that nothing is known to fail because of.

## 4. Add a test

Add a `<name>_test.rb` to `test/core` that shows the mechanism, and run it alone. What `rails new` makes and uses is in `test/apps` already.

```
ruby test/core/run.rb <name>
```

Take the fix out once and see the test fail.

## 5. Commit

Pass "Before a commit" in CLAUDE.md, then commit. In the commit message body, write what failed, the line that caused it and how far the fix reaches.
