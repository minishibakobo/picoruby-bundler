require "digest"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "shellwords"

module Bundler
  module Picoruby
    class BuildInputs
      VARIABLES = %w[
        CC CXX LD AR CFLAGS CXXFLAGS LDFLAGS CONFIG SPINEL PRISM PICORB_DEBUG PICORB_NO_LIBC_ALLOC CPATH C_INCLUDE_PATH
        LIBRARY_PATH PKG_CONFIG_PATH PKG_CONFIG_LIBDIR SDKROOT MACOSX_DEPLOYMENT_TARGET
      ].freeze
      HEADERS = %w[stdio.h stdlib.h math.h pthread.h sys/socket.h iconv.h].freeze
      LIBRARIES = %w[c m iconv].flat_map { |name| %w[a so dylib].map { |extension| "lib#{name}.#{extension}" } }.push("libc.so.6", "libm.so.6").freeze

      def self.of(source, revision, files, spinel = nil)
        compiler = Shellwords.split(ENV["CC"] || "gcc")
        flags = Shellwords.split(ENV["CFLAGS"].to_s)
        new({
          "revision" => revision,
          "checkout" => run("git", "-C", source, "rev-parse", "HEAD") + digest(run("git", "-C", source, "diff", "HEAD", "--submodule=diff", "--", ".", ":!build")),
          "ruby" => RUBY_DESCRIPTION,
          "variables" => ENV.slice(*VARIABLES),
          "compiler" => run(*compiler, "--version") + run(*compiler, "-dumpmachine"),
          "headers" => digest(run(*compiler, *flags, "-E", "-x", "c", "-", stdin_data: HEADERS.map { |name| "#if __has_include(<#{name}>)\n#include <#{name}>\n#endif\n" }.join)),
          "libraries" => LIBRARIES.to_h { |name| [name, library(run(*compiler, "-print-file-name=#{name}").strip)] }.compact,
          "files" => files.to_h { |path, file| [path, digest(File.binread(file))] }
        }.merge({ "spinel" => spinel }.compact))
      end

      def self.run(*command, stdin_data: "")
        Open3.capture2e(*command, stdin_data: stdin_data).first
      rescue SystemCallError => e
        e.class.name
      end

      def self.digest(text) = ::Digest::SHA256.hexdigest(text)

      def self.library(path) = File.absolute_path?(path) && File.file?(path) ? digest(File.binread(path)) : nil

      def self.read(record)
        values = JSON.parse(File.read(record))
        values.is_a?(Hash) ? values : {}
      rescue Errno::ENOENT, JSON::ParserError
        {}
      end

      attr_reader :values

      def initialize(values)
        @values = values
      end

      def built?(record, binary)
        recorded = self.class.read(record)
        recorded["inputs"] == values && File.file?(binary) && recorded["binary"] == ::Digest::SHA256.file(binary).hexdigest
      end

      def changed_files(record)
        recorded, binary = self.class.read(record).values_at("inputs", "binary")
        return unless binary && recorded.is_a?(Hash) && recorded.except("files") == values.except("files") && recorded["files"].keys == values["files"].keys
        values["files"].reject { |path, digest| recorded["files"][path] == digest }.keys
      end

      def write(record, binary)
        File.write("#{record}.new", JSON.generate("inputs" => values, "binary" => ::Digest::SHA256.file(binary).hexdigest))
        File.rename("#{record}.new", record)
      end

      def self.forget_binary(record)
        recorded = read(record)
        File.write(record, JSON.generate(recorded.merge("binary" => nil))) unless recorded.empty?
      end
    end
  end
end
