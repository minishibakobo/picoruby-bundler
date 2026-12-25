class << ENV
  alias __store_engine []=

  def []=(name, value)
    name = __own(name, "name")
    value = __own(value, "value") unless value.nil?
    raise Errno::EINVAL, "setenv(#{name})" if name.empty? || name.include?("=")
    __store_engine(name, value)
  end

  alias store []=

  def __own(string, role)
    string = CRubyCoreConvert.string(string)
    raise ArgumentError, "bad environment variable #{role}: contains null byte" if string.include?("\0")
    (string + "").freeze
  end
  private :__own

  alias __fetch_engine fetch
  alias __delete_engine delete

  def each
    return to_enum(:each) { size } unless block_given?
    to_h.each { |name, value| yield [name, value] }
    self
  end
  alias each_pair each

  def fetch(name, *default, &block)
    __fetch_engine(name, *default, &block)
  rescue KeyError
    raise KeyError.new("key not found: #{name.inspect}", receiver: self, key: name)
  end

  def delete(name)
    return __delete_engine(__own(name, "name")) if key?(name)
    yield name if block_given?
  end

  def except(*names) = to_h.except(*names)

  def invert = to_h.invert

  def rassoc(value) = to_h.rassoc(value)

  def replace(hash)
    (keys - hash.to_hash.keys).each { delete(it) }
    update(hash)
  end

  def reject!(&block)
    return to_enum(:reject!) { size } unless block
    names = select(&block).keys
    names.each { delete(it) }
    names.empty? ? nil : self
  end

  def select!(&block) = block ? reject! { |name, value| !block.call(name, value) } : to_enum(:select!) { size }
  alias filter! select!

  def delete_if(&block)
    reject!(&block)
    self
  end

  def keep_if(&block)
    select!(&block)
    self
  end
end
