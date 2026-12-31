# picoruby-bundler

## Goal

A generator that turns a RubyGem into what runs on PicoRuby, by mechanical rules, one RubyGem at a time, and keeps doing so while CRuby and PicoRuby change.

- Input: an unmodified RubyGem and the RubyGem packages it depends on, the CRuby at hand (its source and headers) and a revision of PicoRuby.
- Output: code or a binary that runs on PicoRuby.
- The same input gives the same output to the last byte, whenever it is made. Nobody decides or touches up anything in between.
- It works when the program gives the same output and exit status as on CRuby. A standard Rails app is the main measure.

## Never

- Write the name of a particular RubyGem, class, module, method, constant, C function or line of PicoRuby in the generator or its settings. Read names from the input. There are no exceptions, and no list of exceptions.
- Define, redefine or make up for a class, a method or a function of CRuby by hand. They go on changing, so this never ends.
- Replace lines in the source of PicoRuby or mruby, or patch an installed RubyGem.
- Skip, narrow or loosen a check to make it pass.

When no mechanical rule is found, stop and tell the person who asked. Do not fill the gap by hand.

Calling a method in the ordinary way is no violation.

## RubyGem and mrbgem

They are different things. A RubyGem is a package of CRuby. An mrbgem is a part of mruby or PicoRuby that is compiled into the binary. Always write which one is meant, and never "gem" alone.

## Checks

`ruby test/run.rb` runs all, with the `ruby` that is the CRuby at hand.

| Check | What it asks | File |
| --- | --- | --- |
| A | No hand-written file here defines, changes or lists what CRuby has, names a RubyGem that Apps uses, or replaces a line of PicoRuby. A word that CRuby's library also uses for a variable or a value is no evidence | `test/names/check.rb` |
| B | The same input gives the same bytes twice | `test/repeat.rb` |
| C | A class, a method and a C function with random names, added to the source of CRuby, work on PicoRuby with nothing changed here, and PicoRuby is what runs the program | `test/unknown.rb` |
| Apps | An app that `rails new` makes behaves as on CRuby, and PicoRuby is what runs it | `test/apps/run.rb` |

- Nothing else starts until check A passes.
- A check that cannot pass yet fails. It is not skipped.
- Check A reads every file here, itself included. `ruby test/names/check.rb <directory>` applies it to another checkout.
- The checks call `bin/generate <directory of RubyGem files> <source of CRuby> <source of PicoRuby> <revision of PicoRuby> <output directory>` with the CRuby at hand and run `bin/ruby` of the output directory. The directory has every RubyGem that is needed, as published and as source, so the generator needs no network for them. The sources are used as they are in the directories, which can differ from the release and the revision.
- Apps gives the versions that CRuby used for the same scenario. The versions are found at each run and are not kept here.
- The output runs where only the system, the output and the work directory exist. CRuby and the sources are not there. A file that is needed at run time has to be in the output.
- C and Apps give a copy of PicoRuby with a C function of a random name added, which counts the steps of its interpreter for each process and stops it when told. The process that is started as `bin/ruby` has to run the program itself, on that PicoRuby. A wrapper has to `exec`.
- The checks catch mistakes, not every trick. People and Claude read the diff of each stage.
- `PICORUBY_REVISION` chooses the revision, else the newest is taken. `CRUBY_SOURCE` chooses the source, else that of the running version is fetched. `CHECK_CACHE` chooses where they are kept, else a temporary directory outside the repository. The sandbox needs Linux with `unshare` and `nsenter`.

## Work

- Write tools in Ruby or Shell. Write no comments in code. Reasons go in the commit message.
- Read code structure with Prism.
- Send no pull request, issue or comment to PicoRuby or mruby. Open a pull request here only when asked.
- Report what was confirmed apart from what is assumed, and failures as they are.
