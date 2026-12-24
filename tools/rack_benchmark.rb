Rails.logger.level = :error
application = Rails.application
request = lambda do |path|
  status, _, body = application.call(Rack::MockRequest.env_for(path, "HTTP_HOST" => "127.0.0.1", "REMOTE_ADDR" => "127.0.0.1"))
  size = 0
  body.each { size += it.bytesize }
  body.close if body.respond_to?(:close)
  [status, size]
end
count = Integer(ENV["REQUESTS"] || 200)
paths = (ENV["PATHS"] || "/").split(",")
paths.each { |path| (count / 4).times { request.call(path) } }
ENV["PROFILE_ON"] = "1"
paths.each do |path|
  times = Array.new(5) do
    start = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
    (count / 5).times { request.call(path) }
    (Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - start) * 1000 / (count / 5)
  end
  puts "%s %s %.2f ms (%s)" % [path, request.call(path).join(" "), times.sort[2], times.map { "%.2f" % it }.join(" ")]
end
