class PsychTest < Picotest::Test
  def test_events
    seen = []
    handler = Object.new
    handler.define_singleton_method(:event_location) { |*| nil }
    [:start_stream, :start_document, :start_sequence, :scalar, :end_sequence, :end_document, :end_stream].each do |name|
      handler.define_singleton_method(name) { |*args| seen << [name, args[0]] }
    end
    parser = Psych::Parser.allocate
    parser.__send__(:_native_parse, handler, "- yes\n", "x")
    assert_equal [:scalar, "yes"], seen[3]
    assert_equal :end_stream, seen[-1][0]
  end

  def test_emitter
    out = ""
    io = Object.new
    io.define_singleton_method(:write) { |s| out << s; s.bytesize }
    e = Psych::Emitter.new(io)
    e.start_stream(1)
    e.start_document([], [], false)
    e.scalar("a", nil, nil, true, false, 0)
    e.end_document(true)
    e.end_stream
    assert_equal "--- a\n", out
  end
end
