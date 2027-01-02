# picoruby-bundler

## Goal

A generator that turns any RubyGem into what runs on PicoRuby, by mechanical rules, and keeps doing so while CRuby, PicoRuby and the RubyGems change.

- Input: unmodified RubyGem packages, the CRuby that `cruby.pin` fixes (its source and headers) and a revision of PicoRuby.
- Output: code or a binary that runs on PicoRuby.
- The same input gives the same output to the last byte, whenever it is made. Nobody decides or touches up anything in between.
- The result is that standard Rails, unmodified and unpatched, works and can be used: the same output and exit status as on CRuby. A check that passes or a count that grows is not a result.

`cruby.pin` is the one place that has the version and the revision of CRuby, and the generator and the checks read it there. "The CRuby at hand" below is this CRuby. When the source given or the CRuby that runs the generator is another one, it stops and says both. To take a new CRuby, change `cruby.pin` and generate again: no rule is touched. The pin keeps the output the same to the last byte. It is no reason to list classes or methods.

`picoruby.pin` has the place and the revision of PicoRuby in the same way. `PICORUBY_REVISION` takes another one for a check.

## Why

Classes, methods and RubyGems used to be fixed by name. Each new version brought more to fix, and it never ended. The generator exists to stop that.

The reason it never ended is this:

- What a method does is written in the source of CRuby or of the RubyGem, and that source keeps changing.
- Behavior written by hand is a copy of that source on the day it was written. When the source changes, the copy goes out of date silently: it raises no error and returns another result.
- What a rule makes from the source at hand follows the source. Making it again is enough.

So the question about any line here is not whether it works today or how long it is. It is whether it follows by itself when CRuby changes.

When something stops, the function that stopped is rarely the cause. The converted code met the VM in the wrong way one level below, in how a value lies in memory or how a call is made. Writing the function that stopped passes that one and leaves the cause, and the next function of the same shape stops too. Put the level below right and all of the same shape work.

- One name written to get past a stop leads back there.
- At a stop, look for the rule that holds for everything of the same shape. When there is none, say what is missing and stop. Do not fill the gap by hand.

## Parts

The generator has two parts, and both are the generator itself.

1. The rules, in `bin/` and `lib/`. They read the source and the headers at hand and make the output. Every class is treated the same way. Telling classes apart by the number of a type, a table or a setting is the same as naming them.
2. The fixed definition, in `fixed/`. It is how the C API of CRuby meets the VM of PicoRuby, where neither source says it and no class or RubyGem changes it: the marks of values, defining and calling methods, blocks, exceptions, GC, and the lowest openings to the content of a value whose kind the name in the C API itself tells (where it is, how long it is, how it is allocated).

A thing may be written in `fixed/` only when both hold:

- (a) Neither source tells it. That the mark of `nil` in CRuby and the mark of `nil` in PicoRuby mean the same is written nowhere, so a person decides it once.
- (b) It stays the same when classes, methods and RubyGems are added. So it cannot go out of date in the way above.

Both sides keep a String and an Array as a place and a length, so `fixed/` opens the content of these two and of no other kind. For the rest, the rules read in the source of CRuby which method a C function answers for, and C asks that method of PicoRuby. When the source shows no such method, the C function raises an error that says its name.

- What a source tells is made by the rules and is not written in `fixed/`.
- What a method of Ruby or a function of CRuby does is written in neither part. It is generated from the source of CRuby.
- The output may open a class or a module of PicoRuby again when it runs, String and all others, and add or replace methods. One rule for all classes, read from the sources, decides which methods, and no list of classes or methods does. What a method does is generated from the source of CRuby. The source of PicoRuby stays as it is.
- An empty function that only lets things go on is not written. What cannot be made raises an error that says its name.
- Two functions of one name mean that the one written by hand is too much. The link does not choose between them.
- The output has no instructions, compiler, frames or stack of CRuby. PicoRuby compiles and runs all Ruby code. A String, an Array and the other values are PicoRuby's own.
- The C extension of a RubyGem is built with its own `extconf.rb`.

Before writing, ask: does it work with nothing changed when CRuby gains a class or a method tomorrow, or when an unknown RubyGem comes?

### One owner for each class

A class has one kind of content, and its owner is either PicoRuby or CRuby. One rule for all classes decides it from the sources at hand:

