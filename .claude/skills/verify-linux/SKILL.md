---
name: verify-linux
description: Check in picoruby-bundler that a commit builds and passes every test on Linux, in a fixed environment, and report the result. Requests such as "check this commit on Linux", "does main pass on Linux", or in Japanese 「Linuxで通るか確認して」「Linux検証」. A check only: it changes no tracked file and fixes nothing.
---

# Check a commit on Linux

```
git fetch origin
ruby tools/linux_verify.rb <commit>
```

Without `<commit>` it checks the working tree as it is. Any Ruby from 3.1 starts it. It exits 0 and ends with `PASS linux_verify` only when the build, the five test tasks and `picoruby:verify` all exit 0 and `FiddleNative` and `FFINative` are defined.

It writes only below `tmp/`, `test/cache`, `test/generated` and the cache of downloads that the build keeps. Run it once in the background with its output in a file, wait for it to end, and start no second one.

## What is fixed, and why

`tools/linux_verify.yml` holds the environment.

| Entry | Why |
| --- | --- |
| `ruby` | One version of CRuby, checked by its SHA256 and built below `tmp/linux_verify`, so that the CRuby of the machine makes no difference |
| `LANG`, `LC_ALL` | The tests expect UTF-8. In the C locale CRuby reads files as US-ASCII and prints `\u65E5` where PicoRuby prints the bytes, so `core` and `stdlib` fail. `picoruby:verify` still builds in the C locale |
| `unset` | Variables of the caller that change which Ruby, gems, time zone or binary the tests take |

Do not work around another failure here. Report it, so that it is fixed in the repository.

## Report

- The output of the script, which has the environment, each exit status, the number of `PASS` lines, every `FAIL`, `SKIP`, `N/A` and `NG` line, and the differences of each failed test.
- What did not run, and why.
- Fix nothing in this skill. A failure on both CRuby and PicoRuby points to the environment, one on PicoRuby alone to a difference: hand that to the close-gap skill when the user asks.
