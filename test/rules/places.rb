require_relative "case"

Case.try("the places that a program is started with stand before those of the library, as on CRuby") do |joined, name|
  asked = ->(tool) { joined.run("puts $:.take_while { |place| !place.include?(\"/lib/ruby/\") }, $:.equal?($LOAD_PATH)", tool: tool, options: ["-I#{name}a", "-I/#{name}b"], more: { "RUBYLIB" => ":/#{name}c::#{name}d" }).first.lines }
  Case.expect(asked.(true), asked.(false)) & Case.expect(5, asked.(true).size)
end
