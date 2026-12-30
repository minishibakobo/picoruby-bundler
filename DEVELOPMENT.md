# Developing picoruby-bundler

Where each kind of difference goes, how to trace a difference, and the checks to run before a commit are in CLAUDE.md.

## Layout

This repository is the Bundler plugin `bundler-picoruby`, a RubyGem. The RubyGem ships `plugins.rb`, `lib/`, `picoruby/`, `examples/build_config/` and `mrbgems/`, as listed in `spec.files` of `bundler-picoruby.gemspec`.

| Part | Runs on | In the RubyGem | Role |
| --- | --- | --- | --- |
| `plugins.rb`, `lib/bundler/picoruby.rb` | CRuby | Yes | Provides the `bundle picoruby` subcommands |
| `lib/bundler/picoruby/install.rb` | CRuby and PicoRuby | Yes | Makes a directory with `ruby`, `gem` and `bundle` of PicoRuby, for `install` and for `exec` |
| `lib/bundler/picoruby/extensions.rb`, `build_gem.rb` | CRuby | Yes | Build the C extensions of RubyGem packages for PicoRuby, and compare the functions they call with those it has |
| `lib/bundler/picoruby/build_inputs.rb` | CRuby | Yes | Tells whether PicoRuby has to be built again |
| `lib/bundler/picoruby/spinel.rb`, `build_spinel.rb` | CRuby | Yes | The RubyGem packages of the `:spinel` group: what a build of them depends on, and the mrbgems that spinel-mrbgem writes of them |
| `picoruby` | PicoRuby | Yes | The files of PicoRuby's own in such a directory |
| `examples/build_config/host-bundler.rb` | PicoRuby build | Yes | The build config of `bundle picoruby build` |
| `mrbgems` | PicoRuby build | Yes | The mrbgems that this repository adds to PicoRuby, and the gemboxes `cruby-core` and `cruby-posix` that list them. [mrbgems/README.md](mrbgems/README.md) has each one |
| `test` | CRuby and PicoRuby | No | Runs the same code on CRuby and PicoRuby and compares the results |
| `tools` | CRuby | No | Development scripts |

### The directory of PicoRuby

`bundle picoruby install <directory>` and `bundle picoruby exec` use the same directory, made by `Install.run`. That of `exec` is `.bundle/picoruby/ruby` of the app. It is made again when its `bin/picoruby` is not the binary to run.

| Path in the directory | Contents |
| --- | --- |
| `bin/picoruby` | A copy of the binary |
| `bin/ruby` | A shell script that reads the options of `ruby` (`-I`, `-r`, `-e`, `-w`, `-W`, `-S`, `-v`) and starts `bin/picoruby` with `lib/picoruby/ruby.rb` |
| `bin/gem`, `bin/bundle`, `bin/bundler` | The commands of RubyGems and Bundler |
| `lib/ruby/<version>` | The Ruby files of the standard library, RubyGems and Bundler, copied from the CRuby that runs, with its `rbconfig.rb`, `rubygems/defaults/mruby.rb` of this repository, and the extensions of the RubyGem packages that come with Ruby, built for PicoRuby. `rubygems/defaults/operating_system.rb` stays out: a distributor of CRuby writes it for that CRuby |
| `lib/ruby/gems/<version>` | The default RubyGem packages of that CRuby, and those that are installed |
| `lib/picoruby/boot.rb` | Sets `RUBY_VERSION`, `RbConfig` and `$LOAD_PATH`, and requires `rubygems` |
| `lib/picoruby/ruby.rb` | The main program of `bin/ruby`. Applies the options and `RUBYOPT`, then runs the script as CRuby does: `DATA`, the format of an uncaught error and the exit status |
| `lib/picoruby/build.literals` | The CRuby that made the directory, its version, the path of `rbconfig.rb` and the RubyGem packages that are compiled into the binary |
| `lib/picoruby/build` | What that CRuby runs to build the extension of a RubyGem |

`RUBY_ENGINE` is PicoRuby's own, `mruby`. PicoRuby's Ruby code chooses by it, and `require` never returns when it is another. RubyGems and Bundler name their directories by it, so the RubyGem packages of PicoRuby are apart from those of CRuby also where a setting such as `BUNDLE_PATH` gives both the same place. `RUBY_VERSION` is that of the CRuby, since its `rbconfig.rb` refuses another. `RUBY_DESCRIPTION` starts with `picoruby`.

The path of the directory is its real path, as CRuby's own `RbConfig` has: RubyGems puts the commands of RubyGem packages into `bin` only when their directory, whose real path it takes, is that of `RbConfig`.

RubyGems loads `rubygems/defaults/mruby.rb` at its start. It sets the platform of the RubyGem packages to `ruby`, turns the documentation off, has the commands start `ruby` through `env`, and has the CRuby that made the directory build an extension: `extconf.rb` and `make` run on CRuby, with a `RbConfig` that names the headers and the library of `picoruby-cruby-api`. The result goes where RubyGems expects it and, as RubyGems does, into the `lib` of the RubyGem.