1. PicoRuby owns a class when its VM or the C inside it makes an object of the class without `new` of Ruby. Of CRuby's methods, it takes only those that work on such a value. For the others the method of PicoRuby stays, and when there is none, the call raises an error that says its name.
2. Otherwise CRuby owns the class whole, when its allocator and all of its methods work.
3. Otherwise PicoRuby owns it when it has the class itself, as with a class whose methods ask which thread runs, which only PicoRuby knows. When it has none, making an object raises an error that says the name of the class.

- Whether PicoRuby makes an object is read in the source of PicoRuby. Whether a method of CRuby reaches what only CRuby's VM has is asked only for 2 and for the choice of methods in 1 and 3. It never takes a class of 1 away from PicoRuby.
- The owner belongs to the whole tree of classes that share an allocator, subclasses made later included.
- When C calls the allocator of a class that PicoRuby owns, it asks `new` of PicoRuby. There is no second class, hidden class or stand-in.
- Constants and globals such as the standard streams are what the converted `Init_*` assigns.
- One place in `fixed/` raises an error with the name of the class when the side that makes an object is not the owner. It holds for the making on both sides.
- When the sources do not tell this, say what cannot be read and stop. Do not fill it with names.

## Never

- Write in the generator what holds only for a particular RubyGem, class, module, method, constant, C function or line of PicoRuby. The rules read names from the input. `fixed/` uses only names that the public headers of CRuby and PicoRuby at hand declare.
- Define, redefine or make up for a class, a method or a function of CRuby by hand. Only an mrbgem in `mrbgems/` does that, for a feature that PicoRuby lacks.
- Replace lines in the source of PicoRuby or mruby, or patch an installed RubyGem.
- Skip, narrow or loosen a check to make it pass.

Calling a method in the ordinary way is no violation.

## Map

The work is a space of zones with borders. Before writing or running anything, say which zone it is in and which border it crosses. A mistake here is nearly always a thing from one zone seen in another.

```
outside: read, never changed
+-- RubyGems     packages as published, in the directory of RubyGem files
+-- CRuby        its source and headers, and the library installed with it
+-- PicoRuby     its source: VM, compiler, its own values
|   +-- mrbgems  inside PicoRuby, each directory with an mrbgem.rake
+-- tools        the CRuby at hand that runs things, gcc, clang, lean, make, rake

picoruby-bundler: the only place where a hand writes
+-- plugins.rb lib/bundler_picoruby.rb  the entry: what a user meets
+-- bin/ lib/         the rules
|   +-- lib/rules/    the core of a rule in Lean, with the version in lean.pin
+-- mrbgems/          features of Ruby that PicoRuby lacks, each an mrbgem of its own
+-- fixed/            the fixed definition
    +-- side of CRuby      cruby.c ordinary.c shapes.c window.h
    +-- border             seam.h
    +-- side of PicoRuby   picoruby.c
    +-- loader/            written here, lives in mrbgems

work directory: made, then thrown away
+-- cruby/ picoruby/  the build of each
+-- core/             the converted core
+-- published/        RubyGems unpacked, nothing built
+-- built/<name>/     the build of one RubyGem

output: made, then only run
+-- engine/           the program of PicoRuby and core.so
+-- lib/ruby/         the library, and the RubyGems under gems/
+-- bin/              ruby and the commands
```

- **RubyGems** are written for the C API of CRuby. A C extension is built with its own `extconf.rb` and becomes a `.so` that `require` loads at run time. The RubyGem named bundler is here. It is not this project.
- **mrbgems** are written for the C API of mruby. They are compiled into the program when PicoRuby is built and are never loaded by `require`.
- **CRuby** is what the rules read. Its core and its extensions are converted, and its library in Ruby is copied. The CRuby that runs the generator and `extconf.rb` is a **tool** and never enters the output.
- **`lib/rules/`** has the core of a rule: which forms it takes and what it makes of each. Lean proves it and turns it into C, and the generator loads that as an extension of the CRuby that runs it. It is a tool and never enters the output. Reading C and Ruby, files and commands stay in `lib/generator/`. `lib/generator/rules.rb` stops when Lean is another version, when a theorem is not proven or when it rests on an axiom that is not Lean's own.
- In **`fixed/`** no file touches both C APIs. The side of CRuby includes only headers of CRuby, `picoruby.c` only those of PicoRuby, and `seam.h`, which both include, has the types of neither.
- **`fixed/loader/`** crosses a border: it is written in picoruby-bundler and compiled into PicoRuby as an mrbgem. It speaks the C API of mruby only and opens `core.so` at start.
- **`mrbgems/`** is not the generator. Each directory in it is an mrbgem that gives PicoRuby a feature of Ruby which it lacks, written by hand, and every one is built into the PicoRuby of the output. It may open classes of Ruby and name them, which `lib/` and `fixed/` may not. It names no RubyGem and not picoruby-bundler, uses only what PicoRuby offers in public, and builds and passes its tests alone. What PicoRuby cannot do it does not feign: who asks is told no, and a call raises an error with the name.
- **`built/<name>/`** sees itself, `published/` and the tools. It does not see the build of another RubyGem or the output.

