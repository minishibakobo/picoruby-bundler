class Traces
  WIDTH = 8

  def initialize(directory) = @directory = directory

  def path(pid) = File.join(@directory, pid.to_s)

  def steps(pid) = File.file?(path(pid)) ? File.binread(path(pid), WIDTH).unpack1("Q").to_i : 0

  def held(pid)
    return yield unless File.file?(path(pid))

    begin
      signal(pid, 1)
      yield
    ensure
      signal(pid, 0)
    end
  end

  private

  def signal(pid, value) = File.binwrite(path(pid), [value].pack("Q"), WIDTH)
end
