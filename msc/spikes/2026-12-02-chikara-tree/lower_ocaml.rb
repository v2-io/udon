#!/usr/bin/env ruby
# frozen_string_literal: true
# Lower *.model.kdl to OCaml types.   Usage: ruby lower_ocaml.rb tree.model.kdl
#   an opaque type        -> a variant with its constants named, and one case for any other
#   a kind whose cases are all bare values -> one variant
#   a kind that holds things               -> one record of what it holds, written once
#   a case of that kind with nothing of its own -> the same record under another name
#   a case with fields of its own          -> a record of those, with the shared one inside it
#   a kind given by `exactly-when`         -> a function that says whether something is one
require_relative "model"

class OcamlOut
  BASE = { "int" => "int", "float" => "float", "bool" => "bool", "string" => "string" }.freeze
  def initialize(m) = @m = m
  def t(name) = name.gsub(/([a-z])([A-Z])/, '\1_\2').downcase
  def count(ty, c) = { "{0,1}" => "#{ty} option", "{1,1}" => ty, "{0,N}" => "#{ty} list", "{1,N}" => "#{ty} * #{ty} list" }.fetch(c)
  def holder_above(k) = ([k] + @m.ancestors(k)).find { |a| a.holds.any? }

  def text
    out = ["(* generated from #{@m.name} by lower_ocaml.rb; do not edit *)"]
    @m.types.each do |name, note|
      mine = @m.constants.select { |_, of, _| of == name }.map(&:first)
      out << "module #{name}Map = Map.Make (String)" if @m.all.any? { |k| k.holds.any? { |r| r[:by] == name } }
      out << (mine.empty? ? "type #{t(name)} = string#{note ? "  (* #{note} *)" : ''}"
                          : "type #{t(name)} =#{note ? "  (* #{note} *)" : ''}\n#{mine.map { |c| "  | #{c}" }.join("\n")}\n  | Other_#{t(name)} of string")
    end
    decls = []
    @m.all.each do |k|
      cases = @m.cases_of(k)
      if k.only_cases && k.holds.empty? && cases.any? && cases.all? { |c| c.holds.empty? && c.fields.empty? && @m.cases_of(c).empty? }
        decls << "#{t(k.name)} =\n" + cases.map { |c| "  | #{c.name}#{c.carries ? " of #{BASE.fetch(c.carries)}" : ''}" }.join("\n")
      elsif k.holds.any?
        fs = k.holds.map do |r|
          item = r[:of].size == 1 ? t(r[:of].first) : t(r.fetch(:each) || abort("#{k.name}.#{r[:field]} holds several kinds and names none: add each=…"))
          r[:by] ? "#{r[:field]} : #{item} #{r[:by]}Map.t" : "#{r[:field]} : #{item} list"
        end
        decls << "#{t(k.name)} = {\n#{fs.map { |f| "  #{f};" }.join("\n")}\n}"
        k.holds.select { |r| r[:of].size > 1 }.each do |r|
          decls << "#{t(r[:each])} =\n" + r[:of].map { |o| "  | #{o} of #{t(o)}" }.join("\n")
        end
      elsif (h = holder_above(k)) && !k.only_cases && k.exactly_when.nil?
        own = ([k] + @m.ancestors(k)).take_while { |a| a != h }.reverse.flat_map(&:fields)
        decls << if own.empty? then "#{t(k.name)} = #{t(h.name)}"
                 else "#{t(k.name)} = {\n#{own.map { |f, ty, c| "  #{f} : #{count(t(ty), c)};" }.join("\n")}\n  #{t(h.name)} : #{t(h.name)};\n}" end
      end
    end
    out << "type " + decls.join("\n\nand ")
    @m.all.select(&:exactly_when).each do |k|
      d = k.exactly_when
      out << "let is_#{t(k.name)} (e : #{t(d.fetch('within'))}) = e.#{d.fetch('field')} = Some #{d.fetch('equals')}"
    end
    notes = @m.all.select(&:alone).map { |k| "#{k.name} #{k.alone}" }
    out << "(* Not sayable in these types, and stated only in the Alloy: whether a thing can be\n   at the top with nothing holding it (#{notes.join('; ')}).\n   A value here sits where it is written, so \"exactly one holder\" and\n   \"nothing is inside itself\" hold by construction. *)"
    @m.gaps.each { |g| out << "(* GAP: #{g} *)" }
    out.join("\n\n")
  end
end

puts OcamlOut.new(Model.new(ARGV.fetch(0))).text if $PROGRAM_NAME == __FILE__
