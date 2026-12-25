require_relative "check"

check("String#== of ASCII bytes in UTF-8 and BINARY", true) { "a" == "a".b }
check("String#eql? of ASCII bytes in UTF-8 and BINARY", true) { "a".eql?("a".b) }
check("String#hash of ASCII bytes in UTF-8 and BINARY", true) { "a".hash == "a".b.hash }
check("String#<=> of ASCII bytes in UTF-8 and BINARY", 0) { "a" <=> "a".b }
check("String#==(non-ASCII bytes in different encodings)", [false, true, false]) { ["é" == "é".b, "é" == "é".dup, "é".encode("EUC-JP", undef: :replace) == "é"] }
check("String#eql?(non-ASCII bytes in different encodings)", false) { "é".eql?("é".b) }
check("String#<=>(non-ASCII bytes in different encodings)", [1, -1, 0]) { ["é" <=> "é".b, "é".b <=> "é", "é" <=> "é".dup] }
check("Hash#key?(non-ASCII String keys in different encodings)", [nil, 1, false]) { [{"é" => 1}["é".b], {"é" => 1}["é".dup], ["é"].include?("é".b)] }
check_finish
