require_relative "check"

check("Object.const_defined? of Ractor, which gems take as the sign that they can use it", RUBY_DESCRIPTION.start_with?("ruby")) { Object.const_defined?(:Ractor) }

check_finish
