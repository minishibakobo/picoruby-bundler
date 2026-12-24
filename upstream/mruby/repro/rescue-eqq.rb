module M
  def self.===(e) = e.message == "x"
end
begin
  raise "x"
rescue M => e
  p :rescued
end rescue p [:missed, $!.message]
begin
  raise "x"
rescue *[M]
  p :rescued_splat
end
