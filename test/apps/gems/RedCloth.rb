require "redcloth"
puts RedCloth.new("h1. Title\n\nA *bold* and _em_ \"link\":http://x.y text.\n\n* one\n* two\n\n|a|b|\n").to_html
puts RedCloth.new("h2. T\n\n*b*").to(RedCloth::Formatters::LATEX)
puts RedCloth.new("<script>x</script> ok", [:filter_html]).to_html
