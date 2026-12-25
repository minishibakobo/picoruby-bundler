require_relative "check"

t = Time.at(1_000_000_000, 123456, :usec).utc

check("Time#tv_sec returns the seconds since the epoch", 1_000_000_000) { t.tv_sec }
check("Time#tv_usec returns the microseconds", 123456) { t.tv_usec }
check("Time#tv_nsec returns the nanoseconds", 123456000) { t.tv_nsec }
check("Time#tv_sec truncates toward the second", [1, 0]) { [Time.at(1.9).tv_sec, Time.at(1).tv_usec] }

Seconds = Struct.new(:value) do
  def to_int = value.to_i
  def to_r = value.to_r
end
check("Time.at of an object with to_int and to_r", [900, 500_000]) { [Time.at(Seconds.new(900)).to_i, Time.at(Seconds.new(1.5)).usec] }
check("Time.at of a Time", [123456, true, false]) { [Time.at(t).usec, Time.at(t).utc?, Time.at(Time.at(1)).utc?] }
check("Time.at with in", ["1970-01-01T09:00:05+09:00", true]) { [Time.at(5, in: "+09:00").strftime("%FT%T%:z"), Time.at(5, in: "UTC").utc?] }
check("Time.now with in", [32400, true]) { [Time.now(in: "+09:00").utc_offset, Time.now(in: "UTC").utc?] }
check("Time#to_r", [Rational(3, 2), Rational(-3, 2)]) { [Time.at(1.5).to_r, Time.at(-1.5).to_r] }
check_raises("Time.at of a String", TypeError, "can't convert String into an exact number") { Time.at("5") }

check_finish
