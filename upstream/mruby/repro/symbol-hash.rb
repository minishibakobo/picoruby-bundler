p [:a].hash == [:b].hash
p({ a: 1 }.hash == { b: 1 }.hash)
cache = {}
fetch = ->(key) { cache[[key].hash] ||= key }
p [fetch.(:email), fetch.(:age)]