`doctor` asks the Bundler of PicoRuby where the extension of each RubyGem is.

### Building PicoRuby

`plugins.rb` takes the registration of an older version of the plugin away. Bundler registers a plugin under the directory of its version, and refuses the command `picoruby` when the same plugin comes from another directory.

`bundle picoruby build` builds PicoRuby in `.bundle/picoruby/src` of the app. It clones `PICORUBY_REPOSITORY` there with `--filter=blob:none` when the directory is not a git checkout, fetches when `PICORUBY_REVISION` is missing, checks out `PICORUBY_REVISION`, and initializes the submodules in `PICORUBY_SUBMODULES` and theirs with `--depth 1`: the ones the host build compiles (`picoruby-mruby/lib/mruby`, `mruby-compiler` with its Prism, `mruby-bin-mrbc` and `picoruby-machine/lib/estalloc`). It then runs `rake -m -j <processors> -C <source> MRUBY_CONFIG=examples/build_config/host-bundler.rb` with the CRuby that runs Bundler, outside the bundle's environment, so the binary is `<source>/build/host/bin/picoruby`. `<source>/build/build_inputs.json` records what went into the binary, and a build whose inputs are the same is skipped without starting mruby's rake: `BuildInputs` (`lib/bundler/picoruby/build_inputs.rb`) takes the contents, not the times, of the files of `mrbgems` and `examples/build_config`, the revision of PicoRuby and any change in its checkout, the CRuby, the version of the compiler, the variables that the build reads, and the headers and libraries of the system. When only sources differ, they get a new file time and rake builds what depends on them. rake does not see every other change that asks for a new object file, such as a define, so then, and after a build that failed, `<source>/build` is removed first. With `ccache` on `PATH` the compiler runs through it, told to know the compiler by its contents, and what is compiled again is only what differs. `Bundler::Picoruby.binary`, which `bundle picoruby exec` and `bundle picoruby doctor` run, is the binary in `PICORUBY`, else that built binary when it exists, else `picoruby` on `PATH`.

| Build | Directory in `<source>` | Command |
| --- | --- | --- |
| release | `build` | `bundle picoruby build`, or `rake picoruby` here |
| profile | `build-profile` | `bundle picoruby build --profile`, or `rake picoruby:profile` here |
| clean | `build-clean` | `rake picoruby:verify` here, which builds from the start in the C locale, as a container without `LANG` does, and checks that the release binary is the same byte for byte. The result is kept for the same inputs and binary |

The profile build differs from the release build in the link only, which keeps the symbols. The machine code is the same, so what is measured on it holds for the release build. The same sources give the same binary in any directory. On macOS the linker ignores `-s` and writes the paths of the object files, so `host-bundler.rb` passes `-S` there.

### RubyGem packages of the `:spinel` group

`Spinel.inputs` describes the group for `BuildInputs`: its RubyGem packages, the version and contents of each and of their dependencies, the revision of spinel-mrbgem and the contents of the spinel binary. An app without the group has no such entry, so its build has the inputs it had. `bundle picoruby build` runs `build_spinel.rb` on CRuby in the bundle for each RubyGem, which has spinel-mrbgem write an mrbgem into `.bundle/picoruby/spinel`, and `host-bundler.rb` adds those that `gems.json` there lists. `TOOL_REVISION` is the spinel-mrbgem that is downloaded into `~/.cache/picoruby-bundler`.

Each of these mrbgems has `lazy_init`, so its classes appear when the program requires the RubyGem, as on CRuby. PicoRuby looks on `$LOAD_PATH` before it initializes such an mrbgem, so `full_require_paths` of its spec is empty (`COMPILED` in `rubygems/defaults/mruby.rb`), and `require_features` names every file of the RubyGem, so `require "bcrypt/password"` loads nothing twice.

### Using a PicoRuby of your own

To use another build, write a build config for PicoRuby and build with it, where `<picoruby>` is a checkout of PicoRuby:

```
rake -C <picoruby> MRUBY_CONFIG=<your build config>
```

Put the resulting `<picoruby>/bin/picoruby` on `PATH`, or set the environment variable `PICORUBY` to its path.

The build config needs the following.

- Start from PicoRuby's `build_config/default.rb`. It has what picoruby-bundler uses and defines `MRB_USE_REFINEMENTS`, so that `Module#refine` and `using` exist as in CRuby.
- Leave out each built-in mrbgem that has the same name as a CRuby library your app needs and that the build initializes at boot. On PicoRuby, `require "<name>"` takes such an mrbgem without looking at your RubyGem packages. A built-in mrbgem the build initializes on require (`lazy_init`), as `default.rb` does `picoruby-logger`, `picoruby-drb`, `picoruby-uri` and `picoruby-net-http`, is taken only when no file of that name is on `$LOAD_PATH`. A built-in mrbgem `picoruby-<name>` or `mruby-<name>` is required as `<name>`, unless its `mrbgem.rake` sets another `require_name`, and also as each name in its `require_features`; `mruby-task-thread` and `mruby-task-monitor` are also required as `thread` and `monitor`. Leaving out an mrbgem also leaves out the mrbgems only it depends on; an mrbgem that another one of the build depends on stays in, so leave out that one too.
- Add the gemboxes of [mrbgems](mrbgems) that your app needs, as `gembox "<path to mrbgems>/cruby-core"`: `cruby-core` has the mrbgems for the language and for C extensions, and `cruby-posix` those that need a POSIX system.

