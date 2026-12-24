class T
  def method_missing(n, *a) = [n, a]
  def respond_to_missing?(*) = true
  private def hid = 1
  protected def pro = 2
end
def t = (yield rescue "#{$!.class}: #{$!.message}")
p t { T.new.hid }, t { T.new.pro }, t { T.new.puts(1) }, t { T.new.public_send(:hid) }, t { [T.new].map(&:hid) }