- **The entry** is a plugin of Bundler. With the line `plugin "bundler-picoruby", git: "https://github.com/minishibakobo/picoruby-bundler"` in the Gemfile, the end of `bundle install` and `bundle update` starts the generator, and a program that sets up the bundle, as `bin/rails` and what `bundle exec` starts do, goes on in PicoRuby. It runs in the CRuby of the user, calls `bin/generate` in a process of its own and has nothing that a class, a method or a RubyGem needs. All it makes lies in `.bundle/picoruby` beside the Gemfile: `base` is what does not depend on the RubyGems, `work` keeps the builds of the RubyGems, `outputs` has what runs, and only what changed is made again. An output that a process runs on is not deleted. What it cannot do yet stops with its name: a place with a blank in it, an extension of a RubyGem from git or a directory, and options of `bundle config build`. In PicoRuby the bundle is frozen, so `bundle install` and `bundle add` belong to a shell of the user and not to the program.

The borders:

- A thing crosses in one direction: outside, then the work directory, then the output. Nothing made is read again by a tool, except the headers of its own build.
- A place and a time are no input. What is compiled here keeps no place of its source or of the work, and a RubyGem with an extension is built at a place in `/tmp` that the key of its build names, one build at a time, because its own configure writes that place into what it makes. In what was made, a place under `/dev/null` of the same length stands for it, so that nobody can put a library where one is looked for. What a RubyGem makes in the directory of its extension and does not install stays out of the output and is named, and no name of a file decides it.
- The output is written and never read while it is made. A `.so` in it is for PicoRuby, and a CRuby that finds it takes it for its own.
- A tool gets an environment made from nothing (`Zone#enter`), and a clock that always tells the same. What the caller has in `RUBYLIB`, `RUBYOPT`, `GEM_HOME`, `CPATH` or its home directory is another zone.
- A leak is closed by what a zone may see, never by the name of what leaked.

A RubyGem and an mrbgem differ in where they are, in the C API they are written for and in when they enter. Always write which one is meant, and never "gem" alone.

## Checks

`ruby test/run.rb` runs all, with the `ruby` that is the CRuby at hand.

| Check | What it asks | File |
| --- | --- | --- |
| A | No hand-written file here defines, changes or lists what CRuby has, names a RubyGem that Apps uses, or replaces a line of PicoRuby. A word that CRuby's library also uses for a variable or a value is no evidence. In `fixed/`, a name from the public headers at hand is allowed; a name of a function that they do not declare, a RubyGem and a method of Ruby that is defined are not. In `mrbgems/`, what Ruby has may be defined and named; a RubyGem, in words or as a constant, a line of PicoRuby and picoruby-bundler may not. Elsewhere a C file may define a function that the public headers of the system declare and its C library has, which is read at each run and has no name of CRuby in it | `test/names/check.rb` |
| Rules | One rule at a time, in seconds, on small C and Ruby with random names. What needs PicoRuby is linked anew from an output that is there | `test/rules/*.rb` |
| B | The same input gives the same bytes twice, the second time 400 days later | `test/repeat.rb` |
| C | A class, a method and a C function with random names, added to the source of CRuby, work on PicoRuby with nothing changed here, and PicoRuby is what runs the program | `test/unknown.rb` |
| Apps | An app that `rails new` makes behaves as on CRuby, and PicoRuby is what runs it | `test/apps/run.rb` |
| Way in | In a new app with the one line in its Gemfile, `bundle install` makes what PicoRuby runs, the same bytes as `bin/generate` at once. `bin/rails server` answers as on CRuby and PicoRuby is what runs it. A second `bundle install` makes nothing, one more RubyGem is all that is made, and a tool that is missing is named. Pages of errors are compared by Apps | `test/entry.rb` |
| Stand | How far Rails goes on the output, step by step: generate, start, `bin/rails test`, `bin/rails server`, `rails new`, and the app that it made in use (scaffold, `db:prepare`, `bin/rails test`, server). What scaffold makes, the number of tests that run and what the page shows are compared with the app of CRuby. It fails when it stops before the version in `test/stand/standing`, or when a case of `test/rules` that this version kept fails | `test/stand.rb` |

