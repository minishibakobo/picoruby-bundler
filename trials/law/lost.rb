g=->(f){File.readlines(f,chomp:true).flat_map{|l| l.split("\t",3)[2].to_s.split.map{|w| w.split(":").first}}.uniq}
a=g["by_step.tsv"]; b=g["by_step40.tsv"]; by,=Marshal.load(File.binread("v4010/facts.bin")); have=by.each_value.flat_map(&:keys).to_h{[_1,1]}
puts "4.1.0 #{a.size}, 4.0.10 #{b.size}, both #{(a&b).size}"
gone=a-b; puts "lost though the function is there: #{gone.select{have[_1]}.join(" ")}"; puts "function is not in 4.0.10: #{gone.reject{have[_1]}.join(" ")}"; puts "new: #{(b-a).join(" ")}"
