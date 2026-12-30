require "bundler"
require "json"
require "prism"
require_relative "files"

DIRECTIVE = /\A# frozen_string_literal: (true|false)\z/
parsed = PARSED.to_h { |path| [path, Prism.parse_file(path)] }

def rubocop
  output, errors, status = Bundler.with_unbundled_env do
    Open3.capture3({ "BUNDLE_GEMFILE" => File.join(__dir__, "Gemfile") }, "bundle", "exec", "rubocop", "--format", "json", "--cache", "false", "--", *FOR_CRUBY)
  end
  report = JSON.parse(output)
  inspected = report["files"].map { |file| file["path"] }
  problems = inspected.sort == FOR_CRUBY.sort ? [] : ["inspected #{inspected.size} of #{FOR_CRUBY.size} files"]
  allowed = File.readlines(File.join(__dir__, "allowed.txt"), chomp: true).to_h { |line| [line.split(" | ").first(3), line.split(" | ")[3]] }
  problems.concat(allowed.select { |_, reason| reason.to_s.empty? }.map { |key, _| "allowed.txt gives no reason for #{key.join(" | ")}" })
  unused = allowed.keys
  report["files"].each do |file|
    lines = File.readlines(file["path"], chomp: true)
    file["offenses"].each do |offense|
      key = [file["path"], offense["cop_name"], lines[offense["location"]["start_line"] - 1].strip]
      unused.delete(key)
      problems << "#{file["path"]}:#{offense["location"]["start_line"]}: #{offense["cop_name"]}: #{offense["message"]}" unless allowed.key?(key)
    end
  end
  problems + unused.map { |key| "allowed.txt has a line that nothing needs: #{key.join(" | ")}" }
rescue JSON::ParserError
  ["rubocop exited #{status.exitstatus}: #{output}#{errors}"]
end

report("static",
  "the files are found" => FOR_CRUBY.size > 20 && FOR_PICORUBY.size > 50 ? [] : ["#{PARSED.size} files, #{FOR_CRUBY.size} for CRuby, #{FOR_PICORUBY.size} for PicoRuby"],
  "syntax" => parsed.flat_map { |path, result| result.errors.map { |error| "#{path}:#{error.location.start_line}: #{error.message}" } },
  "comments" => parsed.flat_map { |path, result| result.comments.reject { |comment| comment.slice.match?(DIRECTIVE) }.map { |comment| "#{path}:#{comment.location.start_line}: #{comment.slice}" } },
  "rubocop" => rubocop)
