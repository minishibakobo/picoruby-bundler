require_relative "check"

check("defined?(DRb) before require", nil) { defined?(DRb) }

require "drb/drb"

class DrbTestFront
  def greet(name)
    "hello #{name}"
  end
end

check("DRb::DRbError is a subclass of RuntimeError", RuntimeError) { DRb::DRbError.superclass }
check("DRb::DRbServerNotFound is a subclass of DRb::DRbError", DRb::DRbError) { DRb::DRbServerNotFound.superclass }
check_raises("DRb.current_server without a server", DRb::DRbServerNotFound) { DRb.current_server }
check("DRb.current_server rescued with DRb::DRbServerNotFound", :no_server) do
  begin
    DRb.current_server
  rescue DRb::DRbServerNotFound
    :no_server
  end
end

server = DRb.start_service("druby://127.0.0.1:0", DrbTestFront.new)
check("DRb.start_service on a free port", true) { server.uri.start_with?("druby://127.0.0.1:") }
check("DRb.current_server after DRb.start_service", true) { DRb.current_server.equal?(server) }
check("DRbObject.new_with_uri calls the front object", "hello pico") do
  DRbObject.new_with_uri(server.uri).greet("pico")
end
DRb.stop_service

check_finish
