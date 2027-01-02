require "rbconfig"
require "socket"

module Cut
  DONE = "STAND_CUT"
  LOOPBACK = ["lo", 0x49].pack("a16s@40").freeze
  UP = 0x8914

  module_function

  def off(file)
    return if ENV[DONE]

    exec({ DONE => "1", **ENV.keys.grep(/proxy/i).to_h { |name| [name, nil] } }, "unshare", *("--map-root-user" unless Process.uid.zero?), "--net", RbConfig.ruby, file, *ARGV)
  rescue SystemCallError => error
    abort("no place without a network: #{error.message}")
  end

  def open
    Socket.open(:INET, :DGRAM) { |socket| socket.ioctl(UP, LOOPBACK.dup) }
  end

  def asked
    names, values = File.readlines("/proc/net/snmp").grep(/\AIp: /).map(&:split)
    six = File.file?("/proc/net/snmp6") ? File.read("/proc/net/snmp6")[/^Ip6OutNoRoutes\s+(\d+)/, 1] : 0
    names.zip(values).to_h.fetch("OutNoRoutes").to_i + six.to_i
  end
end
