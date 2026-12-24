require_relative '../picoruby-cruby-api/extension'

MRuby::Gem::Specification.new('picoruby-json-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'JsonNative, the C extensions of the json gem on mruby, for json 2.18, later 2.x and 3.x'

  spec.add_dependency 'picoruby-cruby-api', gemdir: File.expand_path('../picoruby-cruby-api', __dir__)
  spec.add_conflict 'picoruby-json'

  cc.defines << 'HAVE_RB_ENC_INTERNED_STR' << 'HAVE_RB_STR_TO_INTERNED_STR' << 'HAVE_RB_HASH_NEW_CAPA' << 'CRUBY_API_CALLBACK_KEEPS_NOTHING=json_object_i'

  {
    '2.18.0' => 'b10506aee4183f5cf49e0efc48073d7b75843ce3782c68dbeb763351c08fd505',
    '2.21.2' => '1f1d3b7cf2b3ba1a69beca0bb6db13d5438b80bff3cd54cdaaa620b9b07c1c6a',
    '3.3.2' => 'c0bb984ea82012f44b89384d10769b0898030c1068acc5f1cd1b4f2d7ff17759'
  }.each do |version, digest|
    sources = CRubyExtension.unpack(spec, 'json', version, digest)
    suffix = version.tr('.', '_')
    names = %w[parser generator].map { |name| "-DInit_#{name}=Init_#{name}_#{suffix}" }
    CRubyExtension.compile(spec, sources, 'ext/json/ext/{parser/parser,generator/generator}.c', flags: names, directory: sources)
  end
end
