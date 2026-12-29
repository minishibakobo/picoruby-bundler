require "bundler"
require_relative "extensions"

# PicoRuby calls this for the extensions it does not have yet: the digest of its C API, the files that describe the gems, "--" and the names of the gems
files, names = ARGV.drop(1).slice_after("--").to_a
records = files[0...-1].flat_map { eval(File.read(it)).then { |values| values["extensions"] || values["EXTENSIONS"] } }
wanted = records.uniq { it["name"] }.select { names.include?(it["full_name"]) }
built = Bundler.with_unbundled_env { Bundler::Picoruby::Extensions.build_all(ARGV.first, wanted) }
exit built.all?
