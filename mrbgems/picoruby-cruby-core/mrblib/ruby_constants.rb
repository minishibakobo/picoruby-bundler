RUBY_RELEASE_DATE = MRUBY_RELEASE_DATE.dup.freeze
RUBY_REVISION = MRUBY_REVISION.dup.freeze
RUBY_COPYRIGHT = MRUBY_COPYRIGHT.dup.freeze
RUBY_PATCHLEVEL = 0

$/ ||= "\n"
$DEBUG ||= false
$VERBOSE = false if $VERBOSE.nil?

module ErrorHighlight
  def self.spot(...) = nil
end

module CRubyVM
  module AbstractSyntaxTree
  end
end
