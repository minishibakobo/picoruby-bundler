module Apart
  def self.steps(text) = text.lines(chomp: true).slice_before(/\A== /).to_h { |first, *rest| [first, rest] }.compare_by_identity

  def self.told(expected, actual)
    wanted, got = [expected, actual].map { |text| steps(text).to_a }
    heads = [wanted, got].map { |list| list.map(&:first) }
    return "the steps are not the same: #{(heads[0] - heads[1]).first(3).inspect} on CRuby, #{(heads[1] - heads[0]).first(3).inspect} on PicoRuby" unless heads[0] == heads[1]

    wanted.zip(got).filter_map do |(head, one), (_, other)|
      left, more = [[one, other], [other, one]].map { |from, away| count = away.tally; from.reject { |line| count[line].to_i.positive? && count[line] -= 1 } }
      next if one == other

      "#{head}\n  #{left.size} of #{one.size} lines are only on CRuby, #{more.size} of #{other.size} only on PicoRuby#{", the order differs" if left.empty? && more.empty?}\n" + left.zip(more).first(3).map { |pair| pair.zip(%w[CRuby PicoRuby]).map { |line, name| "    #{name.ljust(8)} #{line.to_s.strip[0, 160]}\n" }.join }.join
    end.join
  end
end
