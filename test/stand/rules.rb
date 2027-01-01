class Rules
  def initialize(ledger)
    @lines = File.file?(ledger) ? File.readlines(ledger, chomp: true).map { |line| line.split("\t", -1) } : []
  end

  def read? = functions.any?

  def faults = @lines.select { |kind,| kind == "fault" }.map(&:last)

  def single = fits.select { |rule, names| rule.match?(/:\d+\z/) && names.size == 1 }.map { |rule, names| "#{rule} (#{names.first})" }.sort

  private

  def functions = @functions ||= @lines.select { |kind,| kind == "function" }

  def fits
    functions.each_with_object(Hash.new { |hash, rule| hash[rule] = [] }) do |(_, origin, name, _, rule, detail), list|
      [rule, *detail.to_s[/also fits ([^;]*)/, 1].to_s.split].reject(&:empty?).each { |one| list[one] |= ["#{name} of #{origin}"] }
    end
  end
end
