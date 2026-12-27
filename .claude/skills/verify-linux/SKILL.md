---
name: verify-linux
description: Check in picoruby-bundler that a commit builds and passes every test on Linux, in a fixed environment, and report the result. Requests such as "check this commit on Linux", "does main pass on Linux", or in Japanese 「Linuxで通るか確認して」「Linux検証」. A check only: it changes no tracked file and fixes nothing.
---

# Check a commit on Linux

```
git fetch origin
ruby tools/linux_verify.rb <commit>
```

Without `<commit>` it checks the working tree as it is. Any Ruby from 3.1 starts it. It exits 0 and ends with `PASS linux_verify` only when the build, every suite that `rake test` has in the Rakefile and `picoruby:verify` all exit 0 and `FiddleNative` and `FFINative` are defined.

It writes only below `tmp/linux_verify`, or also below `test/cache`, `test/generated` and `.bundle` of the tests without `<commit>`. Every run starts with an empty `HOME`, a fresh checkout and a CRuby whose gems are those of the lock files alone, and builds PicoRuby twice. When a commit passes, its checkout is removed; after a failure it stays in `tmp/linux_verify/checkout` for a look, until the next run. The logs stay. Run it once in the background with its output in a file, wait for it to end, and start no second one.

## What is fixed, and why

`tools/linux_verify.yml` holds the environment.

| Entry | Why |
| --- | --- |
| `ruby` | One version of CRuby, checked by its SHA256 and built below `tmp/linux_verify`, so that the CRuby of the machine makes no difference. The expected values of the tests are those of this version and its default gems, such as json 3.3.2 |
| `compiler_caches` | The directories in which ccache stands for `gcc`. One that exists goes in front of `path` |
| `path`, `pass` | The whole environment of the run, with `HOME`. `pass` names the variables that the network of the machine may need. No other variable is there, so `LANG`, `TZ`, `CFLAGS` or a setting of Bundler in the home directory changes nothing, and the run is that of a fresh container |

What takes long is kept in `tmp/linux_verify` under a key of all that it is made of: CRuby under the entry `ruby`, its configure options, the compiler and the headers of the system; CRuby with the gems under that and every `Gemfile` and lock file of the tests; objects in ccache under the source and the contents of the compiler. The output says whether the gems were kept or installed by the run. To install everything again, remove `tmp/linux_verify`.

Do not work around another failure here. Report it, so that it is fixed in the repository.

## Report

- The output of the script, which has the environment, each exit status, the number of `PASS` lines, every `FAIL`, `SKIP`, `N/A` and `NG` line, and the differences of each failed test.
- What did not run, and why.
- Fix nothing in this skill. A failure on both CRuby and PicoRuby points to the environment, one on PicoRuby alone to a difference: hand that to the close-gap skill when the user asks.
