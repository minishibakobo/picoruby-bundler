class IO
  def reopen(other, mode = nil, **options)
    source = other.respond_to?(:to_io) ? other.to_io : File.open(other, mode || __mode_to_reopen, **options)
    [self, source].each { it.flush if PosixNative.fcntl(it.fileno, PosixNative::F_GETFL, 0) & 3 != 0 }
    PosixNative.dup2(source.fileno, fileno)
    source.close unless other.respond_to?(:to_io)
    remove_instance_variable(:@__coio_nonblock) if instance_variable_defined?(:@__coio_nonblock)
    self
  end

  private

  def __mode_to_reopen = %w[r w r+][PosixNative.fcntl(fileno, PosixNative::F_GETFL, 0) & 3]
end
