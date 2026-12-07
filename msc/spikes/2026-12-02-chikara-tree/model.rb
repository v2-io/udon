# frozen_string_literal: true
# Reads the throwaway *.model.kdl descriptions. Shared by both lowerings.
require "kdl"

def val(x) = x.respond_to?(:value) ? x.value : x
def props(n) = n.properties.transform_values { |v| val(v) }
def args(n) = n.arguments.map { |a| val(a) }

BUILTIN = %w[int float bool string].freeze
Kind = Struct.new(:name, :is, :only_cases, :alone, :carries, :note, :fields, :holds, :exactly_when)

class Model
  attr_reader :name, :types, :constants, :kinds, :gaps, :all
  def initialize(path, known = [])
    @types, @constants, @kinds, @gaps = [], [], [], []
    KDL.parse(File.read(path)).nodes.each do |n|
      p = props(n); a = args(n)
      case n.name
      when "model"    then @name = a[0]
      when "type"     then @types << [a[0], p["note"]]
      when "constant" then @constants << [a[0], p.fetch("of"), p["note"]]
      when "gap"      then @gaps << a[0]
      when "kind"
        abort "#{a[0]}: alone must be never, may or always" unless [nil, "never", "may", "always"].include?(p["alone"])
        abort "#{a[0]}: carries must be one of #{BUILTIN.join(', ')}" unless p["carries"].nil? || BUILTIN.include?(p["carries"])
        k = Kind.new(a[0], p["is"], p["only-cases"] == true, p["alone"], p["carries"], p["note"], [], [], nil)
        (n.children || []).each do |c|
          cp = props(c); ca = args(c)
          case c.name
          when "has"          then k.fields << [ca[0], ca[1], cp.fetch("count")]
          when "holds"        then k.holds << { field: ca[0], of: ca[1..], by: cp["by"], in_order: cp["in-order"] == true, each: cp["each"] }
          when "exactly-when" then k.exactly_when = cp
          else abort "unknown `#{c.name}` in kind #{k.name} (#{path})"
          end
        end
        @kinds << k
      else abort "unknown `#{n.name}` in #{path}"
      end
    end
    @all = known + @kinds
  end

  def kind(name) = @all.find { |k| k.name == name }
  def ancestors(k) = k.is ? [kind(k.is)] + ancestors(kind(k.is)) : []
  def top_of(k) = ancestors(k).last || k
  def cases_of(k) = @all.select { |c| c.is == k.name }
  def leaves_of(k) = (cs = cases_of(k)).empty? ? [k] : (k.only_cases ? [] : [k]) + cs.flat_map { |c| leaves_of(c) }
  def holders = @all.select { |k| k.holds.any? }
  def held_by(k)   # the containment relations that can hold a thing of kind k
    line = [k.name] + ancestors(k).map(&:name)
    holders.flat_map { |h| h.holds.select { |r| (r[:of] & line).any? } }
  end
end
