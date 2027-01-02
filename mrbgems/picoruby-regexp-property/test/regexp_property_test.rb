class RegexpPropertyTest < Picotest::Test
  def test_script
    assert_equal ["\u03b1"], "x\u03b1y".scan(/\p{Greek}/)
    assert_equal ["x", "y"], "x\u03b1y".scan(/[\p{^Greek}]/)
  end

  def test_block_and_age
    assert_equal ["\u3042"], "a\u3042".scan(/\p{InHiragana}/)
    assert_equal ["a"], "a\u{1f600}".scan(/\p{Age=1.1}/)
  end

  def test_unknown_name
    assert_raise(RegexpError) { Regexp.new("\\p{no such}") }
  end
end
