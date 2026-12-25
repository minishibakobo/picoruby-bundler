module RequireLoading
  @files = {}
  @waiting = {}

  def self.run(path)
    task = Task.current
    while (loading = @files[path])
      return false if waits_for?(loading[0], task)
      wait(task, path, loading[1])
    end
    return false if $LOADED_FEATURES.include?(path)
    done = Queue.new
    @files[path] = [task, done]
    begin
      yield
    ensure
      @files.delete(path)
      done.close
    end
  end

  def self.waits_for?(other, task)
    until other.equal?(task)
      loading = @files[@waiting[other]]
      return false unless loading
      other = loading[0]
    end
    true
  end

  def self.wait(task, path, done)
    @waiting[task] = path
    done.pop
  ensure
    @waiting.delete(task)
  end
end

module Kernel
  def __require_found(path)
    path = __require_real_path(path)
    RequireLoading.run(path) { __require_load_file(path) }
  end
end
