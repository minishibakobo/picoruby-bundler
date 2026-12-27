require_relative "check"

check("ObjectSpace.garbage_collect", nil) { ObjectSpace.garbage_collect }
check("ObjectSpace.garbage_collect with keywords", nil) { ObjectSpace.garbage_collect(full_mark: true, immediate_sweep: true) }
check("ObjectSpace.garbage_collect with false keywords", nil) { ObjectSpace.garbage_collect(full_mark: false, immediate_sweep: false) }
check_raises("ObjectSpace.garbage_collect with an unknown keyword", ArgumentError, "unknown keyword: :foo") { ObjectSpace.garbage_collect(foo: 1) }
check_raises("ObjectSpace.garbage_collect with two unknown keywords", ArgumentError, "unknown keywords: :foo, :bar") { ObjectSpace.garbage_collect(foo: 1, bar: 2) }
check_raises("ObjectSpace.garbage_collect with a positional argument", ArgumentError, "wrong number of arguments (given 1, expected 0)") { ObjectSpace.garbage_collect(1) }
check("ObjectSpace.garbage_collect is private as an instance method", [false, true]) do
  object = Object.new.extend(ObjectSpace)
  [object.respond_to?(:garbage_collect), object.respond_to?(:garbage_collect, true)]
end
check("ObjectSpace.garbage_collect is public on ObjectSpace", true) { ObjectSpace.respond_to?(:garbage_collect) }
check("ObjectSpace.garbage_collect keeps live objects", ["abc", [1, 2]]) do
  string = "abc".dup
  array = [1, 2]
  ObjectSpace.garbage_collect
  [string, array]
end

check_raises("ObjectSpace._id2ref is not defined", NoMethodError) { ObjectSpace._id2ref(nil.object_id) }
check("ObjectSpace._id2ref is not a private method either", false) { Object.new.extend(ObjectSpace).respond_to?(:_id2ref, true) }
check("GC.start with keywords", nil) { GC.start(full_mark: true, immediate_mark: true, immediate_sweep: true) }

check_finish
