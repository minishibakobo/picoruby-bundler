def t(name) = (r = yield; puts "#{name}: #{r.class} #{r.inspect}") rescue puts("#{name}: raised #{$!.class} #{$!.message}")
def BD(x, *a) = BigDecimal(x, *a)
vals = %w[0 -0 1 -1 1.1 2.25 -3.75 1e30 1e-30 123456789.987654321 NaN Infinity -Infinity]
vals.each { |v| x = BD(v)
  %i[to_s to_i to_f to_r abs -@ +@ sqrt_ frac fix floor ceil round truncate sign exponent precs precision scale n_significant_digits split hash_ zero? nonzero? nan? infinite? finite? inspect _dump].each { |m| t("#{v}.#{m}") { m == :sqrt_ ? x.sqrt(10) : m == :hash_ ? (x.hash == BD(v).hash) : x.__send__(m) } }
  vals.each { |w| y = BD(w); %i[+ - * / % ** <=> == < >= div divmod remainder coerce quo].each { |m| next if m == :** && w.size > 5; t("#{v} #{m} #{w}") { x.__send__(m, y) } } }
  [0, 3, 2.5].each { |w| %i[+ - * / == <].each { |m| t("#{v} #{m} #{w}") { x.__send__(m, w) }; t("#{w} #{m} #{v}") { w.__send__(m, x) } } } }
["", "x", "1x", " 1 ", "1_000", nil, :a, [], 1.5, 2r].each { |v| t("BigDecimal(#{v.inspect})") { BD(v) } }
t("float prec") { BD(1.23456789, 5) }
t("exception false") { BigDecimal("x", exception: false) }
t("mode") { BigDecimal.mode(BigDecimal::ROUND_MODE, :half_even) }
t("save") { BigDecimal.save_rounding_mode { BigDecimal.mode(BigDecimal::ROUND_MODE, :up); BD("2.5").round.to_s } }
t("save raise") { BigDecimal.save_rounding_mode { raise ArgumentError, "mine" } }
t("limit") { BigDecimal.limit }
t("dup") { x = BD("1"); x.dup.equal?(x) }
t("to_s F") { BD("1234567.891").to_s("3F") }
t("frozen") { BD("1").frozen? }
t("hash key") { { BD("1.0") => 1 }[BD("1")] }
t("sort") { [BD("3"), BD("1"), 2].sort.map(&:to_s) }
t("sum") { [BD("3"), BD("1.5"), 2].sum }
t("max") { [BD("3"), BD("1.5")].max }
t("format") { format("%.3f", BD("1.23456")) }
t("new") { BigDecimal.new("1") }
t("class") { [BigDecimal.superclass, BD("1").is_a?(Numeric), BigDecimal === BD("1")] }
