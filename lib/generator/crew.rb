require "etc"

module Crew
  def self.map(items, size = Etc.nprocessors)
    queue = items.each_with_index.to_a
    results = Array.new(items.size)
    Array.new(size) do
      Thread.new do
        while (item, index = queue.shift)
          results[index] = apart { yield(item) }
        end
      end
    end.each(&:join)
    results
  end

  def self.apart
    reader, writer = IO.pipe(binmode: true)
    pid = fork do
      reader.close
      writer.write(Marshal.dump(yield))
      writer.close
      exit!(0)
    end
    writer.close
    text = reader.read
    Process.wait(pid)
    abort("a part of the work failed") unless $?.success?
    Marshal.load(text)
  end
end
