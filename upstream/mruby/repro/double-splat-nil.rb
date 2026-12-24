def f(*a, **k) = [a, k]
p f(**nil), {**nil}, {a: 1, **nil}
