def a = BigDecimal.save_rounding_mode { return 5 }
def b = BigDecimal.save_rounding_mode { break 6 }
p a, b; p BigDecimal("1") + 1
p catch(:x) { BigDecimal.save_rounding_mode { throw :x, 7 } }; p BigDecimal("1") + 1
begin; BigDecimal.save_rounding_mode { raise "q" }; rescue => e; p e; end; p BigDecimal("1") + 1
def c = BigDecimal.save_rounding_mode { begin; raise ArgumentError, "in"; rescue ArgumentError; return 8; end }
p c; p BigDecimal("1") + 1
