---
name: verify-linux
description: Check in picoruby-bundler that a commit builds and passes every test on Linux, in an empty environment, and report the result. Requests such as "check this commit on Linux", "does main pass on Linux", or in Japanese 「Linuxで通るか確認して」「Linux検証」. A check only: it changes no tracked file and fixes nothing.
---

# Check a commit on Linux

```
git fetch origin
ruby tools/linux_verify.rb <commit>
```

Without `<commit>` it checks `HEAD`. It runs `rake test` and `rake picoruby:verify` with the CRuby that starts it, on a fresh checkout, with an empty `HOME` and no environment variable except `HOME`, `PATH`, those of ccache and those that the network of the machine needs. So `LANG`, `TZ`, `CFLAGS` or a setting of Bundler in the home directory changes nothing. It ends with `PASS linux_verify` and exits 0 only when both tasks do.

It writes only below `tmp/linux_verify`. The checkout is removed when the commit passes and stays for a look after a failure. The logs and the objects in ccache stay. Run it once in the background with its output in a file, wait for it to end, and start no second one.

## Report

- The output of the script: the versions, each exit status, the number of `PASS` lines, and every `FAIL` and `NG` line with the differences from the log.
- What did not run, and why.
- Fix nothing in this skill. A failure on both CRuby and PicoRuby points to the environment, one on PicoRuby alone to a difference: hand that to the close-gap skill when the user asks.
