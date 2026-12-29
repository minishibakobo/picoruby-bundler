RUBY_RELEASE_DATE = MRUBY_RELEASE_DATE.dup.freeze
RUBY_REVISION = MRUBY_REVISION.dup.freeze
RUBY_COPYRIGHT = MRUBY_COPYRIGHT.dup.freeze
RUBY_PATCHLEVEL = 0

$/ ||= "\n"
$DEBUG ||= false
$VERBOSE = false if $VERBOSE.nil?

# CRuby loads error_highlight at its start. A location of mruby has no column, which that library takes as nothing to point at.
module ErrorHighlight
  def self.spot(...) = nil
end

# RubyVM is not defined (picoruby-core-gaps answers for it), so that `defined?(RubyVM)` keeps libraries from CRuby's compiler. Code that names it without asking
# finds AbstractSyntaxTree without the methods that some versions of CRuby lack as well.
module CRubyVM
  module AbstractSyntaxTree
  end
end
