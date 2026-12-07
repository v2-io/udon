# frozen_string_literal: true

desc "Print every XID_Start character, then every XID_Continue character that is not XID_Start"

long_desc <<~DESC
  Reads the sets straight from the Unicode Character Database file
  DerivedCoreProperties.txt (not from Ruby's built-in \\p{XID_Start}, which
  follows whatever Unicode version this Ruby was built with). The files are
  downloaded once from unicode.org and cached under
  ${XDG_CACHE_HOME:-~/.cache}/udon/ucd/<version>/.

  The header line of each section states the UCD version and checks the
  parsed count against the "Total code points" line the file itself gives.

  Each output line starts with the code point of its first character, so a
  line can be located (e.g. U+4E00 is where the CJK ideographs begin).

  The continue-only section is grouped by General_Category (from the same UCD
  version's DerivedGeneralCategory.txt), because it is a mix of very different
  things: digits, connector punctuation, combining marks, and a handful of
  special cases. Combining marks (Mn, Mc) are drawn on U+25CC DOTTED CIRCLE,
  the convention of the Unicode code charts, since alone they attach to
  whatever precedes them or draw nothing. Format characters (Cf, e.g.
  U+200C ZERO WIDTH NON-JOINER) are invisible and are shown as <U+XXXX>.

  Examples:
    dx xid                      # Unicode 18.0.0, 80 per line
    dx xid --per-line 40        # narrower (CJK lines are 2 columns per char)
    dx xid --ucd 17.0.0         # another UCD version
    dx xid --ucd latest         # whatever unicode.org calls latest
    dx xid --flat --bare        # plain code-point order, no prefixes/circles
    dx xid --compare-ruby       # also list where Ruby's \\p{XID_*} differs
DESC

flag :ucd, "--ucd=VERSION", desc: "UCD version, e.g. 18.0.0, 17.0.0, or latest", default: "18.0.0"
flag :per_line, "-n N", "--per-line=N", desc: "Characters per line", default: "80"
flag :flat, "--flat", desc: "Continue-only section in plain code-point order, not grouped by category"
flag :bare, "--bare", desc: "No code-point prefixes, no dotted-circle bases, no <U+XXXX> placeholders"
flag :compare_ruby, "--compare-ruby", desc: "Also report differences from Ruby's built-in \\p{XID_Start}/\\p{XID_Continue}"
flag :refresh, "--refresh", desc: "Re-download the UCD files even if cached"

def run
  require "fileutils"
  require "open-uri"

  per = Integer(per_line)
  core, core_meta = ucd_file("DerivedCoreProperties.txt")
  gc_text, gc_meta = ucd_file("extracted/DerivedGeneralCategory.txt")
  if core_meta[:version] != gc_meta[:version]
    abort "UCD version mismatch: #{core_meta[:version]} vs #{gc_meta[:version]}"
  end

  start_set, start_total = derived_property(core, "XID_Start")
  cont_set, cont_total = derived_property(core, "XID_Continue")
  gc = general_categories(gc_text)

  problems = []
  problems << "XID_Start parsed #{start_set.size}, file says #{start_total}" if start_set.size != start_total
  problems << "XID_Continue parsed #{cont_set.size}, file says #{cont_total}" if cont_set.size != cont_total
  stray = start_set.keys.reject { |cp| cont_set.include?(cp) }
  problems << "#{stray.size} XID_Start characters are not XID_Continue" unless stray.empty?

  only_cont = cont_set.keys.reject { |cp| start_set.include?(cp) }.sort
  starts = start_set.keys.sort
  out = +""

  out << "# Unicode #{core_meta[:version]}  (#{core_meta[:name]}, #{core_meta[:date]})\n"
  out << "# Source: #{core_meta[:url]}\n"
  problems.each { |p| out << "# CHECK FAILED: #{p}\n" }
  out << "\n"
  out << "== XID_Start: #{starts.size} characters (file's own total: #{start_total}) ==\n"
  out << grid(starts, per, gc)
  out << "\n"
  out << "== XID_Continue but not XID_Start: #{only_cont.size} characters " \
         "(#{cont_total} XID_Continue - #{starts.size} XID_Start) ==\n"
  if flat
    out << grid(only_cont, per, gc)
  else
    only_cont.group_by { |cp| gc[cp] }
             .sort_by { |cat, cps| [-cps.size, cat.to_s] }
             .each do |cat, cps|
      out << "\n-- #{cat} #{category_name(cat)}: #{cps.size} --\n"
      out << grid(cps, per, gc)
    end
  end

  out << compare_with_ruby(starts, only_cont) if compare_ruby
  $stdout.write(out)
  exit(1) unless problems.empty?
end

# ---------------------------------------------------------------------------

def grid(cps, per, gc)
  cps.each_slice(per).map do |row|
    cells = row.map { |cp| cell(cp, gc[cp]) }.join
    bare ? "#{cells}\n" : Kernel.format("%-8s %s\n", Kernel.format("U+%04X", row.first), cells)
  end.join
end

def cell(cp, cat)
  ch = [cp].pack("U")
  return ch if bare

  case cat
  when "Mn", "Mc" then "◌#{ch}"
  when "Cf" then Kernel.format("<U+%04X>", cp)
  else ch
  end
end

def category_name(cat)
  {
    "Lu" => "uppercase letter", "Ll" => "lowercase letter", "Lt" => "titlecase letter",
    "Lm" => "modifier letter", "Lo" => "other letter", "Mn" => "nonspacing mark",
    "Mc" => "spacing mark", "Me" => "enclosing mark", "Nd" => "decimal digit",
    "Nl" => "letter number", "No" => "other number", "Pc" => "connector punctuation",
    "Po" => "other punctuation", "Cf" => "format", "Sk" => "modifier symbol"
  }.fetch(cat.to_s, "")
end

# Returns [Set-like Hash of code points, the file's own "Total code points"].
def derived_property(text, prop)
  set = {}
  section = text[/^# Derived Property: #{prop}\b.*?^# Total code points: \d+/m] or
    abort "No '#{prop}' section in DerivedCoreProperties.txt"
  total = section[/^# Total code points: (\d+)/, 1].to_i
  section.each_line do |line|
    next unless (m = line.match(/^([0-9A-F]{4,6})(?:\.\.([0-9A-F]{4,6}))?\s*;\s*#{prop}\b/))

    (m[1].hex..(m[2] || m[1]).hex).each { |cp| set[cp] = true }
  end
  [set, total]
end

def general_categories(text)
  gc = Hash.new("Cn")
  text.each_line do |line|
    next unless (m = line.match(/^([0-9A-F]{4,6})(?:\.\.([0-9A-F]{4,6}))?\s*;\s*(\w\w)\b/))

    (m[1].hex..(m[2] || m[1]).hex).each { |cp| gc[cp] = m[3] }
  end
  gc
end

# Fetches (or reads from cache) a UCD file; returns [text, meta].
def ucd_file(rel)
  base = File.join(ENV.fetch("XDG_CACHE_HOME", File.expand_path("~/.cache")), "udon", "ucd")
  url_ver = ucd == "latest" ? "UCD/latest" : ucd
  url = "https://www.unicode.org/Public/#{url_ver}/ucd/#{rel}"
  cached = ucd == "latest" ? nil : File.join(base, ucd, rel)

  text =
    if cached && File.exist?(cached) && !refresh
      File.read(cached, encoding: "UTF-8")
    else
      $stderr.print "fetching #{url}\n"
      begin
        URI.open(url, &:read).force_encoding("UTF-8")
      rescue OpenURI::HTTPError, SocketError, SystemCallError => e
        abort "Could not fetch #{url}: #{e.message}"
      end
    end

  name = text[/\A# (\S+\.txt)/, 1] or abort "Unexpected header in #{url}"
  version = name[/-(\d+\.\d+\.\d+)\.txt\z/, 1] or abort "No version in header '#{name}' (#{url})"
  if ucd != "latest" && version != ucd
    abort "Asked for UCD #{ucd} but #{url} is #{version}"
  end

  dest = File.join(base, version, rel)
  unless File.exist?(dest) && !refresh && dest == cached
    FileUtils.mkdir_p(File.dirname(dest))
    File.write(dest, text)
  end

  [text, { name: name, version: version, url: url, date: text[/^# Date: (.*)$/, 1]&.strip }]
end

def compare_with_ruby(starts, only_cont)
  ruby_ucd = RbConfig::CONFIG["UNICODE_VERSION"]
  max = 0x10FFFF
  rs = {}
  rc = {}
  (0..max).each do |cp|
    next if cp.between?(0xD800, 0xDFFF)

    ch = [cp].pack("U")
    rs[cp] = true if ch.match?(/\p{XID_Start}/)
    rc[cp] = true if ch.match?(/\p{XID_Continue}/)
  end
  ruby_only_cont = rc.keys.reject { |cp| rs.include?(cp) }

  diff = lambda do |label, file_cps, ruby_cps|
    file_h = file_cps.to_h { |cp| [cp, true] }
    ruby_h = ruby_cps.to_h { |cp| [cp, true] }
    added = file_cps.reject { |cp| ruby_h.include?(cp) }.sort
    removed = ruby_cps.reject { |cp| file_h.include?(cp) }.sort
    s = +"#{label}: file #{file_cps.size}, Ruby #{ruby_cps.size}; " \
         "#{added.size} only in file, #{removed.size} only in Ruby\n"
    s << "  only in file: #{ranges(added)}\n" unless added.empty?
    s << "  only in Ruby: #{ranges(removed)}\n" unless removed.empty?
    s
  end

  "\n== Compared with Ruby #{RUBY_VERSION}'s built-in properties (Unicode #{ruby_ucd}) ==\n" +
    diff.call("XID_Start", starts, rs.keys) +
    diff.call("XID_Continue-only", only_cont, ruby_only_cont)
end

def ranges(cps)
  cps.slice_when { |a, b| b != a + 1 }.map do |r|
    r.size == 1 ? Kernel.format("U+%04X", r[0]) : Kernel.format("U+%04X..U+%04X (%d)", r[0], r[-1], r.size)
  end.join(", ")
end
