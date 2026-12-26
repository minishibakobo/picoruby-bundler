# Patches for PicoRuby

Fixes for [PicoRuby](https://github.com/picoruby/picoruby) that are kept here and have not been proposed to it, under the same rules as [those for mruby](../mruby/README.md). When a patch is merged and `PICORUBY_REVISION` has it, remove the patch, its script and what does it here.

| Patch | What it fixes | Code size | What does it here |
| --- | --- | --- | --- |
| `env-terminated` | `ENV["X"] = long[0, 40]` puts the rest of `long` into the environment too | -40 bytes | `env.rb` of `picoruby-cruby-core` |

It can be sent at any time. `repro/env-terminated.rb` prints 40 twice on CRuby and with the patch, and 40 and 48 without it.

## What a committer may ask

- **Who sees a change?** A child process and C code get the right value. A name or a value with a null byte raises `ArgumentError`, as in CRuby. It was cut at the null byte before.
- **Why does no test show the main bug?** `ENV` reads its own Hash, so only a child process or C code sees the wrong value, and the test build of the gem has neither. The test holds the null byte, which goes through the same call.
- **mruby/c?** It does not change. Its String ends in a null byte of its own, and the test for the null byte is skipped there.
- **Microcontrollers?** The ports are not touched.

## Checked on 2026-12-26

On `0a80e0e` (4.1.1), Linux x86_64: `rake 'test:gems:picoruby[picoruby-env]'` and the same with `femtoruby` pass, and the new test fails without the change to `env.c`. The script was run with the default build with and without it. Steep, the 32-bit build and a board were not tried.

On macOS 27 arm64, with the default build of the same revision: the script prints 40 and 48 without the patch and 40 twice with it, and `rake 'test:gems:picoruby[picoruby-env]'` passes.
