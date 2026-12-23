module CRubyCoreGlob
  LIMIT = 1000
  BRACES = {}
  COMPILED = {}

  def self.remember(memo, pattern, flags)
    memo.clear if memo.size > LIMIT
    memo[[pattern, flags]] ||= yield
  end

  private

  def __glob_braces(pattern, flags, found)
    return super unless found.empty?
    found.concat(CRubyCoreGlob.remember(BRACES, pattern, flags) { super(pattern, flags, []) })
  end

  def __glob_compile(pattern, flags) = CRubyCoreGlob.remember(COMPILED, pattern, flags) { super }
end

Dir.singleton_class.prepend(CRubyCoreGlob)
