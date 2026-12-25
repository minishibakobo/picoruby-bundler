long = "A" * 40 + "/plugins"
ENV["PART"] = long[0, 40]
p ENV["PART"].size
p `echo $PART`.chomp.size
