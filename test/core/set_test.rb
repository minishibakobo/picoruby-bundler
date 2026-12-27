require_relative "check"

class SubSet < Set; end

class Point
  attr_reader :x

  def initialize(x)
    @x = x
  end

  def inspect
    "P#{@x}"
  end
end

objs = Array.new(12) { Point.new(_1) }
set = Set.new
objs.each { |o| set << o }
check("Set#add keeps the order of objects", (0..11).to_a) { set.map(&:x) }
check("Set#to_a keeps the order of objects", (0..11).to_a) { set.to_a.map(&:x) }
check("Set#each keeps the order of objects", (0..11).to_a) { r = []; set.each { r << _1.x }; r }
check("Set#add keeps the order of strings", %w[k d a z b]) { Set.new(%w[k d a z b]).to_a }
check("Set#add keeps the order of integers", [9, 3, 7, 1, 5]) { Set[9, 3, 7, 1, 5].to_a }
check("Set#add keeps the order of mixed objects", [:b, "a", 3, nil, 2.5, [1]]) { Set[:b, "a", 3, nil, 2.5, [1]].to_a }
check("Set#delete then add moves the element to the end", [2, 3, 1]) { s = Set[1, 2, 3]; s.delete(1); s << 1; s.to_a }
check("Set#add of a member keeps its place", [1, 2, 3]) { s = Set[1, 2, 3]; s << 1; s.to_a }
check("Set#add? keeps the order", [5, 4, 6]) { s = Set[5, 4]; s.add?(5); s.add?(6); s.to_a }
check("Set#delete? then add? moves the element to the end", [5, 6, 4]) { s = Set[5, 4, 6]; s.delete?(4); s.add?(4); s.to_a }
check("Set#| keeps the receiver order then the argument order", [3, 1, 2, 9]) { (Set[3, 1] | Set[2, 1, 9]).to_a }
check("Set#+ keeps the receiver order then the argument order", [3, 1, 2, 9]) { (Set[3, 1] + [2, 1, 9]).to_a }
check("Set#union keeps the receiver order then the argument order", [3, 1, 2, 9]) { Set[3, 1].union([2, 1, 9]).to_a }
check("Set#& takes the argument order for an Array", [2, 3]) { (Set[3, 1, 2] & [2, 3]).to_a }
check("Set#& takes the argument order for a smaller Set", [2, 3]) { (Set[3, 1, 2] & Set[2, 3]).to_a }
check("Set#& takes the receiver order for a larger Set", [3, 2]) { (Set[3, 1, 2] & Set[2, 3, 9, 10]).to_a }
check("Set#intersection takes the argument order for an Array", [2, 3]) { Set[3, 1, 2].intersection([2, 3]).to_a }
check("Set#- keeps the receiver order", [3, 2]) { (Set[3, 1, 2] - [1]).to_a }
check("Set#difference keeps the receiver order", [3, 2]) { Set[3, 1, 2].difference([1]).to_a }
check("Set#^ keeps the receiver order then the argument order", [3, 1, 7, 8]) { (Set[3, 1, 2] ^ [2, 7, 8]).to_a }
check("Set#merge keeps the order of the arguments", [1, 5, 6, 7, 8]) { Set[1, 5].merge([6, 5], Set[7, 1], 8..8).to_a }
check("Set#subtract keeps the order of the rest", [4, 2]) { Set[4, 1, 3, 2].subtract([1, 3]).to_a }
check("Set#select! keeps the order", [9, 3, 5]) { s = Set[9, 4, 3, 8, 5]; s.select!(&:odd?); s.to_a }
check("Set#reject! keeps the order", [4, 8]) { s = Set[9, 4, 3, 8, 5]; s.reject!(&:odd?); s.to_a }
check("Set#filter! keeps the order", [9, 3, 5]) { s = Set[9, 4, 3, 8, 5]; s.filter!(&:odd?); s.to_a }
check("Set#keep_if keeps the order", [9, 3, 5]) { s = Set[9, 4, 3, 8, 5]; s.keep_if(&:odd?); s.to_a }
check("Set#delete_if keeps the order", [4, 8]) { s = Set[9, 4, 3, 8, 5]; s.delete_if(&:odd?); s.to_a }
check("Set#map! keeps the order", [18, 8, 6]) { s = Set[9, 4, 3]; s.map! { _1 * 2 }; s.to_a }
check("Set#collect! keeps the order", [18, 8, 6]) { s = Set[9, 4, 3]; s.collect! { _1 * 2 }; s.to_a }
check("Set#replace keeps the order of the argument", [5, 2, 8]) { Set[1].replace([5, 2, 8]).to_a }
check("Set#flatten keeps the order", [1, 4, 2, 3]) { Set[1, Set[4, Set[2]], 3].flatten.to_a }
check("Set#classify keeps the order", [[true, [5, 1]], [false, [4, 2]]]) { Set[5, 4, 1, 2].classify(&:odd?).map { |k, v| [k, v.to_a] } }
check("Set#join keeps the order", "9-3-7") { Set[9, 3, 7].join("-") }
check("Set#first keeps the order", [9, 3]) { Set[9, 3, 7].first(2) }
check("Set#reset keeps the order", [3, 1, 2]) { Set[3, 1, 2].reset.to_a }
check("Set#dup keeps the order", [3, 1, 2]) { Set[3, 1, 2].dup.to_a }
check("Enumerable#to_set keeps the order", [3, 1, 2]) { [3, 1, 2].to_set.to_a }
check("Set[] keeps the order", [3, 1, 2]) { Set[3, 1, 2].to_a }

