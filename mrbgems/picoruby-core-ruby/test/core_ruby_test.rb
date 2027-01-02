class CoreRubyTest < Picotest::Test
  def test_methods_that_the_core_had_not
    assert_equal 97, 97.ord
    assert_equal 4, 7.ceildiv(2)
  end

  def test_methods_that_the_core_had_stay
    assert_equal false, (1.0 / 0).finite?
    assert_equal 1, (1.0 / 0).infinite?
  end
end
