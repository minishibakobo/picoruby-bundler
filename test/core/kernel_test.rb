require_relative "check"

%i[Pathname autoload autoload? load require_relative select system trap].each do |name|
  check("Kernel.#{name} is a module function", [true, true, false]) { [Kernel.respond_to?(name), Kernel.private_method_defined?(name), Kernel.method_defined?(name)] }
end
check("Kernel.select", [1, 1, 0]) do
  reader, writer = IO.pipe
  writer.write("x")
  ready = Kernel.select([reader], [writer], [], 1)
  reader.close
  writer.close
  ready.map(&:size)
end
check("Kernel.select timeout", nil) do
  reader, writer = IO.pipe
  result = Kernel.select([reader], nil, nil, 0.05)
  reader.close
  writer.close
  result
end
check("Kernel#select", [1, 0, 0]) do
  reader, writer = IO.pipe
  writer.write("x")
  ready = select([reader], nil, nil, 1)
  reader.close
  writer.close
  ready.map(&:size)
end
check("Kernel.system", [true, false]) { [Kernel.system("true"), Kernel.system("false")] }
check("Kernel.Pathname", "a/b") { Kernel.Pathname("a/b").to_s }
check("Kernel.autoload?", nil) { Kernel.autoload?(:KernelTestNothing) }

check_finish
