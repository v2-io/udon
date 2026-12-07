#!/usr/bin/env ruby
# frozen_string_literal: true
# Check what is generated from tree.model.kdl, against the hand-written Alloy in
# spec/alloy-def/ where the two still describe the same thing. See README.md.
require "open3"
require "tmpdir"
require_relative "lower_alloy"
require_relative "lower_ocaml"

SPEC = File.expand_path("../../../spec", __dir__)
JAVA = ENV.fetch("JAVA", "/opt/homebrew/opt/openjdk/bin/java")
JAR  = ENV.fetch("ALLOY_JAR", File.expand_path("~/src/verisectorium/msc/scratch/spike-formal-perspectives-2026-11-10/alloy/tool/alloy.jar"))
BOUND = "for 6 but 3 seq"

def blocks(file, role)   # fenced ```alloy blocks of one role from one hand-written file
  out, buf, cur = [], nil, nil
  File.readlines(File.join(SPEC, "alloy-def", file)).each do |line|
    if buf.nil? && line =~ /^```alloy(?:\s+(\S+))?\s*$/ then cur = $1 || "normative"; buf = []
    elsif buf && line =~ /^```\s*$/ then out << buf.join if cur == role; buf = nil
    elsif buf then buf << line end
  end
  out.join("\n")
end

def strip(s) = s.gsub(/--.*$/, "").gsub(/\s+/, " ").strip

