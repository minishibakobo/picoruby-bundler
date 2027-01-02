class EncodingIconvTest < Picotest::Test
  def test_names
    assert_equal "GB18030", Encoding::GB18030.name
    assert_equal "Shift_JIS", Encoding.find("shift_jis").name
  end

  def test_there_and_back
    assert_equal [0x82, 0xa0], "\u3042".encode("Shift_JIS").bytes
    assert_equal "\u3042", "\x82\xa0".b.encode("UTF-8", "Shift_JIS")
    assert_equal [0xff, 0xfe], "\u{feff}".encode(Encoding::UTF_16LE).bytes
  end

  def test_what_cannot_be_converted
    assert_raise(Encoding::UndefinedConversionError) { "\u{1f600}".encode("Shift_JIS") }
    assert_equal "a?", "a\u{1f600}".encode("Shift_JIS", undef: :replace)
    assert_raise(Encoding::ConverterNotFoundError) { "a".encode("nowhere") }
  end
end
