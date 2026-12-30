require "redcarpet"
source = "# Title\n\nSome *text* and `code`, [a](http://x.y).\n\n* one\n* two\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n```ruby\nputs 1\n```\n"
puts Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(filter_html: true), tables: true, fenced_code_blocks: true).render(source)
class Upper < Redcarpet::Render::HTML
  def header(text, level) = "<h#{level} class=\"x\">#{text.upcase}</h#{level}>\n"
  def block_code(code, language) = "[#{language}|#{code}]"
end
puts Redcarpet::Markdown.new(Upper, fenced_code_blocks: true).render(source)
puts Redcarpet::Render::SmartyPants.render("\"quoted\" -- text...")
