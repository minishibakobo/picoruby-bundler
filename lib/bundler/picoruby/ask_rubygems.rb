require_relative "../picoruby"

method, count, *rest = ARGV
activated = rest.shift(Integer(count))
known = []
answer =
  begin
    activated.each { gem(*it.split("=", 2)) }
    known = Gem.loaded_specs.keys
    { "value" => Gem.public_send(method, *rest) }
  rescue Gem::LoadError, Gem::GemNotFoundException, ArgumentError => e
    { "error" => [e.class.name, e.message] }
  end
records = Gem.loaded_specs.except(*known).values.map { Bundler::Picoruby.spec_record(it, true) }
puts Bundler::Picoruby.literals(answer, *records)
