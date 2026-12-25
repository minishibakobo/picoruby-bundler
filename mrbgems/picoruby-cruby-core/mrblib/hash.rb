class Hash
  alias __store []=
  alias __delete_pair __delete
  alias __each_pair each
  alias __stored? key?

  def delete(key)
    return yield(key) if block_given? && !__stored?(key)
    __delete_pair(key)
  end

  def delete_if
    return to_enum(:delete_if) unless block_given?
    __check_frozen
    __each_pair { |key, value| __delete_pair(key) if yield(key, value) }
    self
  end

  def keep_if
    return to_enum(:keep_if) unless block_given?
    __check_frozen
    __each_pair { |key, value| __delete_pair(key) unless yield(key, value) }
    self
  end

  def reject!
    return to_enum(:reject!) unless block_given?
    __check_frozen
    before = size
    __each_pair { |key, value| __delete_pair(key) if yield(key, value) }
    before == size ? nil : self
  end

  def select!
    return to_enum(:select!) unless block_given?
    __check_frozen
    before = size
    __each_pair { |key, value| __delete_pair(key) unless yield(key, value) }
    before == size ? nil : self
  end

  alias filter! select!

  def transform_keys(names = (none = true; nil))
    return to_enum(:transform_keys) unless !none || block_given?
    names = CRubyCoreConvert.hash(names) unless none
    renamed = {}
    __each_pair { |key, value| renamed[names&.key?(key) ? names[key] : block_given? ? yield(key) : key] = value }
    renamed
  end

  def transform_keys!(*names, &block)
    return to_enum(:transform_keys!) if names.empty? && block.nil?
    renamed = transform_keys_of(*names, &block)
    __check_frozen
    __clear_pairs
    renamed.each { |key, value| __store(key, value) }
    self
  end

  def transform_values
    return to_enum(:transform_values) unless block_given?
    changed = {}
    changed.compare_by_identity if compare_by_identity?
    __each_pair { |key, value| changed[key] = yield(value) }
    changed
  end

  def transform_values!
    return to_enum(:transform_values!) unless block_given?
    __check_frozen
    __each_pair { |key, value| __store(key, yield(value)) }
    self
  end

  alias __clear_pairs clear
  alias transform_keys_of transform_keys
  private :__store, :__delete_pair, :__each_pair, :__stored?, :__clear_pairs, :transform_keys_of
end
