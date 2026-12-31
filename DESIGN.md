# Design of the generator

## Decided

- The generator treats every class the same way. A list of classes, a number of a type, a table or a setting that stands for one is the same as naming it.
- A String, an Array and the other values are PicoRuby's own. The VM, the instructions and the compiler of CRuby stay out of the output. The sources of PicoRuby and of the RubyGems stay as they are.
- What is completely fixed between the C API of CRuby and PicoRuby may be written by hand, in `fixed/`, apart from the generator. It is an input of the generator and a part of it.
- `fixed/` holds only the roots: how a value is marked and converted, how a method is defined and called, blocks, exceptions, GC, and reading and writing the content of a value where the public C API names its kind.
- `fixed/` never holds what a method of Ruby or a function of CRuby does, the name of a RubyGem, or an entry made only to get an app through. What the source of CRuby tells is generated.

## Steps

1. Build the C extension of each RubyGem with its own `extconf.rb` and load it into PicoRuby. A mark that says it is built is not enough.
2. Generate a method that CRuby has in C and PicoRuby lacks from the source of CRuby, on top of the same roots.
3. Run `rails new` to the end, then `test/apps/scenario.rb`.

## State

- The parts written in Ruby work: the library of CRuby and every RubyGem load on PicoRuby, and the RubyGems of CRuby resolves until it needs a method that only CRuby has in C.
- Steps 1 to 3 are open.
