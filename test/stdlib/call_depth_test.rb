require_relative "check"

def plain(depth) = depth == 0 ? :end : plain(depth - 1)
def block(depth) = depth == 0 ? :end : [1].map { block(depth - 1) }.first
def sorted(depth) = depth == 0 ? :end : [1].sort_by { sorted(depth - 1); 0 }.size
def evaluated(depth) = depth == 0 ? :end : eval("evaluated(depth - 1)")

def endless(kind)
  case kind
  when :plain then endless(kind)
  when :block then [1].each { endless(kind) }
  when :sort_by then [1].sort_by { endless(kind) }
  when :gsub then "a".gsub(/a/) { endless(kind) }
  when :eval then eval("endless(kind)")
  when :send then send(:endless, kind)
  when :instance_eval then instance_eval { endless(kind) }
  end
end

class EndlessString
  def to_s = "#{EndlessString.new}"
end

check("depth.of plain calls", :end) { plain(5000) }
check("depth.of calls through a block", :end) { block(1500) }
check("depth.of calls through sort_by", 1) { sorted(1000) }
check("depth.of calls through eval", :end) { evaluated(1000) }

%i[plain block sort_by gsub eval send instance_eval].each do |kind|
  check("SystemStackError.raised by endless #{kind} calls", :rescued) do
    endless(kind)
  rescue SystemStackError
    :rescued
  end
end
check("SystemStackError.raised by an endless to_s", :rescued) do
  EndlessString.new.to_s
rescue SystemStackError
  :rescued
end
check("depth.of plain calls after SystemStackError", :end) { plain(5000) }

check_finish
