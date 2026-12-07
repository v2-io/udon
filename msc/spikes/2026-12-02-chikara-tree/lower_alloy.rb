#!/usr/bin/env ruby
# frozen_string_literal: true
# Lower *.model.kdl to Alloy 6.   Usage: ruby lower_alloy.rb tree.model.kdl [root.model.kdl]
require_relative "model"

class AlloyOut
  COUNT = { "{0,1}" => "lone", "{1,1}" => "one", "{0,N}" => "set", "{1,N}" => "some" }.freeze
  HELD  = { "never" => "one", "may" => "lone" }.freeze   # alone=never: exactly one holder
  RESERVED = %w[Int String].freeze                        # Alloy's own names

  def initialize(m) = @m = m
  def n(name) = RESERVED.include?(name) ? "#{name}Node" : name
  def c(note) = note ? "   -- #{note}" : ""
  def pred_name = "Gen_#{@m.name}"

  def sigs
    out = []
    @m.types.each { |name, note| out << "sig #{name} {}#{c(note)}" }
    @m.constants.each { |name, of, note| out << "one sig #{name} extends #{of} {}#{c(note)}" }
    out << "enum BoolValue { True, False }" if @m.kinds.any? { |k| k.carries == "bool" }
    @m.kinds.each do |k|
      fields, note = [], k.note
      case k.carries
      when "int"  then fields << "value : one Int"
      when "bool" then fields << "value : one BoolValue"
      when "float", "string" then note = [note, "carries a #{k.carries}, which Alloy has no use for"].compact.join("; ")
      end
      k.fields.each { |f, t, count| fields << "#{f} : #{COUNT.fetch(count)} #{n(t)}" }
      k.holds.each do |r|
        of = r[:of].map { |t| n(t) }.join(" + ")
        fields << (r[:by] ? "#{r[:field]} : #{r[:by]} -> lone #{of}" : "#{r[:field]} : seq (#{of})#{r[:each] ? "   -- each is a #{r[:each]}" : ''}")
      end
      head = "#{k.only_cases ? 'abstract ' : ''}sig #{n(k.name)}#{k.is ? " extends #{n(k.is)}" : ''}"
      out << (fields.empty? ? "#{head} {}#{c(note)}" : "#{head} {#{c(note)}\n  #{fields.join(",\n  ")}\n}")
    end
    out
  end

  # Definitions any model with containment gets, named by convention.
  def funs
    out = []
    @m.kinds.select { |k| k.holds.any? }.each do |h|
      top = n(@m.top_of(h).name)
      inner = h.holds.map { |r| r[:by] ? "n in c.#{r[:field]}[#{r[:by]}]" : "n in c.#{r[:field]}.elems" }.join(" or ")
      out << "fun inside : #{h.name} -> #{top} {\n  { c : #{h.name}, n : #{top} | #{inner} }\n}"
      h.holds.select { |r| r[:by] }.each do |r|   # the key a thing is held under: <key>Of
        fn = "#{r[:by][0].downcase}#{r[:by][1..]}Of"
        out << "fun #{fn}[a : #{r[:of].first}] : set #{r[:by]} {\n  { n : #{r[:by]} | some c : #{h.name} | c.#{r[:field]}[n] = a }\n}"
      end
      out << "fun tops : set #{h.name} { { c : #{h.name} | no inside.c } }"
      out << "fun branch[n : #{top}] : set #{top} { n.*inside }"
    end
    out
  end

  def rules
    out = []
    @m.kinds.each do |k|
      if (q = HELD[k.alone])
        rels = @m.held_by(k)
        abort "#{k.name} can never be alone, but nothing holds it" if rels.empty?
        x = rels.size == 1 ? "#{rels[0][:field]}.x" : "(#{rels.map { |r| "#{r[:field]}.x" }.join(' + ')})"
        out << "all x : #{n(k.name)} | #{q} #{x}"
      elsif k.alone == "always"
        out << "no inside.#{n(k.name)}#{@m.held_by(k).empty? ? '   -- already so: nothing is declared to hold one' : ''}"
      end
      if (d = k.exactly_when)
        out << "all e : #{d.fetch('within')} | e in #{k.name} iff e.#{d.fetch('field')} = #{d.fetch('equals')}"
      end
    end
    if (h = @m.kinds.find { |k| k.holds.any? })
      out << "no n : #{n(@m.top_of(h).name)} | n in n.^inside"
    end
    out
  end

  def text(as_fact: true)
    parts = ["-- generated from #{@m.name} by lower_alloy.rb; do not edit"]
    parts << "module #{@m.name}" if @m.all.size == @m.kinds.size
    parts.concat(sigs).concat(funs)
    parts << "pred #{pred_name} {\n  #{rules.join("\n  ")}\n}"
    parts << "fact { #{pred_name} }" if as_fact
    @m.gaps.each { |g| parts << "-- GAP: #{g}" }
    parts.join("\n\n")
  end
end

if $PROGRAM_NAME == __FILE__
  known = []
  ARGV.each { |path| m = Model.new(path, known); known += m.kinds; puts AlloyOut.new(m).text, "" }
end