def chunks(src, heads, tail: false)   # top-level `head ... { balanced }` pieces, optionally with the rest of the line
  src = src.gsub(/--.*$/, ""); out = []; i = 0
  while (m = src.match(/^(?:abstract |one )*(?:#{heads})\b/, i))
    j = src.index("{", m.begin(0)); depth = 0; k = j
    loop { depth += 1 if src[k] == "{"; depth -= 1 if src[k] == "}"; k += 1; break if depth.zero? }
    k = (src.index("\n", k) || src.size) if tail
    out << src[m.begin(0)...k]; i = k
  end
  out
end

def run_alloy(src, label)
  Dir.mktmpdir("chikara-") do |dir|
    f = File.join(dir, "m.als"); File.write(f, src)
    out, err, st = Open3.capture3(JAVA, "-jar", JAR, "exec", "-f", "-o", File.join(dir, "out"), "-t", "text", "-s", "glucose", f)
    unless st.success?
      keep = File.join(__dir__, "failed-#{label}.als"); File.write(keep, src)
      abort "Alloy failed on #{label} (kept #{keep}):\n#{out}\n#{err}"
    end
    res, cur = [], nil
    (out + "\n" + err).each_line do |l|
      if l =~ /^\s*\d+\.\s+(check|run)\s+(\S+)(.*)$/
        cur = { kind: $1, name: $2, status: $3[/\b(SAT|UNSAT)\b/] }; res << cur
      elsif cur && cur[:status].nil? && l =~ /\b(SAT|UNSAT)\b/ then cur[:status] = $1 end
    end
    res
  end
end

$fails = 0
def report(results, yes_check, yes_run)
  results.each do |r|
    ok = (r[:kind] == "check" && r[:status] == "UNSAT") || (r[:kind] == "run" && r[:status] == "SAT")
    $fails += 1 unless ok
    printf "   %-5s %-36s %s\n", r[:kind], r[:name], ok ? (r[:kind] == "check" ? yes_check : yes_run) : "FAILS (#{r[:status]})"
  end
end

model = Model.new(File.join(__dir__, "tree.model.kdl"))
alloy = AlloyOut.new(model)
gen   = alloy.text
hand  = %w[core.md root.md].map { |f| blocks(f, "normative") }.join("\n")

puts "A. The spec's own checks and examples, against the generated model"
cmds = %w[core.md root.md].flat_map { |f| chunks(blocks(f, "check") + "\n" + blocks(f, "eg"), "check|run", tail: true) }
usable, set_aside = cmds.partition { |c| c !~ /\bPartial\b/ }
usable = usable.map { |c| c.gsub("ast[r]", "branch[r]") }   # the model has no `ast`; it was branch[r]
report(run_alloy(gen + "\n\n" + usable.join("\n\n"), "A"), "holds, as against the hand-written model", "admitted, as by the hand-written model")
set_aside.each { |c| printf "   %-5s %-36s set aside: it is about the partial, which this model does not have\n", c[/^\w+/], c[/^\w+\s+(\w+)/, 1] }

puts "\nB. Declarations, comments and spacing aside"
h = chunks(hand, "sig|fun").map { |d| strip(d) }
g = chunks(gen, "sig|fun").map { |d| strip(d) }
expected_gone = h.select { |d| d =~ /\bsig Partial\b|\bfun ast\b/ }
(h - g - expected_gone).each { |d| $fails += 1; puts "   UNEXPECTEDLY only hand-written:  #{d}" }
puts "   #{(h & g).size} of #{h.size} hand-written declarations are generated character for character"
expected_gone.each { |d| puts "   dropped on purpose:  #{d}" }
(g - h).each { |d| puts "   new in this model:   #{d}" }

puts "\nC. Rules: the generated predicate against the hand-written facts (which never mention the partial)"
hand_preds = chunks(hand, "fact").map { |d| d.sub(/^fact\s+(\w+)/) { "pred Hand_#{$1}" } }
names = hand_preds.map { |d| d[/pred (\w+)/, 1] }
eq = <<~ALS
  check RulesSame  { #{alloy.pred_name} iff (#{names.join(' and ')}) } #{BOUND}
  run   NotVacuous { #{alloy.pred_name} and some Root and some Attribute and some Text } #{BOUND}
ALS
report(run_alloy([alloy.text(as_fact: false), hand_preds.join("\n\n"), eq].join("\n\n"), "C"), "no difference found (6 of each thing, sequences to 3)", "an instance exists")

puts "\nD. A root where the partial was"
roots = <<~ALS
  check EveryTopIsAnElement { tops in Element } #{BOUND}
  check UnderOneTop { all n : Node | no inside.n or (one t : tops | n in t.^inside) } #{BOUND}
  run egJosephsExampleUnderARoot {
    some r : Root, e : Element - Root, t : Text, b : Attribute |
      r.children = 0 -> e + 1 -> t and r.attributes[Name] = b
      and some e.kind and some e.attributes and no e.children
  } #{BOUND}
  run egTwoRootsSideBySide { some disj r1, r2 : Root | some r1.children and some r2.children and no (branch[r1] & branch[r2]) } #{BOUND}
ALS
report(run_alloy(gen + "\n\n" + roots, "D"), "holds", "admitted")

puts "\nE. The four kinds of value"
vals = <<~ALS
  run egAttributeHoldsAnIntThenABool {
    some a : Attribute, i : IntNode, b : Bool | a.children = 0 -> i + 1 -> b and i.value = 5 and b.value = True
  } for 5 but 3 seq
  run egAttributeHoldsNil   { some a : Attribute | one a.children and a.children.elems in Nil } for 4 but 3 seq
  run egAttributeHoldsFloat { some a : Attribute | a.children.elems in Float and some a.children } for 4 but 3 seq
  run egRootSaysItsSortByATrait { some r : Root, a : Attribute, b : Bool | a in r.attributes[Name] and a.children = 0 -> b and b.value = True and no a.attributes } for 4 but 3 seq
  check ValuesAreNeverAlone { all v : Nil + IntNode + Float + Bool | one children.v } #{BOUND}
ALS
report(run_alloy(gen + "\n\n" + vals, "E"), "holds", "admitted")

puts "\nF. The OCaml lowering compiles, and the example of 2026-11-24 can be built in it under a root"
ml = OcamlOut.new(model).text + <<~ML

  let leaf v : attribute = { attributes = NameMap.empty; children = [SimpleNode v] }
  let a : element =
    { kind = Some (Other_kind "a");
      complex_node = { attributes = NameMap.singleton "x" (leaf (Bool true)); children = [] } }
  let example : element =
    { kind = Some RootKind;
      complex_node = { children = [Element a; SimpleNode (Text "hello!")];
                       attributes = NameMap.singleton "b" (leaf (Int 909)) } }
  let () = assert (is_root example && not (is_root a))
  let () = Printf.printf "a root with %d children and %d attribute\\n"
             (List.length example.complex_node.children) (NameMap.cardinal example.complex_node.attributes)
ML
Dir.mktmpdir("chikara-ml-") do |dir|
  File.write(File.join(dir, "tree.ml"), ml)
  out, st = Open3.capture2e("ocaml", File.join(dir, "tree.ml"))
  $fails += 1 unless st.success?
  puts "   " + (st.success? ? "compiled and ran: #{out.strip}" : "FAILED:\n#{out}")
  File.write(File.join(__dir__, "failed-F.ml"), ml) unless st.success?
end

puts "\n#{$fails.zero? ? 'Nothing failed.' : "#{$fails} failure(s)."}"
exit($fails.zero? ? 0 : 1)
