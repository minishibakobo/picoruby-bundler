# picoruby-bundler

## Goal

A generator that turns any RubyGem into what runs on PicoRuby, by mechanical rules, and keeps doing so while CRuby, PicoRuby and the RubyGems change.

- Input: unmodified RubyGem packages, the CRuby at hand (its source and headers) and a revision of PicoRuby.
- Output: code or a binary that runs on PicoRuby.
- The same input gives the same output to the last byte, whenever it is made. Nobody decides or touches up anything in between.
- The result is that standard Rails, unmodified and unpatched, works and can be used: the same output and exit status as on CRuby. A check that passes or a count that grows is not a result.

## Why

Classes, methods and RubyGems used to be fixed by name. Each new version brought more to fix, and it never ended. The generator exists to stop that.

- One name written to get past a stop leads back there.
- At a stop, look for the rule that holds for everything of the same shape. When there is none, say what is missing and stop. Do not fill the gap by hand.

## Parts

The generator has two parts, and both are the generator itself.

1. The rules, in `bin/` and `lib/`. They read the source and the headers at hand and make the output. Every class is treated the same way. Telling classes apart by the number of a type, a table or a setting is the same as naming them.
2. The fixed definition, in `fixed/`. It is how the C API of CRuby meets the VM of PicoRuby, where neither source says it and no class or RubyGem changes it: the marks of values, defining and calling methods, blocks, exceptions, GC, and the lowest openings to the content of a value whose kind the name in the C API itself tells (where it is, how long it is, how it is allocated).

- What a source tells is made by the rules and is not written in `fixed/`.
- What a method of Ruby or a function of CRuby does is written in neither part. It is generated from the source of CRuby.
- An empty function that only lets things go on is not written. What cannot be made raises an error that says its name.
- Two functions of one name mean that the one written by hand is too much. The link does not choose between them.
- The output has no instructions, compiler, frames or stack of CRuby. PicoRuby compiles and runs all Ruby code. A String, an Array and the other values are PicoRuby's own.
- The C extension of a RubyGem is built with its own `extconf.rb`.

Before writing, ask: does it work with nothing changed when CRuby gains a class or a method tomorrow, or when an unknown RubyGem comes?

## Never

- Write in the generator what holds only for a particular RubyGem, class, module, method, constant, C function or line of PicoRuby. The rules read names from the input. `fixed/` uses only names that the public headers of CRuby and PicoRuby at hand declare.
- Define, redefine or make up for a class, a method or a function of CRuby by hand.
- Replace lines in the source of PicoRuby or mruby, or patch an installed RubyGem.
- Skip, narrow or loosen a check to make it pass.

Calling a method in the ordinary way is no violation.

## RubyGem and mrbgem

They are different things. A RubyGem is a package of CRuby. An mrbgem is a part of mruby or PicoRuby that is compiled into the binary. Always write which one is meant, and never "gem" alone.

## Checks

`ruby test/run.rb` runs all, with the `ruby` that is the CRuby at hand.

| Check | What it asks | File |
| --- | --- | --- |
| A | No hand-written file here defines, changes or lists what CRuby has, names a RubyGem that Apps uses, or replaces a line of PicoRuby. A word that CRuby's library also uses for a variable or a value is no evidence. In `fixed/`, a name from the public headers at hand is allowed; a name of a function that they do not declare, a RubyGem and a method of Ruby that is defined are not | `test/names/check.rb` |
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
