require_relative "check"

BROKEN = File.join(__dir__, "syntax_error_fixtures/broken.rb")

%i[load require].each do |name|
  observe("Kernel##{name} of a file with a syntax error") do
    send(name, BROKEN)
  rescue SyntaxError => error
    [error.class, error.message, error.path]
  end
end

check_finish
