require "mcp"

class Greet < MCP::Tool
  description "Greets a person"
  input_schema(properties: { name: { type: "string" }, times: { type: "integer" } }, required: ["name"])

  def self.call(name:, times: 1, server_context: nil)
    MCP::Tool::Response.new([{ type: "text", text: Array.new(times) { "hello #{name}" }.join(", ") }])
  end
end

class Break < MCP::Tool
  description "Raises"

  def self.call(server_context: nil) = raise("broken")
end

server = MCP::Server.new(name: "judge", version: "1.0.0", tools: [Greet, Break])
MCP::Server::Transports::StdioTransport.new(server).open