- B, C and Apps do not start until check A passes. Stand does not wait for it: how far Rails goes is a fact that is wanted also when a rule here is broken, and the result of A stands beside it.
- Stand runs where no network but that of the machine to itself exists. The RubyGems that `rails new` asks for are served from the directory that the generator was given. What tries to go outside is counted, and a Stand that counts one fails.
- Stand starts by itself. `.claude/settings.json` has hooks that call `test/watch.rb` after each tool and at the end of each turn. It compares the digest of `bin/`, `lib/`, `fixed/`, `mrbgems/`, `cruby.pin` and `picoruby.pin`, and the `engine/made` of the outputs that it is told of, with the versions that have a result. A result also says which files of `test/` gave it, and when they are others, the version has none. For one that has none it runs `test/stand.rb` in the background on a copy of the files as they are, whoever changed them and with what. It always comes back to the session: how far it goes, where it stops, the exit statuses, the logs, whether that is farther than the version told before, which files differ and what check A says and which cases of `test/rules` fail on the new output. Nothing chooses whether it runs or is shown.
- `ruby test/watch.rb keep` is what runs them, one for each clone, and no person and no Claude starts, chooses or judges a run. The hooks of git start it at each commit and checkout, and `.claude/settings.json` at the start of a session. It runs Stand for each new version. When a version passes and no newer one waits, it runs Apps, C, B and Way in as well, one after the other, and looks for a newer version between them. While `refs/stand/next`, which names commits that are still to come one by one, holds one that the branch does not have, these four wait and the result says that they were not run. They run on the version that has the last. The exit status alone decides. Each result lies in `stand/<digest of the generator>/checks/` in the git directory, with its log beside it, and comes back to the session by itself, one at a time. A hook of a session stays until there is one.
- A session that began before the hooks were written reads none of them. There `ruby test/watch.rb wait 6600` in the background of the main session brings the next result back. It starts a run only when no keeper does.
- `stand/lock` in the git directory lets one generation run at a time, and of the changes made during a run only the newest runs after it. `test/stand.rb` takes the lock itself. Start any other generation or heavy build by hand with `flock "$(git rev-parse --git-common-dir)/stand/lock" <command>`.
- `stand/inputs` in the git directory is JSON with the places that the run needs in this clone: `ruby` (the CRuby at hand), `app`, `made`, `rubygems`, `cruby`, `picoruby`, `revision`, `cache` (`CHECK_CACHE`), `outputs` (directories in which outputs made by hand lie), `lean` (the directory of the `lean` that `lib/rules/lean.pin` names) and, if the work directory is to be kept, `work`. When it is missing, the hook says that Rails was not run.
- `ruby test/watch_test.rb` tests this with a small generator made on the spot, in under a minute.
- A check that cannot pass yet fails. It is not skipped.
- `ruby test/stand.rb <app> <app that CRuby made with rails new> <RubyGem files> <source of CRuby> <source of PicoRuby> <revision of PicoRuby>` generates and goes through the steps of Stand, and `ruby test/stand.rb made <app> <app that CRuby made with rails new> <output directory> <commit>` takes an output that is there. It ends at the first step that fails and writes the result to `stand/<digest of the generator>/result` in the git directory, with the logs beside it. A step passes only with the exit status that it has on CRuby.
- `test/stand/standing` is written by this command only, never by hand, and only for a version that was generated by it, goes as far or farther and passes check A. The first one is taken from an output that is there.
- Check A reads every file here, itself included. `ruby test/names/check.rb <directory>` applies it to another checkout.
- The checks call `bin/generate <directory of RubyGem files> <source of CRuby> <source of PicoRuby> <revision of PicoRuby> <output directory>` with the CRuby at hand and run `bin/ruby` of the output directory. The directory has every RubyGem that is needed, as published and as source, so the generator needs no network for them. The sources are used as they are in the directories, which can differ from the release and the revision.
- Apps compares the body of every answer, error pages too. Only what differs between two runs of CRuby is made alike first: the places of the app and of the RubyGems, the port, tokens and times. A difference that is known stays a failure, and the result says on which page it is. Known on error pages: no underline under the call, names in backtraces without class and block, and frames of functions in C that are missing. For an error in a template the number of the line is one too high, and a message says `for NilClass` where CRuby says `for nil`.
- The checks that the keeper runs ask nothing of any service outside: they run where only the machine itself can be reached, and one that tries to go further fails. `ruby test/gather.rb` is what fetches the RubyGems for Apps, as CRuby installs them and as source, into `CHECK_CACHE`. A person starts it, when newer RubyGems are wanted or one is missing.
- Apps gives the versions that CRuby used for the same scenario. They are the newest in `CHECK_CACHE` and are not kept here.
- The output runs where only the system, the output and the work directory exist. CRuby and the sources are not there. A file that is needed at run time has to be in the output.
- C and Apps build PicoRuby as it is and look at it from outside with `gdb` (`test/outside.rb`), and stop when its source is another one after the generation. The process that is started as `bin/ruby` has to be `engine/picoruby` of the output itself, so a wrapper has to `exec`. A program that turns a loop a random number of times more passes one place in the VM the same number of times more, each process of an app is seen inside the VM, and the server gives no answer while the threads that enter the VM are held. `ruby test/outside_test.rb <output directory>` tests this on an output that is there, with CRuby in the place of PicoRuby as well.
- The checks catch mistakes, not every trick. People and Claude read the diff of each stage.
- `PICORUBY_REVISION` chooses the revision, else the one in `picoruby.pin` is taken. `PICORUBY_SOURCE` chooses the source, else it is fetched. `CRUBY_SOURCE` chooses the source, else that of the pinned version is fetched, and either has to be the one in `cruby.pin`. `CHECK_CACHE` chooses where they are kept, else a temporary directory outside the repository. The sandbox needs Linux with `unshare`, `nsenter` and `gdb`.

