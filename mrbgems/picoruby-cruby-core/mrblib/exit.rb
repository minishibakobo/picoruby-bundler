module Process
  def self.argv0 = @argv0 ||= $0.dup.freeze
end
