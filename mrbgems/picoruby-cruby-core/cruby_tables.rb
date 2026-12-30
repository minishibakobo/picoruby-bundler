module CRubyTables
  OF_MRUBY = %i[ASCII ASCII_8BIT BINARY US_ASCII UTF_8].freeze

  def self.source = "#{encodings}\n#{regexp}"

  def self.encodings
    encodings = Encoding.list
    <<~RUBY
      module Encoding
        #{constants.map { |constant, name| "#{constant} = #{name.inspect}.freeze" }.join("\n  ")}

        @list = #{encodings.map(&:name).inspect}
        @aliases = #{Encoding.aliases.except("locale", "external", "filesystem", "internal").inspect}
        @dummies = #{encodings.select(&:dummy?).map(&:name).inspect}.freeze
        @ascii_incompatibles = #{encodings.reject(&:ascii_compatible?).map(&:name).inspect}.freeze
        @name_list = #{Encoding.name_list.inspect}.freeze
      #{OBJECTS.gsub(/^(?=.)/, "  ")}end
    RUBY
  end

  def self.regexp
    ranges = [0..0xd7ff, 0xe000..0x10ffff].flat_map { |range| range.select { [it].pack("U").match?(/\p{Default_Ignorable_Code_Point}/) } }.slice_when { |left, right| left + 1 != right }
    text = ranges.map { |range| [range.first, range.last].uniq.map { format("\\u{%X}", it) }.join("-") }.join
    <<~RUBY
      class Regexp
        DEFAULT_IGNORABLE = '#{text}'
        private_constant :DEFAULT_IGNORABLE
      end
    RUBY
  end

  def self.constants = (Encoding.constants - OF_MRUBY).filter_map { |constant| [constant, Encoding.const_get(constant).name] if Encoding === Encoding.const_get(constant) }

  OBJECTS = <<~'RUBY'
    objects = Hash.new { |known, name| known[name] = Name.new(name).freeze }
    constants.each do |constant|
      value = const_get(constant)
      objects[value.to_s] = value if Name === value
    end
    constants.each do |constant|
      value = const_get(constant)
      const_set(constant, objects[value]) if value.instance_of?(String)
    end
    @list = @list.map { objects[it] }.freeze
    @aliases = @aliases.transform_values { objects[it] }.freeze
  RUBY
end
