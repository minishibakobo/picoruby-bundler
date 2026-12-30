class << ENV
  def replace(hash)
    (keys - hash.to_hash.keys).each { delete(it) }
    update(hash)
  end
end