## Work

- Write tools in Ruby or Shell. Write no comments in code. Reasons go in the commit message.
- Read code structure with Prism.
- What can be fixed in steps is run by a script: generating, building, starting, checking and the verdict. No Claude stands in between, neither the main session nor a subagent. Claude thinks when a rule is written or put right. A run that the keeper does not know yet is put into a script first, which writes all output and the exit status to files. The main session does not wait for a run with `sleep` or a loop. It does other work that touches no file of the run, or ends its turn. A session that waits reads no correction, so work goes on in the wrong direction, and long output in it is wasted.
- What a hand changed in something generated, as a mark taken out of `ends.o`, is material for finding a cause. It is never given as evidence that something works or is put right. Only an output that the generator made alone is.
- `git config core.hooksPath hooks` once in each clone. The hooks put the result of Stand in the commit message, and `stand: not run` when there is none. A topic branch, whose name begins with `claude/`, and a tag that begins with `back/`, which marks a place to go back to, are pushed at once, so that no commit is lost with its machine. That one is pushed says nothing about whether it works. Any other branch, `main` among them, and any other tag, as that of a release, is stopped without a result. A version that fails may be pushed, and its message says where it stopped. Take the numbers in a report from that file.
- Before each push, read the whole diff again and answer these. What fails is put right first. When an unfinished state is pushed, what fails stands in the commit message.
  1. Does each line added to `fixed/` meet both (a) and (b), and why?
  2. How many functions does each added rule fit? A rule that fits one is the name of that one.
  3. Is behavior or a text that a source has copied by hand?
  4. When either source is written in another way tomorrow, does the output follow or does it stop with a name? It must not give another result silently.
  5. How many lines did `fixed/` and the rules gain or lose? When `fixed/` grew, why can it not be made?
  6. Was it written only to get past a stop?
- At each stage a subagent that knows nothing of the work reads `CLAUDE.md` and the diff alone and answers the same. Check what it finds and put it right. That check A passes answers none of this.
- When a run ends, read the exit status first and then only the lines of the log that are needed. Read the messages that have arrived at each stage.
- Send no pull request, issue or comment to PicoRuby or mruby. Open a pull request here only when asked.
- Report what was confirmed apart from what is assumed, and failures as they are.
