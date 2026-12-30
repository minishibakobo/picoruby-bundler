require "rbtree"
tree = RBTree["c", 3, "a", 1]
tree["b"] = 2
p tree.to_a, tree.first, tree.last, tree.keys, tree["b"], tree.lower_bound("b"), tree.upper_bound("bb"), tree.bound("a", "b").to_a
tree.delete("a")
p tree.size, tree.map { |key, value| [key, value * 2] }, tree.shift, tree.to_h, tree
sorted = RBTree.new { |_, key| key * 2 }
sorted.readjust { |a, b| b <=> a }
[1, 3, 2].each { |number| sorted[number] = number }
p sorted.keys, sorted[10]
multi = MultiRBTree.new
multi["x"] = 1
multi["x"] = 2
p multi.to_a, Marshal.load(Marshal.dump(RBTree[1, 2])).to_a
