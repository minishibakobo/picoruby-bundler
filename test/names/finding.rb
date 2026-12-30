Finding = Data.define(:file, :line, :rule, :detail) do
  def to_line = "#{file}:#{line}: #{rule}: #{detail}"
end
