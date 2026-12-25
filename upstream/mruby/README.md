# Patches for mruby

Fixes for [mruby](https://github.com/mruby/mruby) that are kept here and have not been proposed to it. None is applied to a build of this repository: the builds here take `mrbgems/picoruby-core-gaps/corrections.rb` and the mrbgems, as listed below. When and whether to propose one is decided by the owner of this repository.

Each patch is one commit with its tests, made on mruby `3998a144` (2026-12-24) or `f55abed6` (2026-12-25), and all apply to the latter, the mruby of PicoRuby 4.1.0. The author of the commits is a placeholder.

| Patch | What it fixes | What does it here | Verdict |
| --- | --- | --- | --- |
| `array-literal-hash` | `[1, a: 2]` gives `[1]`: the hash is dropped without an error | `codegen` in `corrections.rb` | Propose first |
| `symbol-hash` | `[:a].hash == [:b].hash` under 64-bit word boxing, the default of PicoRuby since 4.1.0 | `__update_hash` in `core_gaps.c` of `picoruby-core-gaps` | Propose first |
| `dup-prepended` | A change of the `dup` of a class with a prepended module changes the original | `Module#initialize_copy` in `core_gaps.c` of `picoruby-core-gaps` | Propose |
| `khash-deleted` | A `Set` that elements enter and leave becomes slow, and so does the GC | `Set` on a `Hash` in `picoruby-cruby-core`, `variable` in `corrections.rb` for the GC | Propose |
| `task-c-boundary` | Code in a block that a C function calls is slow below a deep stack | `vm` in `corrections.rb` | Propose, with the numbers |
| `server-backlog` | A server listens with a backlog of 5 | `server_backlog.rb` of `picoruby-posix-native` | Propose |
| `rescue-eqq` | `rescue M` does not call the `===` that `M` defines | `vm` in `corrections.rb` | Ask first |
| `private-method-missing` | A call that visibility refuses does not go to `method_missing` | `vm` in `corrections.rb` | Ask first |
| `double-splat-nil` | `f(**nil)` raises `TypeError` | `hash` in `corrections.rb` | Ask first |

## Using them

`ruby tools/upstream_patches.rb [revision]` fetches mruby into `tmp/upstream/mruby`, says of each patch whether it `applies`, is `merged` or `conflicts`, and applies those that do together. To build the result and run mruby's tests:

```bash
cd tmp/upstream/mruby && rake -m test MRUBY_CONFIG=../../../upstream/mruby/build_config.rb
```

`repro` has a script for each patch that shows the difference. Run it with CRuby, with `bin/mruby` of an unpatched build and with that of a patched one. `khash-deleted-gc.rb` takes the argument `proc`. The two of `server-backlog` take a port: start the server on mruby, then the client on CRuby. The last line of `private-method-missing.rb` differs with the patch too: it is the `[object].map(&:name)` of the last section.

When a patch is merged and PicoRuby has that mruby, remove the patch, its script and what does it here.

## Checked on 2026-12-26

All nine together pass mruby's `rake test` on `f55abed6`, built with gcc on Linux x86_64.

## Checked on 2026-12-24

Built with gcc on Linux x86_64, without PicoRuby and without the mrbgems of this repository.

- Each patch alone passes mruby's `rake test`. The eight without `symbol-hash` together pass it with AddressSanitizer and UndefinedBehaviorSanitizer, leak detection off.
- The tests of `array-literal-hash` and `dup-prepended` fail without the patch. Those of `khash-deleted` pass either way, since the patch changes the speed only. `task-c-boundary` and `server-backlog` add no test.

## Text for the proposals

### array-literal-hash

```ruby
p [1, a: 2]                 # [1]      CRuby: [1, {a: 2}]
p [a: 1]                    # []       CRuby: [{a: 1}]
def r = (return 1, a: 2)
p r                         # [1]      CRuby: [1, {a: 2}]
```

The pairs are dropped without an error. `gen_values()` stops at a keyword hash because the arguments of a call pass it apart from the others. An array literal and the values of `return` have no keywords, so there the hash is the last element. Both ask `gen_values()` with no limit, which is how the patch tells them from a call.

The compiler is in the tree of mruby. `picoruby/mruby-compiler2` is synchronized from it, so the patch goes to mruby.

### symbol-hash

```ruby
p [:a].hash == [:b].hash          # true   CRuby: false
p({a: 1}.hash == {b: 1}.hash)     # true   CRuby: false
```

The hash of a Symbol is its object id. Under 64-bit word boxing that has the number of the symbol in the upper 32 bits, and `__update_hash()` in `enum.c` keeps the lower ones. A `Hash` with such keys still finds the right one, since it compares with `eql?`, but a program that takes the hash itself as a key gets the value of another: dry-schema returned the errors of one field for another.

### dup-prepended

```ruby
module P; end
class A
  prepend P
  def hi = "A"
end
A.dup.class_eval { def hi = "B" }
p A.new.hi                  # "B"      CRuby: "A"
```

`copy_class()` copies the chain down to the origin and then sets `dc->super = sc->super`, which puts the original's chain back. The two classes share one method table.

### khash-deleted

A set that takes and drops elements at a steady size becomes slow, both for adding and for asking for an element that is not there.

| 100,000 times, about 700 elements | before | after |
| --- | --- | --- |
| add one, delete one | 674 ms | 23 ms |
| `include?` of a missing element | 676 ms | 13 ms |
| only add, to a new set | 14 ms | 13 ms |

A search for a missing key ends at an empty bucket. Deleting leaves a deleted bucket and nothing makes it empty again, so in the end the table has no empty bucket and each such search goes round all of it. The patch rebuilds at the same size when `kh_put()` has passed 8 deleted buckets.

The table of instance variables of objects without a slot has the same trouble: a GC with 200,000 Procs went from about 65 ms to between 450 and 1,190 ms.

Likely objection: 8 has no theory behind it. `KHASH_DELETED_MAX` changes it. The code of `mruby` grows by 568 bytes.

### task-c-boundary

A switch that is due while a C function is on the stack stays pending, and each check until then walks the frames down to the nearest C function. `fib(29)` in a block that a C function calls, with N frames between them:

| frames | before | after |
| --- | --- | --- |
| 0 | 96 ms | 75 ms |
| 100 | 248 ms | 73 ms |
| 400 | 608 ms | 73 ms |

The patch keeps the index of the frame it found. The index is checked against the frames of the moment, so an old one is never believed.

Likely objection: `mrb_task_state` grows by a `ptrdiff_t`, and the code by 1,088 bytes.

### server-backlog

`TCPServer.new` and `UNIXServer.new` listen with a backlog of 5. With 20 clients connecting at once before the first accept, they were not all served in 50 s; with SOMAXCONN, which CRuby uses, they were as soon as the server accepted.

### rescue-eqq

`rescue *[M]` asks `M.===` and `rescue M` does not. The patch asks it only where M has a `===` of its own; the builtin is answered in C as before. 300,000 rescues took 158 to 162 ms before and 161 to 165 ms after.

Likely objection: mruby avoids entering the VM from C. Its CONTRIBUTING.md allows it where dispatch is itself the specification, as it is here.

### private-method-missing

An object that answers by `method_missing` gets a NoMethodError for each name that Kernel has as a private method, such as `x.puts`. CRuby calls `method_missing`. Where `method_missing` is the default the error is as before.

A test of mruby holds that a call of a private `method_missing` by its own name raises. CRuby calls it. The patch leaves that as mruby has it. The code grows by 1,392 bytes.

### double-splat-nil

`f(**nil)` and `{**nil}` raise TypeError. CRuby takes them as an empty hash since 3.4.

Likely objection: mruby follows ISO/IEC 30170:2012, which does not have it.

## Not to be proposed

- Differences that rest on `to_ary`, `to_str`, `to_hash` or `coerce`. mruby's CONTRIBUTING.md and `doc/limitations.md` say that it makes no implicit conversion.
- `nil?` in a condition. mruby has had the define `MRC_CALL_NIL_P` for it since [mruby/mruby#8115](https://github.com/mruby/mruby/pull/8115). Once PicoRuby has that mruby, the define takes the place of the entry in `corrections.rb`.
- The marking of `ruby2_keywords`. It has not been shown to differ on mruby alone.
- `def` at the top level of a loaded file. mruby has no loader of its own, and `script_visibility.c` of `picoruby-core-gaps` sets the visibility from outside.
- Waking an idle scheduler for IO. mruby lets a `hal-task-*` gem replace the port of `mruby-task`, and `hal-task-poll` does it that way.
- `[object].map(&:name)` calling a private method. `public_send` belongs to `mruby-metaprog`, so the core cannot use it, and there is no patch.
