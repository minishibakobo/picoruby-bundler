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
- Step 5, begun. `summary.rb` reads what the compiler of C says a function does on each path. `telling.rb` finds from it which method of PicoRuby answers for a C function. It replaces the forms for truth, count, absence, marks and halves. It is tried on ten files of CRuby by itself and not yet in a conversion.
