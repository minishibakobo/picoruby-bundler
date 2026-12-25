require_relative "check"
require "redcarpet"

class Headings < Redcarpet::Render::HTML
  def header(text, level) = "<h#{level} class=\"t\">#{text}</h#{level}>\n"
  def block_code(code, language) = "<pre lang=\"#{language}\">#{code.upcase}</pre>\n"
end

TEXT = "# 見出し\n\n**b** _i_ ~~s~~ <http://example.com>\n\n| a | b |\n|---|--:|\n| 1 | 2 |\n\n```ruby\nputs 1 < 2\n```\n\n1. x\n2. y\n"
OPTIONS = {tables: true, fenced_code_blocks: true, strikethrough: true, autolink: true}

observe("Redcarpet::Markdown#render") { Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(with_toc_data: true), **OPTIONS).render(TEXT) }
observe("Redcarpet::Markdown#render with methods of a subclass") { Redcarpet::Markdown.new(Headings, **OPTIONS).render(TEXT) }
observe("Redcarpet::Markdown#render of a table of contents") { Redcarpet::Markdown.new(Redcarpet::Render::HTML_TOC).render("# a\n\n## b\n") }
check("Redcarpet::Markdown#render encoding", "UTF-8") { Redcarpet::Markdown.new(Redcarpet::Render::HTML).render("é").encoding.name }
check("Redcarpet::Render::SmartyPants.render", "<p>&ldquo;a&rdquo; &mdash; b&hellip;</p>") { Redcarpet::Render::SmartyPants.render("<p>\"a\" --- b...</p>") }

check_finish
