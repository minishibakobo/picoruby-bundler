require_relative "start"
require_relative "unit"

class Begun
  CALLED = /void\s+(\w+)\s*\(\s*void\s*\)\s*;\s*\1\s*\(\s*\)\s*;/
  ALONE = /(?<=[;{}])\s*(\w+)\s*\(\s*\)\s*;/
  BARE = /\A[^{]*\b\w+\s*\(\s*void\s*\)/

  def initialize(units)
    @functions = units.flat_map { |_, unit| unit.functions.select(&:source) }
  end

  def first
    @first ||= begin
      list = calls(center)
      around = @functions.select { |function| function.source.match?(BARE) && calls(function).include?(center.name) }.max_by { |function| calls(function).size }
      [*(around ? calls(around).flat_map { |name| name == center.name ? list : name } : list), Start::NAME]
    end
  end

  def later
    listed = @functions.select { |function| plain?(function) && function.source.match?(CALLED) }.flat_map { |function| calls(function) }
    known = @functions.select { |function| plain?(function) && (function.source.match?(/\A[^{]*\bInit_\w+\s*\(/) || listed.include?(function.name)) }.map(&:name) - first
    @functions.reject { |function| first.include?(function.name) || known.include?(function.name) }.flat_map { |function| calls(function) & known }.uniq
  end

  private

  def center = @center ||= @functions.max_by { |function| function.source.scan(CALLED).size }

  def plain?(function) = function.source.match?(/\A[^{]*\bvoid\s+\w+\s*\(\s*void\s*\)/)

  def calls(function) = function.source.scan(ALONE).flatten
end
