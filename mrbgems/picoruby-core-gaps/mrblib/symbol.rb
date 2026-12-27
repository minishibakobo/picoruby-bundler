class Symbol
  alias to_s name
  alias id2name name

  def to_proc
    name = self
    ->(object, *arguments, **keywords, &block) { object.public_send(name, *arguments, **keywords, &block) }
  end
end
