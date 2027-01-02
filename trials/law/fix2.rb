t=File.read("#{__dir__}/declared.rb")
t.sub!(/  next unless callee\[0\] == :function.*?\n/, "  names = Array(callee[1]); next unless %i[function choice].include?(callee[0]) && (word = names.find { |n| n.match?(/\\Arb_define/) })\n") or abort
t.sub!("text[1].delete('\"'), callee[1]]", "text[1].delete('\"'), word[/\\Arb_define_(?:[a-z]+_)*?(?:method(?:_id)?|function|attr)/] || word]") or abort
t.sub!("else ALLOC[fn[1]] << home&.last end", "elsif args.size == 2 then ALLOC[fn[1]] << home&.last else REG[fn[1]] << [home&.last, args[1]&.last, word] end") or abort
t.sub!('#{__dir__}/by_step.tsv','#{ARGV[1]}')
File.write("#{__dir__}/declared.rb",t)