observe("Set#inspect of Set") { Set[1, 2].inspect }
observe("Set#inspect of an empty Set") { Set[].inspect }
observe("Set#inspect of nested Sets") { Set[Set[1], Set[]].inspect }
observe("Set#inspect of a subclass") { SubSet[1, 2].inspect }
observe("Set#inspect of an empty subclass") { SubSet[].inspect }
observe("Set#inspect of a recursive Set") { s = Set[1]; s << s; s.inspect }
observe("Set#inspect of a recursive subclass") { s = SubSet[1]; s << s; s.inspect }
check("Set#inspect of an anonymous subclass", true) { Class.new(Set).new([1]).inspect.match?(/\A#<#<Class:0x\h+>: \{1\}>\z/) }
observe("Set#to_s of Set") { Set[1, 2].to_s }
observe("Set#to_s of a subclass") { SubSet[1, 2].to_s }
observe("Set#to_s of strings and symbols") { Set["a", :b, nil].to_s }
observe("Set#inspect in string interpolation") { "#{Set[1, 2]}" }
observe("Set#inspect inside an Array") { [Set[1], SubSet[2]].inspect }

observe("Set.[] of arguments") { Set[1, 2, 2, 3] }
observe("Set.[] of an Array argument") { Set[[1, 2]] }
observe("Set.[] without arguments") { Set[] }
observe("Set.[] of a subclass") { SubSet[1].class }
observe("Set#initialize of nil") { Set.new(nil) }
observe("Set#initialize without an argument") { Set.new }
observe("Set#initialize of an Array") { Set.new([3, 1, 3]) }
observe("Set#initialize of a Range") { Set.new(1..3) }
observe("Set#initialize of a Hash") { Set.new({1 => 2}) }
observe("Set#initialize of a Set") { Set.new(Set[2, 1]) }
observe("Set#initialize with a block") { Set.new([1, 2]) { _1 * 3 } }
observe("Set#initialize with a block over a Range") { Set.new(1..3) { _1 % 2 } }
observe("Set#initialize of an Integer") { Set.new(1) }
observe("Set#initialize of an Object") { Set.new(Object.new) }
observe("Set#initialize of two arguments") { Set.new(1, 2) }
observe("Set#initialize of a subclass") { SubSet.new([1]).class }

observe("Set#add returns the receiver") { s = Set[1]; s.add(2).equal?(s) }
observe("Set#<< returns the receiver") { s = Set[1]; (s << 2).equal?(s) }
observe("Set#add of an Array") { Set.new.add([1]).to_a }
observe("Set#add of nil") { Set.new.add(nil).include?(nil) }
observe("Set#add of a String that is changed later") { s = "x".dup; set = Set[s]; s << "y"; [set.include?("x"), set.include?("xy"), set.to_a] }
observe("Set#add? of a member") { Set[1].add?(1) }
observe("Set#add? of a new element") { s = Set[1]; [s.add?(2).equal?(s), s] }
observe("Set#delete returns the receiver") { s = Set[1]; s.delete(1).equal?(s) }
observe("Set#delete of a missing element") { s = Set[1]; [s.delete(9).equal?(s), s] }
observe("Set#delete? of a missing element") { Set[1].delete?(5) }
observe("Set#delete? of a member") { s = Set[1, 2]; [s.delete?(1).equal?(s), s] }
observe("Set#clear returns the receiver") { s = Set[1]; [s.clear.equal?(s), s] }
observe("Set#size") { [Set[1, 1, 2].size, Set[].size] }
observe("Set#length") { [Set[1, 1, 2].length, Set[].length] }
observe("Set#empty?") { [Set[].empty?, Set[nil].empty?] }
observe("Set#include?") { [Set[1, nil].include?(1), Set[1, nil].include?(nil), Set[1].include?(2)] }
observe("Set#member?") { [Set[1].member?(1), Set[1].member?(2)] }
observe("Set#include? of 1.0 for 1") { Set[1].include?(1.0) }
observe("Set#include? of an equal Array") { Set[[1, 2]].include?([1, 2]) }
observe("Set#include? of an equal Set") { Set[Set[1]].include?(Set[1]) }
observe("Set#=== in case") { [(case 1 when Set[1, 2] then :in else :out end), (case 3 when Set[1, 2] then :in else :out end)] }
observe("Set#=== is include?") { [Set[1] === 1, Set[1] === 2] }
observe("Set#to_a") { Set[3, 1, 2].to_a }
observe("Set#to_a of a subclass") { SubSet[1].to_a }
observe("Set#each returns the receiver") { s = Set[1]; s.each { }.equal?(s) }
observe("Set#each without a block") { e = Set[1, 2].each; [e.class, e.size, e.to_a] }
observe("Set#each yields the elements") { r = []; Set[1, 2].each { r << _1 }; r }

observe("Set#== of equal Sets") { [Set[1, 2] == Set[2, 1], Set[1, 2] == Set[1, 2]] }
observe("Set#== of different Sets") { [Set[1] == Set[2], Set[1] == Set[1, 2]] }
observe("Set#== of an Array") { Set[1] == [1] }
observe("Set#== of a subclass") { [Set[1] == SubSet[1], SubSet[1] == Set[1]] }
observe("Set#== of 1 and 1.0") { Set[1] == Set[1.0] }
observe("Set#== of Sets of Sets") { Set[Set[1]] == Set[Set[1]] }
observe("Set#eql?") { [Set[1].eql?(Set[1]), Set[1, 2].eql?(Set[2, 1]), Set[1].eql?([1]), Set[1].eql?(SubSet[1]), Set[1].eql?(Set[2])] }
observe("Set#eql? of 1 and 1.0") { Set[1].eql?(Set[1.0]) }
observe("Set#hash") { [Set[1, 2].hash == Set[1, 2].hash, Set[1, 2].hash == Set[2, 1].hash, Set[1].hash == Set[2].hash, Set[1].hash.class] }
observe("Set#hash as a Hash key") { {Set[1, 2] => :a}[Set[2, 1]] }
observe("Set#hash in uniq") { [Set[1, 2], Set[2, 1], Set[3]].uniq.size }
observe("Set#<=>") { [Set[1] <=> Set[1, 2], Set[1, 2] <=> Set[1], Set[1] <=> Set[1], Set[1] <=> Set[2], Set[1, 2] <=> Set[3]] }
observe("Set#<=> of an Array") { Set[1] <=> [1] }
observe("Set#subset?") { [Set[1].subset?(Set[1, 2]), Set[1, 2].subset?(Set[1]), Set[1].subset?(Set[1]), Set[].subset?(Set[])] }
observe("Set#<=") { [Set[1] <= Set[1, 2], Set[1, 2] <= Set[1], Set[1] <= Set[1]] }
observe("Set#proper_subset?") { [Set[1].proper_subset?(Set[1, 2]), Set[1].proper_subset?(Set[1]), Set[1, 2].proper_subset?(Set[1])] }
observe("Set#<") { [Set[1] < Set[1, 2], Set[1] < Set[1], Set[1, 2] < Set[1]] }
observe("Set#superset?") { [Set[1, 2].superset?(Set[1]), Set[1].superset?(Set[1, 2]), Set[1].superset?(Set[1])] }
observe("Set#>=") { [Set[1, 2] >= Set[1], Set[1] >= Set[1, 2], Set[1] >= Set[1]] }
observe("Set#proper_superset?") { [Set[1, 2].proper_superset?(Set[1]), Set[1].proper_superset?(Set[1]), Set[1].proper_superset?(Set[1, 2])] }
observe("Set#>") { [Set[1, 2] > Set[1], Set[1] > Set[1], Set[1] > Set[1, 2]] }
observe("Set#subset? of a subclass") { [Set[1].subset?(SubSet[1, 2]), SubSet[1].subset?(Set[1, 2])] }
observe("Set#subset? of an Array") { Set[1].subset?([1]) }
observe("Set#subset? of an Integer") { Set[1].subset?(1) }
observe("Set#superset? of an Array") { Set[1].superset?([1]) }
observe("Set#proper_subset? of an Array") { Set[1].proper_subset?([1]) }
observe("Set#proper_superset? of an Array") { Set[1].proper_superset?([1]) }
observe("Set#<= of an Array") { Set[1] <= [1] }
observe("Set#< of an Array") { Set[1] < [1] }
observe("Set#>= of an Array") { Set[1] >= [1] }
observe("Set#> of an Array") { Set[1] > [1] }
observe("Set#intersect? of a Set") { [Set[1, 2].intersect?(Set[2, 3]), Set[1].intersect?(Set[2, 3, 4]), Set[1, 2, 3].intersect?(Set[4])] }
observe("Set#intersect? of an Array") { [Set[1].intersect?([1]), Set[1].intersect?([2])] }
observe("Set#intersect? of a Hash") { Set[[1, 2]].intersect?({1 => 2}) }
observe("Set#intersect? of an Integer") { Set[1].intersect?(1) }
observe("Set#disjoint?") { [Set[1].disjoint?(Set[2]), Set[1].disjoint?([1]), Set[1].disjoint?(2..3)] }
observe("Set#disjoint? of an Integer") { Set[1].disjoint?(1) }

observe("Set#| of an Array") { Set[1] | [2] }
observe("Set#| of a Range") { Set[1] | (2..3) }
observe("Set#| of a Hash") { Set[1] | {2 => 3} }
observe("Set#| of an Integer") { Set[1] | 1 }
observe("Set#| leaves the receiver") { a = Set[1]; a | [2]; a }
observe("Set#| of a subclass") { (SubSet[1] | [2]).class }
observe("Set#+ of an Integer") { Set[1] + 1 }
observe("Set#union of an Array") { Set[1].union([2, 1]) }
observe("Set#& of an Array") { Set[1, 2, 3] & [3, 2, 9] }
observe("Set#& of a Range") { Set[1, 2, 3] & (2..5) }
observe("Set#& of an Integer") { Set[1] & 1 }
observe("Set#& of a subclass") { (SubSet[1] & [1]).class }
observe("Set#intersection of an Integer") { Set[1].intersection(1) }
observe("Set#- of an Array") { Set[1, 2, 3] - [2] }
observe("Set#- of an Integer") { Set[1] - 1 }
observe("Set#- of a subclass") { (SubSet[1] - [2]).class }
observe("Set#difference of an Integer") { Set[1].difference(1) }
observe("Set#^ of a Set") { Set[3, 1, 2] ^ Set[2, 8, 7] }
observe("Set#^ of an Array") { Set[3, 1, 2] ^ [2, 7, 8] }
observe("Set#^ of an Integer") { Set[1] ^ 1 }
observe("Set#^ of a subclass") { (SubSet[3, 1, 2] ^ [2, 7, 8]).class }
observe("Set#^ leaves the receiver") { a = Set[1, 2]; a ^ [2, 3]; a }
observe("Set#merge returns the receiver") { s = Set[1]; s.merge([2]).equal?(s) }
observe("Set#merge of several arguments") { Set[1].merge([2], [3], Set[4]) }
observe("Set#merge without arguments") { Set[1].merge }
observe("Set#merge of an Integer") { Set[1].merge(1) }
observe("Set#merge of a keyword") { Set[1].merge([2], a: 1) }
observe("Set#subtract returns the receiver") { s = Set[1, 2]; s.subtract([1]).equal?(s) }
observe("Set#subtract of a Set") { Set[1, 2, 3].subtract(Set[2, 9]) }
observe("Set#subtract of an Integer") { Set[1].subtract(1) }
observe("Set#replace of an Array") { Set[1].replace([5, 6]) }
observe("Set#replace of a Set") { s = Set[1]; s.replace(Set[5, 6]); s }
observe("Set#replace of itself") { s = Set[1]; s.replace(s) }
observe("Set#replace of an Integer") { s = Set[1]; begin; s.replace(1); rescue ArgumentError => e; [e.message, s]; end }
observe("Set#replace returns the receiver") { s = Set[1]; s.replace([2]).equal?(s) }

observe("Set#select! with changes") { s = Set[1, 2, 3]; [s.select!(&:odd?), s] }
observe("Set#select! without changes") { Set[1, 3].select! { true } }
observe("Set#select! without a block") { e = Set[1, 2].select!; [e.class, e.size] }
observe("Set#filter! with changes") { s = Set[1, 2, 3]; [s.filter!(&:odd?), s] }
observe("Set#filter! without changes") { Set[1].filter! { true } }
observe("Set#filter! without a block") { e = Set[1, 2].filter!; [e.class, e.size] }
observe("Set#reject! with changes") { s = Set[1, 2, 3]; [s.reject!(&:odd?), s] }
observe("Set#reject! without changes") { Set[1].reject! { false } }
observe("Set#reject! without a block") { e = Set[1, 2].reject!; [e.class, e.size] }
observe("Set#keep_if returns the receiver") { s = Set[1, 2, 3]; [s.keep_if(&:odd?).equal?(s), s] }
observe("Set#keep_if without a block") { e = Set[1, 2].keep_if; [e.class, e.size] }
observe("Set#delete_if returns the receiver") { s = Set[1, 2, 3]; [s.delete_if(&:odd?).equal?(s), s] }
observe("Set#delete_if without a block") { e = Set[1, 2].delete_if; [e.class, e.size] }
observe("Set#map! returns the receiver") { s = Set[1, 2]; [s.map! { _1 * 2 }.equal?(s), s] }
observe("Set#map! merges equal results") { Set[1, 2, 3].map! { _1 % 2 } }
observe("Set#map! without a block") { e = Set[1, 2].map!; [e.class, e.size] }
observe("Set#collect! returns the receiver") { s = Set[1, 2]; [s.collect! { _1 + 1 }.equal?(s), s] }
observe("Set#collect! without a block") { e = Set[1, 2].collect!; [e.class, e.size] }
observe("Set#reset after a member changed") { k = [1]; s = Set[k]; k << 2; s.reset; [s.include?([1, 2]), s.include?([1])] }
observe("Set#reset returns the receiver") { s = Set[1]; s.reset.equal?(s) }

observe("Set#classify") { Set[1, 2, 3, 4].classify(&:odd?) }
observe("Set#classify without a block") { e = Set[1, 2].classify; [e.class, e.size] }
observe("Set#classify of a subclass") { SubSet[1, 2].classify(&:odd?).values.map(&:class) }
observe("Set#divide with one parameter") { Set[1, 2, 3, 4].divide(&:odd?) }
observe("Set#divide with two parameters") { Set[1, 2, 4, 5, 7].divide { |a, b| (a - b).abs == 1 } }
observe("Set#divide with two parameters of one component") { Set[1, 2, 3].divide { |a, b| (a - b).abs <= 1 } }
observe("Set#divide with two parameters of a directed cycle") { Set[3, 1, 2, 9, 7, 8].divide { |a, b| (b - a) % 3 == 1 && (a / 3 == b / 3) } }
observe("Set#divide with two parameters of mutual relations") { Set[4, 1, 2, 3].divide { |a, b| [[1, 3], [3, 1], [2, 4], [4, 2]].include?([a, b]) }.to_a.map(&:to_a) }
observe("Set#divide with two parameters of one-way relations") { Set[1, 2, 3].divide { |a, b| [[1, 2], [2, 3], [3, 1]].include?([a, b]) }.to_a.map(&:to_a) }
observe("Set#divide with two parameters of chained relations") { Set[1, 2, 3, 4].divide { |a, b| [[1, 2], [2, 1], [3, 4], [4, 3], [2, 3], [3, 2]].include?([a, b]) }.to_a.map(&:to_a) }
observe("Set#divide with two parameters calls the block in order") { calls = []; Set[1, 2, 3].divide { |a, b| calls << [a, b]; [[1, 2], [2, 1]].include?([a, b]) }; calls }
observe("Set#divide with two parameters of nothing related") { Set[3, 1, 2].divide { |a, b| a == b } }
observe("Set#divide with two parameters of an empty Set") { Set[].divide { |a, b| a == b } }
observe("Set#divide without a block") { e = Set[1, 2].divide; [e.class, e.size] }
observe("Set#divide of a subclass") { r = SubSet[1, 2, 3].divide(&:odd?); [r.class, r.first.class] }
observe("Set#divide with two parameters of a subclass") { r = SubSet[1, 2, 4].divide { |a, b| (a - b).abs == 1 }; [r.class, r.first.class] }
observe("Set#flatten") { Set[1, Set[2, Set[3]]].flatten }
observe("Set#flatten of a subclass") { SubSet[1, Set[2]].flatten.class }
observe("Set#flatten of an Array member") { Set[[1, 2]].flatten }
observe("Set#flatten of a recursive Set") { s = Set[1]; s << s; s.flatten }
observe("Set#flatten leaves the receiver") { s = Set[1, Set[2]]; s.flatten; s }
observe("Set#flatten! with Sets") { s = Set[1, Set[2]]; [s.flatten!.equal?(s), s] }
observe("Set#flatten! without Sets") { Set[1].flatten! }
observe("Set#flatten! of a recursive Set") { s = Set[1]; s << s; s.flatten! }
observe("Set#join") { [Set[1, 2].join, Set[1, 2].join("-"), Set[1, [2, 3]].join(","), Set[].join] }
observe("Set#to_set") { s = Set[1]; s.to_set.equal?(s) }
observe("Set#to_set of a subclass") { s = SubSet[1]; [s.to_set.class, s.to_set.equal?(s)] }
check_raises("Set#to_set with a class", ArgumentError, "wrong number of arguments (given 1, expected 0)") { Set[1].to_set(SubSet) }
observe("Set#to_set with a block") { Set[1, 2].to_set { _1 * 2 } }
observe("Enumerable#to_set of an Array") { [1, 2, 2].to_set }
observe("Enumerable#to_set of a Range") { (1..3).to_set }
observe("Enumerable#to_set of a Hash") { {1 => 2}.to_set }
check_raises("Enumerable#to_set with a class", ArgumentError, "wrong number of arguments (given 1, expected 0)") { [1].to_set(SubSet) }
check_raises("Range#to_set with a class", ArgumentError, "wrong number of arguments (given 1, expected 0)") { (1..2).to_set(SubSet) }
observe("Enumerable#to_set with a block") { [1, 2].to_set { _1 * 2 } }
observe("Enumerable#to_set of a Struct") { Struct.new(:a, :b).new(1, 2).to_set }
observe("Enumerable#to_set of an Enumerator") { [3, 1].each.to_set }

observe("Set#compare_by_identity") { s = Set.new.compare_by_identity; a = "a"; s << a << "a".dup << a; [s.size, s.compare_by_identity?, s.include?(a), s.include?("a".dup)] }
observe("Set#compare_by_identity returns the receiver") { s = Set.new; s.compare_by_identity.equal?(s) }
observe("Set#compare_by_identity? of a new Set") { Set.new.compare_by_identity? }
observe("Set#compare_by_identity of a filled Set") { s = Set[1, 2]; s.compare_by_identity; [s.compare_by_identity?, s.include?(1), s.size] }
observe("Set#compare_by_identity of Objects") { a = Object.new; b = Object.new; s = Set.new.compare_by_identity; s << a << b << a; s.size }
observe("Set#compare_by_identity is kept by dup") { s = Set.new.compare_by_identity; [s.dup.compare_by_identity?, s.clone.compare_by_identity?] }
observe("Set#compare_by_identity is kept by |") { s = Set.new.compare_by_identity; s << "a".dup; (s | ["a"]).size }

observe("Set#freeze") { s = Set[1]; [s.freeze.equal?(s), s.frozen?] }
observe("Set#add of a frozen Set") { Set[1].freeze.add(2) }
observe("Set#<< of a frozen Set") { Set[1].freeze << 2 }
observe("Set#add of a frozen subclass") { SubSet[1].freeze.add(2) }
observe("Set#add? of a member of a frozen Set") { Set[1].freeze.add?(1) }
observe("Set#add? of a frozen Set") { Set[1].freeze.add?(3) }
observe("Set#delete of a frozen Set") { Set[1].freeze.delete(1) }
observe("Set#delete? of a member of a frozen Set") { Set[1].freeze.delete?(1) }
observe("Set#delete? of a missing element of a frozen Set") { Set[1].freeze.delete?(5) }
observe("Set#clear of a frozen Set") { Set[1].freeze.clear }
observe("Set#merge of a frozen Set") { Set[1].freeze.merge([2]) }
observe("Set#merge without arguments of a frozen Set") { Set[1].freeze.merge }
observe("Set#replace of a frozen Set") { Set[1].freeze.replace([2]) }
observe("Set#subtract of a frozen Set") { Set[1].freeze.subtract([1]) }
observe("Set#map! of a frozen Set") { Set[1].freeze.map! { _1 } }
observe("Set#collect! of a frozen Set") { Set[1].freeze.collect! { _1 } }
observe("Set#select! of a frozen Set") { Set[1].freeze.select! { true } }
observe("Set#filter! of a frozen Set") { Set[1].freeze.filter! { true } }
observe("Set#reject! of a frozen Set") { Set[1].freeze.reject! { false } }
observe("Set#keep_if of a frozen Set") { Set[1].freeze.keep_if { true } }
observe("Set#delete_if of a frozen Set") { Set[1].freeze.delete_if { false } }
observe("Set#reset of a frozen Set") { Set[1].freeze.reset }
observe("Set#flatten! of a frozen Set") { Set[1].freeze.flatten! }
observe("Set#flatten! of a frozen Set with Sets") { Set[Set[1]].freeze.flatten! }
observe("Set#compare_by_identity of a frozen Set") { Set[1].freeze.compare_by_identity }
observe("Set#| of a frozen Set") { s = Set[1].freeze; r = s | [2]; [r, r.frozen?] }
observe("Set#- of a frozen Set") { s = Set[1, 2].freeze; r = s - [2]; [r, r.frozen?] }
observe("Set#each of a frozen Set") { r = []; Set[1, 2].freeze.each { r << _1 }; r }
observe("Set#include? of a frozen Set") { Set[1].freeze.include?(1) }

observe("Set#dup of a Set") { a = Set[1]; b = a.dup; b << 2; [a, b, a.equal?(b)] }
observe("Set#dup of a frozen Set") { s = Set[1].freeze; d = s.dup; d << 2; [s.frozen?, d.frozen?, s, d] }
observe("Set#dup of a subclass") { SubSet[1].dup.class }
observe("Set#dup of a Set of Sets") { a = Set[Set[1]]; b = a.dup; a.first << 2; b }
observe("Set#clone of a Set") { a = Set[1]; b = a.clone; b << 2; [a, b, a.equal?(b)] }
observe("Set#clone of a frozen Set") { s = Set[1].freeze; c = s.clone; [c.frozen?, c] }
observe("Set#clone of a frozen Set stays frozen") { Set[1].freeze.clone << 2 }
observe("Set#clone of a subclass") { SubSet[1].clone.class }

observe("Set is an Enumerable") { [Set[1].is_a?(Enumerable), Set.ancestors.first(2), Set.superclass] }
observe("Set#map") { Set[3, 1, 2].map { _1 * 2 } }
observe("Set#select") { [Set[3, 1, 2].select(&:odd?), Set[3, 1, 2].reject(&:odd?), Set[3, 1, 2].filter(&:odd?)] }
observe("Set#sort") { Set[3, 1, 2].sort }
observe("Set#min and max") { s = Set[3, 1, 2]; [s.min, s.max, s.minmax, s.sum, s.count, s.first, s.first(2)] }
observe("Set#group_by") { Set[3, 1, 2].group_by(&:odd?) }
observe("Set#partition") { Set[3, 1, 2].partition(&:odd?) }
observe("Set#filter_map") { Set[3, 1, 2].filter_map { _1 * 2 if _1.odd? } }
observe("Set#each_slice") { Set[3, 1, 2].each_slice(2).to_a }
observe("Set#each_with_index") { Set[3, 1, 2].each_with_index.to_a }
observe("Set#each_with_object") { Set[1, 2].each_with_object([]) { |x, a| a << x } }
observe("Set#zip") { Set[1, 2].zip([3, 4]) }
observe("Set#to_h") { Set[[1, 2]].to_h }
observe("Set#sort_by") { Set[3, 1, 2].sort_by { -_1 } }
observe("Set#find") { Set[3, 1, 2].find(&:even?) }
observe("Set#inject") { Set[3, 1, 2].inject(:+) }
observe("Set#any?") { [Set[1].any?, Set[].any?, Set[1, 2].any?(2), Set[1, 2].all?(Integer)] }
observe("Set#tally") { Set[1, 2].tally }
observe("Set#flat_map") { Set[1, 2].flat_map { [_1, _1] } }
observe("Set#lazy") { Set[1, 2, 3].lazy.map { _1 * 2 }.first(2) }
observe("Set#to_set in a Hash value") { {a: [1, 1, 2].to_set} }
observe("Set#methods") { [(Set.instance_methods(false) - [:instance_variables]).size, Set.singleton_methods(false)] }
require "pp"
check("Set#pretty_print", [Set, "Set[1, 2]\n", "Set[]\n"]) { [Set.instance_method(:pretty_print).owner, PP.pp(Set[1, 2], +""), PP.pp(Set.new, +"")] }
check("Set#pretty_print_cycle", "Set[1, Set[...]]\n") do
  set = Set[1]
  set << set
  PP.pp(set, +"")
end

check("Set#instance_variables", [[], [:@label]]) do
  labeled = Set[1]
  labeled.instance_variable_set(:@label, "x")
  [Set[1].instance_variables, labeled.instance_variables]
end

check_finish
