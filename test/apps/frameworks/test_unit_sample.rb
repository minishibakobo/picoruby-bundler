require "test/unit"

class SampleTestUnit < Test::Unit::TestCase
  def test_passes
    assert_equal([1, 2, 3], [3, 1, 2].sort)
  end

  def test_fails
    assert_equal("a", "b")
  end
end
