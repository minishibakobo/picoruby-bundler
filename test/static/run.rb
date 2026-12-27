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

def test_lists
  { "core" => { "json_2" => "json", "json_common_2" => "json_common" }, "stdlib" => {} }.flat_map do |suite, variants|
    names = File.read("test/#{suite}/run.rb")[/^NAMES = %w\[(.*?)\]/m, 1].to_s.split
    files = Dir.glob("test/#{suite}/*_test.rb").map { |path| File.basename(path, "_test.rb") }
    problems = names.empty? ? ["test/#{suite}/run.rb names no test"] : []
    problems.concat((files - names).map { |name| "test/#{suite}/#{name}_test.rb is not in NAMES" })
    problems.concat((names - files - variants.keys).map { |name| "NAMES of test/#{suite}/run.rb has #{name}, which has no file" })
    problems.concat(names.tally.select { |_, count| count > 1 }.map { |name, _| "NAMES of test/#{suite}/run.rb has #{name} twice" })
    lists = Dir.glob("test/#{suite}/*_{methods,unsupported}.txt").map { |path| File.basename(path, ".txt").sub(/_(methods|unsupported)\z/, "") }
    problems.concat((lists - names).uniq.map { |name| "test/#{suite}/#{name}_*.txt belongs to no test" })
  end
end

report("static",
  "the files are found" => PARSED.size > 300 && FOR_CRUBY.size > 50 && FOR_PICORUBY.size > 200 ? [] : ["#{PARSED.size} files, #{FOR_CRUBY.size} for CRuby, #{FOR_PICORUBY.size} for PicoRuby"],
  "syntax" => parsed.flat_map { |path, result| result.errors.map { |error| "#{path}:#{error.location.start_line}: #{error.message}" } },
  "comments" => parsed.flat_map { |path, result| result.comments.reject { |comment| comment.slice.match?(DIRECTIVE) }.map { |comment| "#{path}:#{comment.location.start_line}: #{comment.slice}" } },
  "every test is in the list of its suite" => test_lists,
  "rubocop" => rubocop)
