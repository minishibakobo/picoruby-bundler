# picoruby-rubyvm-ast

`RubyVM::AbstractSyntaxTree` for programs that ask it what it can do before they use it.

PicoRuby has no `RubyVM`. This mrbgem does not hide that: who asks whether it is there is still told no.
A program that names `RubyVM::AbstractSyntaxTree` without asking gets a module with no method of its own, where it got a `NameError` before.
`respond_to?` says `false` there, a call raises `NoMethodError`, and `RubyVM::InstructionSequence` is still a `NameError`.

```ruby
conf.gem "path/to/picoruby-rubyvm-ast"
```
