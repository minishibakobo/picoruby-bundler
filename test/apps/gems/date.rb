require "date"
day = Date.new(2026, 12, 30)
puts day, day + 3, day >> 2, day.next_month, day.strftime("%Y/%m/%d %a"), day.cwday, day.yday, day.cweek, day.leap?
puts Date.parse("2024-02-29").next_year, Date.strptime("03/04/2025", "%d/%m/%Y"), Date.valid_date?(2025, 2, 29)
p (Date.new(2027, 1, 1) - day).to_i, day === DateTime.new(2026, 12, 30, 12), (day..day + 2).map(&:day), day <=> day + 1
time = DateTime.parse("2026-12-30T01:02:03+09:00")
puts time, time.new_offset(0), time.iso8601, time.to_time.utc, time.to_date
p Date._parse("10:20:30 2001-02-03"), day.step(day + 10, 5).map(&:to_s)
begin
  Date.parse("nonsense")
rescue Date::Error => error
  p error.class
end
