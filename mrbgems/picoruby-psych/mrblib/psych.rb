Object.__send__(:remove_const, :YAML)
autoload :YAML, "yaml.rb"

module Psych
  autoload :SyntaxError, "psych/syntax_error.rb"

  class ClassLoader
    private

    def path2class(path)
      path.split("::").inject(Object) do |place, name|
        raise ArgumentError, "undefined class/module #{path}" unless place.const_defined?(name)

        found = place.const_get(name)
        raise TypeError, "#{path} does not refer to class/module" unless found.is_a?(Module)

        found
      end
    end
  end

  class Parser
    private

    def _native_parse(handler, yaml, path)
      raise Psych::Exception, "parser is already parsing, it cannot be reused from a handler callback" if @__parsing

      @__parsing = true
      __open(yaml.respond_to?(:read) ? yaml : yaml.to_str)
      while (event = __event)
        raise Psych::SyntaxError.new(path, *event[1]) if event[0] == :error

        handler.event_location(*event[2])
        handler.__send__(event[0], *event[1])
        break if event[0] == :end_stream || event[0] == :empty
      end
      self
    ensure
      @__parsing = false
    end

    public

    def mark
      Mark.new(*__mark)
    end
  end

  module Visitors
    class ToRuby
      private

      def build_exception(klass, message)
        made = klass.allocate
        ::Exception.instance_method(:initialize).bind_call(made, message)
        made
      end
    end
  end
end
