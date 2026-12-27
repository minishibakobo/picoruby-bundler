require "etc"

module Parallel
  JOBS = Integer(ENV["JOBS"] || Etc.nprocessors)

  def self.each_in_order(items, work, jobs: JOBS)
    waiting = Queue.new
    results = items.map { Queue.new }
    items.zip(results) { |pair| waiting << pair }
    waiting.close
    workers = Array.new([jobs, items.size].min) do
      Thread.new do
        while (item, result = waiting.pop)
          result << (begin
            [work.call(item)]
          rescue Exception => e
            e
          end)
        end
      end
    end
    results.each do |result|
      value = result.pop
      raise value if value.is_a?(Exception)
      yield value.first
    end
    workers.each(&:join)
  end
end