[examples/build_config/host-bundler.rb](examples/build_config/host-bundler.rb) is the build config of `bundle picoruby build` and a starting point for one of your own. [mrbgems/README.md](mrbgems/README.md) says which built-in mrbgems it leaves out or replaces and why.

## Tests

```
rake test
```

With `PICORUBY` unset, each task first runs `rake picoruby`, which builds PicoRuby at `PICORUBY_REVISION` in `test/cache/picoruby/<revision>` as `bundle picoruby build` does, and runs the tests with that binary. `rake picoruby:clean` removes the builds of other revisions. `PICORUBY=<binary> rake test` runs the tests with another binary. `rake picoruby_home` makes `test/generated/ruby`, the directory of PicoRuby in which `test:core` and `test:apps` run. `tmp` is for investigation probes.

The tests take the newest RubyGem packages, so one that changes shows here first. No lock file is kept.

| Task | What it checks |
| --- | --- |
| `rake test:static` | Checks every Ruby file without running it: it parses and has no comment. RuboCop runs with the cops of `Lint` on the files for CRuby. A line that is meant as it is has an entry in `test/static/allowed.txt`, `<file> \| <cop> \| <line> \| <reason>`, and an entry that nothing needs fails |
| `rake test:compile` | Compiles every file that runs on PicoRuby with the `mrbc` of the build, and checks that it refuses the fixtures that are broken on purpose |
| `rake test:build_inputs` | Checks that each input of the build of PicoRuby asks for a new one when it differs, and that a file time alone does not |
| `rake test:apps` | Makes an app with `rails new` on CRuby and on PicoRuby, uses it, and checks that both print the same and exit alike |
| `rake test:core` | Runs each `<name>_test.rb` of `test/core` on both and compares in the same way |
| `rake test:exec` | Runs `bundle picoruby exec` and `doctor` in an app with a RubyGem that has a C extension, and checks that `BUNDLE_PATH` keeps the RubyGem packages of the two apart |
| `rake test:prefix` | Runs `bundle picoruby install` into a temporary directory and `ruby`, `gem` and `bundle` of it, with a `PATH` whose CRuby fails when it is started |
| `rake test:spinel` | Builds PicoRuby with bcrypt in the `:spinel` group in `test/generated/spinel`, and checks that `test/spinel/app.rb` prints the same on CRuby, on the VM and compiled by spinel, that `exec` asks for a build after a change of the group, and that a RubyGem which spinel refuses, or which adds methods to `Object`, stops the build. It needs `SPINEL`, and `rake test` leaves it out |

`static`, `apps`, `exec`, `prefix` and `spinel` need the network. `rake test` runs these tasks, and a suite as many of its tests at a time as there are processors, or `JOBS`. A test is stopped after `RUN_TIMEOUT` seconds (default 120). To run some of them, name them.

```
ruby test/apps/run.rb
ruby test/core/run.rb <name> [<name>...]
```

### `test/apps`

The app is what `rails new` makes with the newest Rails, with nothing added to it. `scenario.rb` runs `rails new`, `generate scaffold`, `db:prepare` and `test`, then `server` with pages to show, create, change and delete a record. It does so with one engine and prints what came out, and `run.rb` compares the two outputs. What differs in every run, such as a port, a token or a time, is replaced before.

No suite says what the repository may hold. That is in CLAUDE.md.

### `test/core`

Tests of a mechanism of this repository, without Bundler. `<name>_test.rb` starts with `require_relative "check"`, has `check(label, expected) { ... }`, `check_raises(label, klass, message)` and `observe(label) { ... }`, which prints the value or the exception, and ends with `check_finish`.

## Tools

To find what takes time, find the function and the line with `tools/profile.rb`, change one thing, build, and measure the two binaries in turn several times. Compare the smallest times: on a shared machine the same binary varies by 30%. Take a change back when it does not show.

| Script | What it does |
| --- | --- |
| `PICORUBY=<profile build> ruby tools/profile.rb [--from-start] [--top <n>] [--lines <function>] -- <command>` | Runs the command, takes a sample of the running C function each millisecond of CPU time and prints the share of each, and of each source line of one function. Samples begin when the program sets `ENV["PROFILE_ON"]`, or with `--from-start` at the start. Linux only |
| `ruby tools/linux_verify.rb [<commit>]` | Runs `rake test` and `rake picoruby:verify` on a fresh checkout of a commit in an empty environment. Linux only. The verify-linux skill says how to report it |
