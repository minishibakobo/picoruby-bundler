# steps.rb <version> : of each step of now, which of its answers a law or the registry gives too
v = ARGV[0]; require_relative "law"; require "set"
got = File.readlines("#{v}/law2.tsv").map { |l| l.split("\t")[0] }.to_set
rows = File.readlines(v == "v410" ? "by_step.tsv" : "by_step40.tsv", chomp: true).map { |l| a = l.split("\t", 3); [a[0], a[2].to_s.split.map { |w| w.split(":").first }] }
full = []; some = []; none = []; empty = []
rows.each do |s, names|
  (empty << s; next) if names.empty?
  ok = names.count { |n| got.include?(n) || REG.key?(n) && !ALLOC.key?(n) }; al = names.count { |n| ALLOC.key?(n) }
  (ok == names.size ? full : ok > 0 ? some : none) << "#{s}(#{ok}/#{names.size}#{" allocators #{al}" if al > 0})"
end
puts "#{v}: steps #{rows.size}; all given by a law #{full.size}: #{full.join(" ")}", "some #{some.size}: #{some.join(" ")}", "none #{none.size}: #{none.join(" ")}", "no answer at all #{empty.size}: #{empty.join(" ")}"
