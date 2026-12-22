alias $ruby_command_error $!
begin
  raise "x"
rescue => e
  print $ruby_command_error.message
  e
end
