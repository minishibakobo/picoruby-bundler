require_relative "check"
require "redcloth"

TEXTILE = "h1. 見出し\n\n* a\n* *b*\n\n\"l\":http://example.com and !i.png(alt)!\n\n|_. a |b |\n\nbc. x < 1\n\nHTML(Hyper Text) (c)[1]\n\nfn1. note\n"

observe("RedCloth::TextileDoc#to_html") { RedCloth.new(TEXTILE).to_html }
observe("RedCloth::TextileDoc#to_latex") { RedCloth.new("h1. a\n\n* b & c\n").to_latex }
check("RedCloth::TextileDoc#to_html encoding", ["UTF-8", "<p>é</p>"]) { html = RedCloth.new("é").to_html; [html.encoding.name, html] }
check("RedCloth::TextileDoc#to_html with restrictions", "<p>&lt;b&gt;x&lt;/b&gt;</p>") { RedCloth.new("<b>x</b>", [:filter_html]).to_html }
check("RedCloth::TextileDoc#to_html with heading IDs", "<h1 id=\"intro-1\">Intro</h1>\n<h2 id=\"intro\">Café</h2>\n<h3 id=\"café\">Café</h3>") { RedCloth.new("h1. Intro\n\nh2(#intro). Café\n\nh3. Café", [:auto_heading_ids]).to_html }

check_finish
