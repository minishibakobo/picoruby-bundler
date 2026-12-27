# Patches for mruby

Fixes for [mruby](https://github.com/mruby/mruby) that are kept here and have not been proposed to it. None is applied to a build of this repository: the builds here take `mrbgems/picoruby-core-gaps/corrections.rb` and the mrbgems, as listed below. The owner of this repository decides when to propose one, and sends it.

Each patch is one commit with its tests, and applies to mruby `0d027bd` (2026-12-27). Its message is the text of the pull request. The author is a placeholder: set your own with `git commit --amend --reset-author`.

## In what order

At most two at once, the next when one is merged. None depends on another, and all seven apply together.

Check first that it is still needed: on 2026-12-26 mruby got the fixes of four patches that were kept here, from other people, within hours. `ruby tools/upstream_patches.rb` tells whether a patch still applies, and its script in `repro` whether the difference is still there.

| Step | Patch | What it fixes | Code size | What does it here |
| --- | --- | --- | --- | --- |
| 1 | `dup-prepended` | A change of the `dup` of a class with a prepended module changes the original | +48 | `Module#initialize_copy` in `core_gaps.c` |
| 2 | `symbol-hash` | `[:a].hash == [:b].hash`, and a Hash with such keys is slow | +16 | `__update_hash` in `core_gaps.c` |
| 2 | `khash-deleted` | A `Set` that elements enter and leave becomes slow, and so does the GC | +856 | `Set` on a `Hash` in `picoruby-cruby-core`, `variable` in `corrections.rb` |
| 3 | `task-c-boundary` | Code in a block that a C function calls is slow below a deep stack | -416 | `vm` in `corrections.rb` |
| 3 | `rescue-eqq` | `rescue M` does not call the `===` that `M` defines | +136 | `vm` in `corrections.rb` |
| 4 | `packed-block` | `Struct.new` with 14 members and `keyword_init:` raises "not a block" | +88 with the next | `class` in `corrections.rb` |
| 4 | `hash-store` | `h.store(:a, b: 1)` raises "given 1, expected 2" | | `hash` in `corrections.rb` |

Code size is the change of `text` in `bin/mruby` with the gembox `full-core`, gcc on x86_64. It was 2248735 bytes.

The patch for PicoRuby is in [upstream/picoruby](../picoruby/README.md). It depends on none of these.

## What a committer may ask

The habits below are from about 40 pull requests merged in December 2026: one fix in each, its tests in the same commit, no entry in NEWS.md, a subject like `file.c: ...` under 72 characters, a body of two to six lines. 27 of the 40 have a `Co-Authored-By` line of an AI.

### dup-prepended

- **Who sees a change?** Only a program that changes the copy of a prepended class or module and wanted the original changed too.
- **Why the write barriers?** The copied chain was thrown away before. Now it is reachable from the copy, which the GC may have marked already.

### symbol-hash

- **Who sees a change?** The hash values of all Arrays and Structs change. mruby does not promise them from one version to the next.
- **Speed?** `hash` of an Array with 1,000 Integers took 184 to 192 ms before and 180 to 191 ms after, for 1,000 times.
- **Which configurations?** Word boxing with `MRB_INT64`. NaN boxing and no boxing do not have the bug. With `MRB_INT32` on a 64-bit host every Symbol has one `object_id`. That is another bug: the patch leaves it, and its test skips there.

### khash-deleted

- **Memory?** No new field. A rebuild has two tables for a moment, as growing does, so `Set#add` at a steady size can now raise `NoMemoryError` on a full heap.
- **Exceptions?** The hash of an element can be asked for in an add that did not grow the table, so an error raised there comes from that add.
- **Why 1/32?** 1/8 left a queue of 12,000 at 97 ms where 1/32 gives 38 ms. A fixed 8 made keys that all collide 30 times slower, and 1/32 does not change them.
- **Callbacks?** A rebuild calls `#hash` of the elements again. The check for a callback that changes the table covers it, as when growing.

### task-c-boundary

- **Who sees a change?** Nobody: a switch happens where it did.
- **ABI?** The answer is in a local variable. `mrb_state` does not change.
- **Without `mruby-task`?** Nothing is compiled.

### rescue-eqq

- **Entering the VM from C?** Only where `===` is overridden. CONTRIBUTING.md allows it where dispatch is the specification. `Fiber.yield` in such a `===` raises `FiberError`, as `rescue *[M]` does already.
- **`ensure`?** It never asks. A test holds that.
- **Speed?** 300,000 rescues took 158 to 162 ms before and 161 to 165 ms after.

### packed-block

- **Who sees a change?** A call of a C function that reads its block with `mrb_get_args()`, with exactly 14 arguments and keywords. The third argument was taken for the block.

### hash-store

- **Who sees a change?** Only a call that raised.
- **`Array#push` and `Array#unshift`?** mruby has the same for them already.

## Using them

`ruby tools/upstream_patches.rb [revision]` fetches mruby into `tmp/upstream/mruby`, says of each patch whether it `applies`, is `merged` or `conflicts`, and applies those that do together. To build the result and run mruby's tests:

```bash
cd tmp/upstream/mruby && rake -m test MRUBY_CONFIG=../../../upstream/mruby/build_config.rb
```

`repro` has a script for each patch that shows the difference. Run it with CRuby, with `bin/mruby` of an unpatched build and with that of a patched one. `khash-deleted-gc.rb` takes the argument `proc`.

When a patch is merged and PicoRuby has that mruby, remove the patch, its script and what does it here.

## Merged in mruby, not in PicoRuby yet

| mruby | What it fixes | What can go here |
| --- | --- | --- |
| `1ad11f48` | A server listens with `SOMAXCONN` | `server_backlog.rb` of `picoruby-posix-native` |
| `0219a3a4` | `f(1, **{})` raised "given 1, expected 1" | `vm` in `corrections.rb` |
| `bc4da619` | `f(**nil)` raised `TypeError` | `hash` in `corrections.rb` |
| `3a70c718` | A call that visibility refuses did not go to `method_missing` | `vm` in `corrections.rb` |
| `00dfb80`, `98b9cd8` | `[1, a: 2]` gave `[1]`: the hash was dropped without an error | The entries of `gen_values_upto` and `only_splats` in `codegen` of `corrections.rb` |
| `2565ac4d0` | `[].push(a: 1)` and `[].unshift(a: 1)` gave `[]`: the hash was dropped without an error | `array` in `corrections.rb`, the entries of `core_gaps_keywords_to_argument` |

## Checked on 2026-12-26

| | Linux x86_64 | macOS 27 arm64 |
| --- | --- | --- |
| mruby | `f8cfa8d8` | `2565ac4` |
| Patches | These five and the one merged as `00dfb80` | These five |
| All together pass mruby's own tests | gcc with word boxing, NaN boxing, no boxing, `MRB_INT32` and `MRB_NO_FLOAT`, `MRB_GC_STRESS`, and clang with the C++ ABI | Apple clang 21 with word boxing: 4378 tests, 0 failures. Without the patches 4370, 0 failures |
| Each alone passes them | gcc with word boxing | Not tried |
| The scripts in `repro` | | Each shows the difference without the patches, and CRuby's result or the shorter time with them |

On 2026-12-27 all seven were checked together on `0d027bd`, on Linux x86_64 with gcc and word boxing only: 4501 tests, 0 failures, and the scripts in `repro` show the difference without them and CRuby's result or the shorter time with them. For that, the tests of `rescue-eqq` and `task-c-boundary` moved behind those that mruby had added at the same place. The table is about the first five.

The times in the messages of the patches are those of Linux. On the Mac, without and with the patches:

| | Before | After |
| --- | --- | --- |
| `symbol-hash`: 3000 keys of the form `[:sym]`, stored and found | 882 ms | 11 ms |
| `khash-deleted`: add one, delete one, 700 in the set, 100,000 times | 594 ms | 28 ms |
| `task-c-boundary`: `fib(29)` under a C function, 400 frames above it | 742 ms | 76 ms |
| `fib(29)` in a task, with no C function below | 61.8 ms | 61.3 ms |

Not tried: a 32-bit target, a microcontroller, Windows.

## Not to be proposed

- Differences that rest on `to_ary`, `to_str`, `to_hash` or `coerce`. mruby's CONTRIBUTING.md and `doc/limitations.md` say that it makes no implicit conversion.
- `nil?` in a condition. mruby has had the define `MRC_CALL_NIL_P` for it since [mruby/mruby#8115](https://github.com/mruby/mruby/pull/8115). Once PicoRuby has that mruby, the define takes the place of the entry in `corrections.rb`.
- The marking of `ruby2_keywords`. It has not been shown to differ on mruby alone.
- `def` at the top level of a loaded file. mruby has no loader of its own, and `script_visibility.c` of `picoruby-core-gaps` sets the visibility from outside.
- Waking an idle scheduler for IO. mruby lets a `hal-task-*` gem replace the port of `mruby-task`, and `hal-task-poll` does it that way.
- `[object].map(&:name)` calling a private method. `public_send` belongs to `mruby-metaprog`, so the core cannot use it, and there is no patch.
