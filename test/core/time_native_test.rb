require_relative "check"
ENV["TZ"] = "America/New_York"

class TokyoZone
  def utc_to_local(time) = time + 32_400
  def local_to_utc(time) = time - 32_400
  def abbr(_time) = "XST"
  def dst?(_time) = false
  def name = "Tokyo"
end

class TimeOfKind < Time; end

FORMAT = "%Y %C %y %m %d %e %j %H %k %I %l %M %S %L %N %z %:z %::z %:::z %Z %A %a %^b %B %p %P %#p %u %w %G %V %g %U %W %s %c %x %X %D %F %T %R %r %v %3N %12N %-m %_d %010Y %^10a %#Z %::::z %5z %_8z %+ %Q %%"

[["America/New_York", [2004, 4, 4], [2004, 10, 31]], ["Europe/London", [2021, 3, 28], [2021, 10, 31]], ["Australia/Lord_Howe", [2021, 4, 4], [2021, 10, 3]], ["Pacific/Apia", [2011, 12, 30], [2011, 12, 31]]].each do |zone, *days|
  observe("Time.local around the changes of the clock in #{zone}") do
    ENV["TZ"] = zone
    days.map { |day| (0..5).flat_map { |hour| [0, 30].map { |minute| Time.local(*day, hour, minute).then { "#{it.to_i} #{it.zone} #{it.dst?}" } } } }
  ensure
    ENV["TZ"] = "America/New_York"
  end
end

[Time.at(1_700_000_000, 123_456_789, :nsec), Time.utc(1969, 12, 31, 23, 59, 59.5), Time.new(2024, 12, 30, 0, 5, 9, "-03:25:45"), Time.utc(-44, 3, 15), Time.utc(12_345, 6, 7)].each_with_index do |time, index|
  observe("Time#strftime of time #{index}") { time.strftime(FORMAT) }
  observe("Time#inspect of time #{index}") { [time.inspect, time.to_s, time.iso8601, time.xmlschema(11), time.ctime, time.to_a] }
  observe("Marshal.dump of time #{index}") { Marshal.load(Marshal.dump(time)).then { [it == time, it.nsec, it.utc_offset] } } unless index > 2
end

{
  "a Float" => -> { [Time.at(1.7).utc.inspect, Time.at(1.7).to_f, Time.at(1.7) - Time.at(1), Time.at(-0.1).to_r, Time.at(1.7).nsec] }, "units" => -> { [Time.at(0, 5).nsec, Time.at(0, 5, :millisecond).nsec, Time.at(1.5, 2, :nsec).nsec] }, "an unknown unit" => -> { Time.at(0, 5, :foo) },
  "nil" => -> { Time.at(nil) }, "a String" => -> { Time.at("1") }, "an unknown keyword" => -> { Time.at(1, nsec: 1) }, "a Time" => -> { Time.at(Time.at(5, in: "+09:00")).utc_offset }
}.each { |name, call| observe("Time.at of #{name}") { call.call } }

{
  "a month out of range" => -> { Time.utc(2000, 13) }, "a day out of range" => -> { Time.utc(2000, 1, 32) }, "a day past the month" => -> { Time.utc(2000, 2, 31) }, "24:00" => -> { Time.utc(2000, 1, 1, 24) }, "24:01" => -> { Time.utc(2000, 1, 1, 24, 1) },
  "a month name" => -> { Time.utc(2000, "feb", 3) }, "ten arguments" => -> { Time.utc(1, 2, 3, 4, 5, 2006, 0, 0, false, nil) }, "a Rational" => -> { Time.utc(2000, 1, 1, 0, 0, Rational(1, 3)).subsec }, "microseconds" => -> { Time.utc(2000, 1, 1, 0, 0, 0, 500.5).nsec }
}.each { |name, call| observe("Time.utc with #{name}") { call.call } }

["+09:00", "+0900", "+09", "-00:00", "UTC", "Z", "A", "M", "Y", "J", "+25:00", "Asia/Tokyo", 3600, 86_400].each { |zone| observe("Time.new in #{zone}") { Time.new(2000, 1, 1, 0, 0, 0, zone).then { [it.to_i, it.utc_offset, it.utc?, it.zone] } } }
["2000-01-02 03:04:05.123456789", "2000-01-02T03:04:05Z", "2000-12-31 23:59:59 +0900", "2000", "2000-01-02", "2000-13-02 03:04:05", "2000-01-32 00:00:00", "2000-01-01 00:00", "abc"].each { |text| observe("Time.new of #{text}") { Time.new(text).then { [it.inspect, it.nsec] } } }

check("Time.new with a zone object", [946_652_400, 32_400, TokyoZone, "XST +0900", TokyoZone, 9, 32_400]) { time = Time.new(2000, 1, 1, 0, 0, 0, TokyoZone.new); [time.to_i, time.utc_offset, time.zone.class, time.strftime("%Z %z"), (time + 1).zone.class, Time.at(0, in: TokyoZone.new).hour, Time.now(in: TokyoZone.new).utc_offset] }
check("Time#localtime with a zone object", [9, 9]) { [Time.at(0).localtime(TokyoZone.new).hour, Time.at(0).getlocal(TokyoZone.new).hour] }
check("Time#+ and Time#- are exact", ["1999-12-31 23:59:59 2/3 UTC", 1, Rational(-9, 10)]) { [(Time.utc(2000, 1, 1) - Rational(1, 3)).inspect, (Time.at(0, 1, :nsec) + 5).nsec, (Time.at(0) - Rational(9, 10)).to_r] }
check_raises("Time#+ of a Time", TypeError, "time + time?") { Time.at(0) + Time.at(0) }
check_raises("Time#- of nil", TypeError, "can't convert NilClass into an exact number") { Time.at(0) - nil }
check("Time#round with floor and ceil", [Rational(12_346, 10_000), Rational(12_345, 10_000), Rational(12_346, 10_000), 2r]) { time = Time.at(1, 234_567_891, :nsec); [time.round(4), time.floor(4), time.ceil(4), time.ceil].map(&:to_r) }
check("Time#<=> and Time#==", [-1, nil, false, true, true]) { [Time.at(0) <=> Time.at(0, 1, :nsec), Time.at(0) <=> 1, Time.at(0) == 1, Time.at(1) == Time.at(1.0), Time.at(1).eql?(Time.at(1.0))] }
check("Time#hash", true) { Time.at(1).hash == Time.at(1).utc.hash }
check("Time#deconstruct_keys", {year: 2000, zone: "UTC"}) { Time.utc(2000).deconstruct_keys(%i[year zone]) }
check("the classes of a subclass of Time", [TimeOfKind, TimeOfKind, Time, TimeOfKind, TimeOfKind]) { [TimeOfKind.now, TimeOfKind.at(1), TimeOfKind.at(1) + 1, TimeOfKind.utc(2000), TimeOfKind.at(1).getlocal].map(&:class) }
check("Time.at by way of ruby2_keywords", 32_400) { forward = ->(*arguments) { Time.at(*arguments) }; forward.ruby2_keywords; forward.call(0, in: "+09:00").utc_offset }
check("File.utime and File.mtime", [123_456_789, 987_654_321]) { path = "/tmp/picoruby_time_#{Process.pid}"; File.write(path, ""); File.utime(Time.at(1, 987_654_321, :nsec), Time.at(1, 123_456_789, :nsec), path); [File.mtime(path).nsec, File.atime(path).nsec].tap { File.delete(path) } }

check_finish
