require "rails-html-sanitizer"
source = "<p onclick=\"x()\">a <b>b</b><script>alert(1)</script> <a href=\"javascript:x\">c</a> <a href=\"/d\" title=\"t\">d</a></p>"
puts Rails::HTML5::FullSanitizer.new.sanitize(source), Rails::HTML5::SafeListSanitizer.new.sanitize(source), Rails::HTML5::LinkSanitizer.new.sanitize(source)
puts Rails::HTML5::SafeListSanitizer.new.sanitize(source, tags: %w[b], attributes: [])
puts Rails::HTML4::SafeListSanitizer.new.sanitize(source)
puts Rails::HTML5::SafeListSanitizer.new.sanitize("<span style=\"color: red; background: url(x)\">s</span>")
