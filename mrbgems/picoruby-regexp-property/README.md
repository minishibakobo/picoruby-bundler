# picoruby-regexp-property

Every character property that CRuby knows, for `\p{...}` of `Regexp`: scripts, blocks, ages and the rest.
It works with picoruby-regexp on the mruby VM only.

`vendor/name2ctype.h` is the table that CRuby itself uses, `enc/unicode/<version>/name2ctype.h` of its source, unchanged.
For another CRuby, copy that file again.

```ruby
conf.gem "path/to/picoruby-regexp-property"
```
