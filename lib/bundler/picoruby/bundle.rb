require "bundler"
require_relative "../picoruby"

module Bundler
  module Picoruby
    module Command
      def command?(command)
        command == "picoruby" || super
      end

      def exec_command(command, args)
        return super unless command == "picoruby"
        Picoruby.dir = ENV.delete("PICORUBY_BUNDLER_HOME")
        Picoruby.run(args)
      end
    end
  end
end

Bundler::Plugin.singleton_class.prepend(Bundler::Picoruby::Command)
load Gem.bin_path("bundler", "bundle")
