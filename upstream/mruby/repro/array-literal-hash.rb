p [1, a: 2]
p [a: 1]
h = {b: 1}
p [1, **h], [*[1], c: 3]
def r = (return 1, a: 2)
p r
def y() = yield(1, a: 2)
y { |*x| p x }
x = 1, {a: 2}
p x
