require_relative "start"
require_relative "unit"

class Begun
  CALLED = /void\s+(\w+)\s*\(\s*void\s*\)\s*;\s*\1\s*\(\s*\)\s*;/
  ALONE = /(?<=[;{}])\s*(\w+)\s*\(\s*\)\s*;/
  LIST = /\{(?:\s|[{};]|^#.*$|void\s+\w+\s*\(\s*void\s*\)\s*;|\w+\s*\(\s*\)\s*;)*\}\s*\z/

  def initialize(units)
    @functions = units.flat_map { |_, unit| unit.functions.select(&:source) }
  end

  def first
    @first ||= begin
      list = calls(center)
      around = @functions.select { |function| function.source.match?(/^\s*#{center.name}\(\);/) && plain?(function) }.max_by { |function| function.source.scan(/^\s*\w+\(\);/).size }
      [*(around ? around.source.scan(/^\s*(\w+)\(\);/).flatten.flat_map { |name| name == center.name ? list : name } : list), Start::NAME]
    end
  end

  def later
    listed = @functions.select { |function| list?(function) }.flat_map { |function| calls(function) }
    known = @functions.select { |function| plain?(function) && (function.source.match?(/\A[^{]*\bInit_\w+\s*\(/) || listed.include?(function.name)) }.map(&:name) - first
    @functions.reject { |function| first.include?(function.name) || known.include?(function.name) }.flat_map { |function| calls(function) & known }.uniq
  end

  private

  def center = @center ||= @functions.max_by { |function| function.source.scan(CALLED).size }

  def plain?(function) = function.source.match?(/\A[^{]*\bvoid\s+\w+\s*\(\s*void\s*\)/)

  def list?(function) = plain?(function) && function.source.match?(CALLED) && function.source.match?(LIST)

  def calls(function) = function.source.scan(ALONE).flatten
end
