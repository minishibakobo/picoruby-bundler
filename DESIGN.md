# The second generator: the border is made, not written

Unfinished. This is the plan, and what it has reached stands at the end.

## What is wrong now

`fixed/` was to hold what neither source tells. A review of all of it at 3d35828, by two readers, found:

- About 950 lines outside `shapes.c` write again by hand what CRuby or PicoRuby does: exceptions and jumps, calls with their visibility, constants, the end of a program, the switch of tasks and fibers.
- 29 of the 49 forms in `shapes.c` fit one function of CRuby each, and one fits none. A form that fits one function is the name of that function in other words. About 500 lines of `answer.rb` rest on them.
- When a form no longer fits, nearly every rule goes on without a word.

Check A passed all the time. It reads names, not copies.

## The three moves

1. **Cut lower.** A function of the C API is written by hand today because something deep below it touches the VM. Written by hand is then the whole function, and it goes out of date. Instead the function stays CRuby's own, converted, and only the lowest step that crosses to the other VM is in the definition. Example: CRuby's own code for protect, rescue, ensure, catch and throw stays, and the definition says two things: what happens when an error of PicoRuby comes back into C, and what happens when C leaves with an error.
2. **Take from PicoRuby what PicoRuby does.** The switch of a task or a fiber is a function in its source. The generator takes the text of that function from the source at hand. It finds it by the fields of public structures that it reads and writes.
3. **Read what a function does, not how it is written.** The rules get for each function a summary made by the compiler: what it reads, writes, calls and returns on each path. Names of variables, the order of branches and macros are gone there. A rule speaks about the summary and holds for all functions. When a rule that is needed fits nothing, generation stops and says which.

## The definition

A line in it is a pair: this of CRuby is that of PicoRuby. Allowed are the marks of values, a call from each side, a block, an error, a jump, the marking of GC, and where the content of a String and an Array lies. No class, method, RubyGem or number of a type is in it. C text in a Ruby string is still written by hand and does not count as made.

## Order

1. Take out what is only for speed (`pages.h`). Done.
2. Errors and jumps by move 1.
3. Calls, constants and visibility by move 1.
4. Tasks, fibers and the end of a program by move 2.
5. The summary, then the forms of `shapes.c` one group after another by move 3.

A step counts when a copy of the source with renamed fields, a changed text or a rewritten function gives an output that follows, or generation stops with a name. Lines moved from `fixed/` to `lib/` do not count.

## Reached

- Step 1. Large Arrays are copied whole at each crossing again, so `bundle install` is slow again.
- Step 2, written and not yet working. CRuby's own functions for protect, rescue, ensure and jump are converted, and the chain of landings is CRuby's. `fixed/` has two crossings: an error that lands in C and a jump that leaves C. The first conversion with it left these functions absent, because the structure of a landing was closed. That is corrected and not yet converted again.
- Step 5. `summary.rb` reads what the compiler of C says a function does on each path. `telling.rb` finds from it which method of PicoRuby answers for a C function, by asking what each path does for a given result. On all of CRuby it answers about 50 functions, and rules that read a shape answer about 130 more.
- Every rule that fitted one function is removed, with the C in `fixed/` that only they used. The functions they answered raise an error with their name until a wide rule answers them. The list is long and holds walking a Hash, `load`, the search of constants and the backtrace, so programs stop early.

## The goal is zero

Lines in `fixed/` are what cannot be generated yet. The definition above is not there to stay either.

A trial shows a way for the marks of values. The same Ruby expression runs on both, one C function on each side prints the word it was given, and words that do not change between two runs are marks. The expressions are the keywords that CRuby's own `defs/keywords` lists and integers around the powers of two.

| Expression | CRuby | PicoRuby |
| --- | --- | --- |
| `nil` | 4 | 0 |
| `true` | 20 | 12 |
| `false` | 0 | 4 |
| integer n | 2n + 1, from -2^62 to 2^62 - 1 | 2n + 1, the same range |

- No line named these values. The two C functions that print the word are still written by hand.
- `undef` is no expression of Ruby, so this way does not find it. Symbols and Floats were not tried.
- The generator does not use it yet.

The same was tried for functions. Every public function of a given shape is read from the headers of each side and called with the same expressions, each twice in a process of its own, and two functions whose results are equal in every case are a pair.

| Shape | Cases | PicoRuby | The CRuby functions that are equal to it |
| --- | --- | --- | --- |
| receiver, name, count, arguments | 15 | `mrb_funcall_argv` | `rb_funcallv`, alone of 4 |
| one value | 16 | `mrb_check_array_type` | `rb_check_array_type`, alone |
| one value | 16 | `mrb_check_string_type` | `rb_check_string_type`, alone |
| one value | 16 | `mrb_ensure_float_type` | `rb_to_float`, alone |
| one value | 16 | `mrb_obj_as_string` | `rb_obj_as_string`, `rb_String` |
| one value | 16 | `mrb_ensure_int_type` | `rb_to_int`, `rb_num2fix` |
| one value | 16 | `mrb_ensure_string_type` | 4, `rb_get_path` among them |
| one value | 16 | `mrb_obj_itself` | `rb_str_encode_ospath`, `rb_big_norm` |

- A call from C is found this way, with its visibility and its errors. No line names either function.
- Equal in all cases is not the same. The last rows are pairs that are wrong for a value that was not tried, so a pair found this way is a guess until the source of both confirms it.
- The cases for the call were written for it: a public, a private, a missing and a raising method. So were the C functions that read each shape.
- 50 of 124 functions of CRuby and 32 of 71 of PicoRuby ran through all cases of one value. The others crash or differ between two runs, and nothing is known of them.
- It finds pairs of functions. What is long in `fixed/` is what has no pair: frames, blocks and errors that cross.
- Blocks and exceptions were not tried.
