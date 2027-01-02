class RubyvmAstTest < Picotest::Test
  def test_the_vm_is_said_to_be_missing
    assert_nil defined?(RubyVM)
    assert_false Object.const_defined?(:RubyVM)
    RubyVM::AbstractSyntaxTree
    assert_nil defined?(RubyVM)
  end

  def test_the_tree_says_what_it_cannot
    assert_equal "RubyVM::AbstractSyntaxTree", RubyVM::AbstractSyntaxTree.name
    assert_false RubyVM::AbstractSyntaxTree.respond_to?(:node_id_for_backtrace_location)
    assert_raise(NoMethodError) { RubyVM::AbstractSyntaxTree.parse("1") }
  end

  def test_from_a_class_too
    assert_true Class.new.const_missing(:RubyVM).equal?(RubyVM)
  end

  def test_other_names_stay_missing
    assert_raise(NameError) { RubyVM::InstructionSequence }
    assert_raise(NameError) { NoSuchName }
  end
end
