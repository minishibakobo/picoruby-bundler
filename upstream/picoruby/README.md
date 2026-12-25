# Patches for PicoRuby

Fixes for [PicoRuby](https://github.com/picoruby/picoruby) that are kept here and have not been proposed to it, under the same rules as [those for mruby](../mruby/README.md): none is applied to a build of this repository, and the owner of this repository decides when to propose one. When a patch is merged and `PICORUBY_REVISION` has it, remove the patch, its script and what does it here.

| Patch | What it fixes | What does it here | Verdict |
| --- | --- | --- | --- |
| `env-terminated` | `ENV["X"] = long[0, 40]` puts the rest of `long` into the environment too | `env.rb` of `picoruby-cruby-core` | Propose first |

`repro/env-terminated.rb` prints 40 twice on CRuby and with the patch, and 40 and 48 without it. Made on PicoRuby 4.1.0 (`09dbb9d0`). Checked on 2026-12-26 on Linux x86_64 in the build of this repository with the patch and without the methods of `env.rb`. The two tests in the patch have not been run with PicoRuby's own test task.
