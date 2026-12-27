# Write the pages of a description as Markdown with Mermaid text, for a document read on GitHub.
# Usage: DCB_MAP_FORMAT=mermaid LC_ALL=C awk -f map.awk -f mermaid.awk < description
# Exit 0: the text is on stdout. Exit 5: only the "problem.<i>=" lines of map.awk are.
#
# map.awk checks the description, expands the marks into two pages and stops at a problem, so the
# END block below sees only sound pages. It reads the arrays of map.awk and changes none.
#
# Each page is its title in bold, one fenced block (a flowchart for the overview, a sequence diagram
# for a flow), and the notes and reasons as a list. Boxes are b1, b2, ... by order, never the ids of
# the description. Every text of the description goes through in_fence() or in_markdown().

# coded(s, keep, start): every ASCII sign of s that is not in keep, written as start<decimal>;
function coded(s, keep, start,   i, c, out) {
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    out = out ((c in decimal) && !index(keep, c) ? start decimal[c] ";" : c)
  }
  return out
}

# in_fence(s): a text inside a mermaid block. Mermaid turns ":fa-car" into an icon and "$$x$$" into a
# formula, even when they are escaped: a character without width keeps the signs apart.
function in_fence(s) {
  s = coded(s, " .,-_/", "#")
  gsub(/#58;fa-/, "#58;#8203;fa-", s)
  gsub(/#36;/, "#36;#8203;", s)
  return s
}

# in_markdown(s): a text outside the block. GitHub reads the signs after it decodes them, and makes links,
# formulas and emoji: a sign alone in a <span> is not read together with the text next to it.
function in_markdown(s,   out) {
  s = coded(s, " ,", "&#")
  gsub(/&#(36|58|64);/, "<span>&</span>", s)
  out = ""
  while (match(s, /[Ww][Ww][Ww]&#46;/)) {
    out = out substr(s, 1, RSTART + 2) "<span>&#46;</span>"
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}

# head(s, width): the beginning of s that fits width characters, without breaking a character.
function head(s, width,   n) {
  n = length(s)
  while (chars(substr(s, 1, n)) > width || substr(s, n + 1, 1) ~ "[\200-\277]") n--
  return substr(s, 1, n)
}

# fold(s, width): s for the block, in lines of at most width characters. Breaks at spaces, and inside
# a word only when the word is longer than a line.
function fold(s, width,   parts, n, i, line, out, piece) {
  n = split(s, parts, " ")
  line = out = ""
  for (i = 1; i <= n; i++) {
    if (line != "" && chars(line " " parts[i]) > width) {
      out = out in_fence(line) "<br/>"
      line = ""
    }
    while (chars(parts[i]) > width) {
      piece = head(parts[i], width)
      out = out in_fence(piece) "<br/>"
      parts[i] = substr(parts[i], length(piece) + 1)
    }
    line = line (line == "" ? "" : " ") parts[i]
  }
  return out in_fence(line)
}

# flowchart(p): the overview p.
function flowchart(p,   i, m, k, text, which) {
  print "flowchart LR"
  for (k = 1; k <= nb[p]; k++) {
    m = bmark[p, k]
    text = in_fence(bname[p, k])
    if (bnote[p, k] != "") text = text "<br/>" in_fence(bnote[p, k])
    if (m != "") text = text "<br/>(" in_fence(word[m]) ")"
    print "  b" k before[bkind[p, k]] "\"" text "\"" behind[bkind[p, k]] (m == "" ? "" : ":::" m)
  }
  for (i = 1; i <= na[p]; i++) {
    m = amark[p, i]
    text = in_fence(atext[p, i]) (unsure[p, i] ? " ?" : "")
    if (m != "") text = text "<br/>(" in_fence(word[m]) ")"
    print "  b" index_of[p, af[p, i]] (unsure[p, i] ? " -.->" : " -->") "|\"" text "\"| b" index_of[p, at[p, i]]
  }
  # The marks: a class for the boxes, and the numbers of the arrows, counted from 0.
  for (k = 1; k <= 3; k++) {
    m = change[k]
    text = "stroke:" color[m] ",stroke-width:4px"
    for (i = 1; i <= nb[p]; i++) if (bmark[p, i] == m) {
      print "  classDef " m " " text
      break
    }
    which = ""
    for (i = 1; i <= na[p]; i++) if (amark[p, i] == m) which = which (which == "" ? "" : ",") (i - 1)
    if (which != "") print "  linkStyle " which " " text
  }
}

# sequence(p): the flow p.
function sequence(p,   i, k) {
  print "sequenceDiagram"
  print "  autonumber"
  for (k = 1; k <= nb[p]; k++)
    print "  " (bkind[p, k] == "person" ? "actor" : "participant") " b" k " as " in_fence(bname[p, k])
  for (i = 1; i <= na[p]; i++)
    print "  b" index_of[p, af[p, i]] (unsure[p, i] ? "-->>" : "->>") "b" index_of[p, at[p, i]] ": " \
      fold(atext[p, i], 60) (unsure[p, i] ? " ?" : "")
}

# list(p): the notes of page p, and the reason of each unsure arrow or step.
function list(p,   i, out, what) {
  out = ""
  for (i = 1; i <= nn[p]; i++) out = out "- " in_markdown(note[p, i]) "\n"
  for (i = 1; i <= na[p]; i++) if (unsure[p, i]) {
    what = i
    if (kind[p] == "overview")
      what = in_markdown(bname[p, index_of[p, af[p, i]]]) " \342\206\222 " in_markdown(bname[p, index_of[p, at[p, i]]])
    out = out "- **?** " what ": " in_markdown(why[p, i]) "\n"
  }
  if (out != "") printf "\n%s", out
}

BEGIN {
  for (i = 33; i < 127; i++) {
    c = sprintf("%c", i)
    if (c !~ /[A-Za-z0-9]/) decimal[c] = i
  }
  # The shape of each kind of box.
  before["person"] = "(["
  behind["person"] = "])"
  before["part"] = "["
  behind["part"] = "]"
  before["data"] = "[("
  behind["data"] = ")]"
  before["outside"] = "[["
  behind["outside"] = "]]"
}

END {
  for (p = 1; p <= np; p++) {
    if (p > 1) print ""
    print "**" in_markdown(ptitle[p]) "**"
    print ""
    print "```mermaid"
    if (kind[p] == "overview") flowchart(p)
    else sequence(p)
    print "```"
    list(p)
  }
}
