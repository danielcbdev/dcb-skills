# Check the description of a diagram (map.txt) and draw it as one HTML page with inline SVG.
# Usage: DCB_MAP_DATE=... DCB_MAP_COMMIT=... LC_ALL=C awk -f map.awk < map.txt
# Exit 0: the page is on stdout. Exit 5: stdout holds "problem.<i>=line <n>: <text>" instead.
# DCB_MAP_FORMAT=mermaid: everything is checked, the drawing too, but no page is printed. Another
# file, loaded after this one, prints the same pages from its own END block.
#
# This file is shared by dcb-learn, its source, and dcb-architect, which adds the marks of a change:
#   words | <today> | <after> | <new> | <changed> | <removed>
#   mark-box | <id> | new|changed|removed | <note of today, only with changed>
#   mark-arrow | <from> | <to> | new|changed|removed | <label of today, only with changed>
# They stand in the overview, before its first box, and turn it into two pages, today and after.
#
# Format: skills/dcb-learn/references/formats.md. All text of the description is escaped, and the
# page has no script and loads nothing. LC_ALL=C makes awk count bytes: chars() counts characters.
# Portable awk only: no regex intervals, no length(array), no printf %c above 127.

function trim(s) {
  sub(/^[ \t]+/, "", s)
  sub(/[ \t]+$/, "", s)
  return s
}

function esc(s) {
  gsub(/&/, "\\&amp;", s)
  gsub(/</, "\\&lt;", s)
  gsub(/>/, "\\&gt;", s)
  gsub(/"/, "\\&quot;", s)
  return s
}

# chars(s): width of s in characters. Continuation bytes are not counted; Chinese, Japanese,
# Korean and emoji (lead bytes 343-355 and 357-364) take the room of two letters.
function chars(s,   n, wide) {
  gsub("[\200-\277]", "", s)
  n = length(s)
  wide = gsub("[\343-\355\357-\364]", "", s)
  return n + wide
}

# problem(line, text): report it once, also when both pages of a marked overview have it.
function problem(line, text) {
  if ((line, text) in told) return
  told[line, text] = 1
  pcount[line]++
  ptext[line, pcount[line]] = text
  problems++
}

# wrap(s, width, max): split s at spaces into at most max lines of width characters: W[1..n].
# Returns n, or 0 when it does not fit.
function wrap(s, width, max,   words, n, i, lines) {
  n = split(s, words, " ")
  lines = 0
  for (i = 1; i <= n; i++) {
    if (chars(words[i]) > width) return 0
    if (lines && chars(W[lines] " " words[i]) <= width) W[lines] = W[lines] " " words[i]
    else {
      if (++lines > max) return 0
      W[lines] = words[i]
    }
  }
  return lines
}

# sentence(line, s, what, limit): report an empty or a long text.
function sentence(line, s, what, limit) {
  if (s == "") problem(line, "empty " what)
  else if (chars(s) > limit) problem(line, what " too long (" limit " characters)")
}

function new_page(what, title) {
  # A marked overview takes two pages: expand() fills the second one.
  if (marked && marked == np) np++
  np++
  kind[np] = what
  ptitle[np] = title
  pline[np] = NR
  nb[np] = na[np] = nn[np] = 0
  sentence(NR, title, "page title", 60)
}

# mark_of(key): the mark of a box (its id) or of an arrow (from SUBSEP to) of the overview.
function mark_of(key) {
  return (key in mark) ? mark[key] : ""
}

# check_marks(p): every mark has its box or arrow on the marked overview p, and an arrow is new or
# removed together with its boxes.
function check_marks(p,   key, e, i, m) {
  if (words_line && !marks) problem(words_line, "words without a mark")
  for (key in mark) {
    if (split(key, e, SUBSEP) < 2) {
      if (!((p, key) in index_of)) problem(mark_line[key], "unknown box: " key)
    } else if (!((p, key) in drawn)) problem(mark_line[key], "no arrow from " e[1] " to " e[2])
  }
  for (i = 1; i <= na[p]; i++) {
    e[1] = af[p, i]
    e[2] = at[p, i]
    for (key = 1; key <= 2; key++) {
      m = mark_of(e[key])
      if ((m == "new" || m == "removed") && mark_of(e[1] SUBSEP e[2]) != m)
        problem(aline[p, i], "the arrow from " e[1] " to " e[2] " must have the mark " m ", as the box " e[key])
    }
  }
}

# put_box(p, i, q, text) and put_arrow(p, i, q, text): add box or arrow i of page p to page q, with
# this note or label. When q is p, the item moves to a place that was already read.
function put_box(p, i, q, text,   k) {
  k = ++nb[q]
  index_of[q, id[p, i]] = k
  id[q, k] = id[p, i]
  bkind[q, k] = bkind[p, i]
  X[q, k] = X[p, i]
  Y[q, k] = Y[p, i]
  bname[q, k] = bname[p, i]
  bnote[q, k] = text
  bmark[q, k] = mark_of(id[p, i])
  bline[q, k] = bline[p, i]
}

function put_arrow(p, i, q, text,   k) {
  k = ++na[q]
  af[q, k] = af[p, i]
  at[q, k] = at[p, i]
  atext[q, k] = text
  unsure[q, k] = unsure[p, i]
  why[q, k] = why[p, i]
  amark[q, k] = mark_of(af[p, i] SUBSEP at[p, i])
  aline[q, k] = aline[p, i]
}

# expand(p): the marked overview p becomes two ordinary pages: p, as it is today, and p + 1, after
# the change.
function expand(p,   q, i, n, key, m, text) {
  q = p + 1
  kind[q] = kind[p]
  pline[q] = pline[p]
  ptitle[q] = ptitle[p] " \302\267 " word["after"]
  text = ptitle[p] " \302\267 " word["today"]
  if (chars(ptitle[p]) <= 60 && (chars(text) > 60 || chars(ptitle[q]) > 60))
    problem(pline[p], "page title too long (60 characters with the word for today or after)")
  ptitle[p] = text

  n = nb[p]
  nb[p] = nb[q] = 0
  for (i = 1; i <= n; i++) {
    key = id[p, i]
    m = mark_of(key)
    text = (key in old ? old[key] : bnote[p, i])
    delete index_of[p, key]
    if (m != "removed") put_box(p, i, q, bnote[p, i])
    if (m != "new") put_box(p, i, p, text)
  }
  if (n && !nb[p]) problem(pline[p], "today needs a box that is not new")
  if (n && !nb[q]) problem(pline[p], "after needs a box that is not removed")

  n = na[p]
  na[p] = na[q] = 0
  for (i = 1; i <= n; i++) {
    key = af[p, i] SUBSEP at[p, i]
    m = mark_of(key)
    text = atext[p, i]
    if (key in old) {
      text = old[key]
      if (!wrap(text (unsure[p, i] ? " ?" : ""), 14, 2)) problem(mark_line[key], "arrow label too long (2 lines of 14 characters)")
    }
    if (m != "removed") put_arrow(p, i, q, atext[p, i])
    if (m != "new") put_arrow(p, i, p, text)
  }

  # The notes are about the change.
  nn[q] = nn[p]
  nn[p] = 0
  for (i = 1; i <= nn[q]; i++) {
    note[q, i] = note[p, i]
    nline[q, i] = nline[p, i]
  }
}

# limits(p): report the first box, arrow, step or sentence that is too many on page p.
function limits(p,   i, n, says) {
  if (nb[p] > 9) problem(bline[p, 10], "more than 9 boxes on this page")
  if (kind[p] == "feature") {
    if (na[p] > 10) problem(aline[p, 11], "more than 10 steps on this page")
    return
  }
  if (na[p] > 14) problem(aline[p, 15], "more than 14 arrows on this page")
  for (i = 1; i <= nn[p]; i++) says[nline[p, i]] = 1
  for (i = 1; i <= na[p]; i++) if (unsure[p, i]) says[aline[p, i]] = 1
  n = 0
  for (i = 1; i <= NR; i++) if (i in says && ++n == 11) problem(i, "more than 10 sentences on this page")
}

# overlaps(l, t, r, b): the rectangle touches a placed label or badge.
function overlaps(l, t, r, b,   i) {
  for (i = 1; i <= placed; i++)
    if (l < R[i] && r > L[i] && t < B[i] && b > T[i]) return 1
  return 0
}

# on_box(p, l, t, r, b): the rectangle touches a box of page p.
function on_box(p, l, t, r, b,   k) {
  for (k = 1; k <= nb[p]; k++)
    if (l < X[p, k] + BW / 2 && r > X[p, k] - BW / 2 && t < Y[p, k] + BH / 2 && b > Y[p, k] - BH / 2) return 1
  return 0
}

function place(l, t, r, b) {
  placed++
  L[placed] = l
  T[placed] = t
  R[placed] = r
  B[placed] = b
}

# hits(x1, y1, x2, y2, l, t, r, b): the segment meets the rectangle (Liang-Barsky).
function hits(x1, y1, x2, y2, l, t, r, b,   dx, dy, lo, hi, i, p, q, c) {
  dx = x2 - x1
  dy = y2 - y1
  lo = 0
  hi = 1
  for (i = 1; i <= 4; i++) {
    if (i == 1) { p = -dx; q = x1 - l }
    else if (i == 2) { p = dx; q = r - x1 }
    else if (i == 3) { p = -dy; q = y1 - t }
    else { p = dy; q = b - y1 }
    if (p == 0) {
      if (q < 0) return 0
    } else {
      c = q / p
      if (p < 0) { if (c > lo) lo = c }
      else if (c < hi) hi = c
      if (lo > hi) return 0
    }
  }
  return 1
}

# text_lines(class, x, y, n, step): n lines W[1..n], centred on x, the first baseline at y.
function text_lines(class, x, y, n, step,   i, out) {
  out = ""
  for (i = 1; i <= n; i++)
    out = out sprintf("<text class=\"%s\" x=\"%.1f\" y=\"%.1f\">%s</text>", class, x, y + (i - 1) * step, esc(W[i]))
  return out
}

# arrow(p, g): draw the arrow of group g (from box ga[g] to box gb[g]) with its label or numbers.
# Adds to lines and labels, or reports a problem.
function arrow(p, g,   a, b, k, dx, dy, len, nx, ny, ox, oy, t0, t1, s, x1, y1, x2, y2, twin, n, w, h, i, side, cx, cy, reach, found, tries, t) {
  a = ga[g]
  b = gb[g]
  dx = X[p, b] - X[p, a]
  dy = Y[p, b] - Y[p, a]
  len = sqrt(dx * dx + dy * dy)
  nx = -dy / len
  ny = dx / len
  twin = ((b SUBSEP a) in group)
  ox = oy = 0
  # Two arrows between the same boxes run side by side; the numbers on them need more room.
  if (twin) {
    s = (kind[p] == "overview" ? 8 : 13)
    ox = nx * s
    oy = ny * s
  }
  # Cut the line where it leaves box a and where it enters box b.
  t0 = 2
  t1 = 2
  if (dx != 0) {
    s = (dx > 0 ? BW / 2 - ox : -BW / 2 - ox) / dx
    if (s < t0) t0 = s
    s = (dx > 0 ? BW / 2 + ox : ox - BW / 2) / dx
    if (s < t1) t1 = s
  }
  if (dy != 0) {
    s = (dy > 0 ? BH / 2 - oy : -BH / 2 - oy) / dy
    if (s < t0) t0 = s
    s = (dy > 0 ? BH / 2 + oy : oy - BH / 2) / dy
    if (s < t1) t1 = s
  }
  x1 = X[p, a] + ox + t0 * dx
  y1 = Y[p, a] + oy + t0 * dy
  x2 = X[p, a] + ox + (1 - t1) * dx
  y2 = Y[p, a] + oy + (1 - t1) * dy
  for (k = 1; k <= nb[p]; k++) {
    if (k == a || k == b) continue
    if (hits(x1, y1, x2, y2, X[p, k] - BW / 2 - 9, Y[p, k] - BH / 2 - 9, X[p, k] + BW / 2 + 9, Y[p, k] + BH / 2 + 9)) {
      problem(gline[g], "the arrow from " id[p, a] " to " id[p, b] " crosses the box " id[p, k] ": move a box")
      return
    }
  }
  lines = lines sprintf("<line class=\"a%s\" x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\"%s marker-end=\"url(#m%d%s)\"/>\n", \
    (gmark[g] == "" ? "" : " " gmark[g]), x1, y1, x2, y2, (gsure[g] ? "" : " stroke-dasharray=\"7 5\""), \
    p, (gmark[g] == "" ? "" : "-" gmark[g]))

  # The label goes beside the line, the numbers of the steps go on it.
  found = 0
  if (kind[p] == "overview") {
    n = wrap(gtext[g], 14, 2)
    if (gmark[g] != "") W[++n] = "(" word[gmark[g]] ")"
    w = 0
    for (i = 1; i <= n; i++) if (chars(W[i]) > w) w = chars(W[i])
    w = w * 6.3 + 4
    h = n * 14
    # A single arrow has its label above, or on the right of a vertical line.
    if (!twin && (ny > 0.01 || (ny > -0.01 && nx < 0))) { nx = -nx; ny = -ny }
    # The head of a marked arrow is larger.
    reach = (gmark[g] == "" ? 5 : 9) + w / 2 * (nx < 0 ? -nx : nx) + h / 2 * (ny < 0 ? -ny : ny)
  } else {
    n = 1
    W[1] = gtext[g]
    w = chars(W[1]) * 8 + 12
    if (w < 24) w = 24
    h = 24
    reach = 0
  }
  tries = split("0.5 0.36 0.64 0.25 0.75", t, " ")
  for (side = 1; side >= (twin || !reach ? 1 : -1) && !found; side -= 2)
    for (i = 1; i <= tries && !found; i++) {
      cx = x1 + (x2 - x1) * t[i] + side * nx * reach
      cy = y1 + (y2 - y1) * t[i] + side * ny * reach
      if (!on_box(p, cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2) && \
          !overlaps(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2)) found = 1
    }
  if (!found) {
    problem(gline[g], "no room for the text of the arrow from " id[p, a] " to " id[p, b] ": move a box or use fewer words")
    return
  }
  place(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2)
  if (kind[p] == "overview")
    labels = labels sprintf("<rect class=\"h\" x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%d\"/>", cx - w / 2, cy - h / 2, w, h) \
      text_lines("l", cx, cy - h / 2 + 11, n, 14) "\n"
  else labels = labels badge(cx, cy, w, W[1])
}

function badge(cx, cy, w, s) {
  return sprintf("<rect class=\"k\" x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"24\" rx=\"12\"/><text class=\"m\" x=\"%.1f\" y=\"%.1f\">%s</text>\n", \
    cx - w / 2, cy - 12, w, cx, cy + 5, esc(s))
}

# mark_badge(p, k): the word of the marked box k, on the first of its corners that no arrow reaches.
function mark_badge(p, k,   w, c, g, cx, cy, free) {
  w = chars(word[bmark[p, k]]) * 6.6 + 8
  for (c = 1; c <= 5 && !free; c++) {
    # Top right, top left, bottom right, bottom left; when all are taken, top right again.
    cx = X[p, k] + (c % 2 ? 1 : -1) * (BW / 2 + 3 - w / 2)
    cy = Y[p, k] + (c == 3 || c == 4 ? 1 : -1) * BH / 2
    free = 1
    for (g = 1; g <= ng; g++)
      if (hits(X[p, ga[g]], Y[p, ga[g]], X[p, gb[g]], Y[p, gb[g]], cx - w / 2 - 8, cy - 17, cx + w / 2 + 8, cy + 17)) free = 0
  }
  place(cx - w / 2, cy - 9, cx + w / 2, cy + 9)
  return sprintf("<g class=\"%s\"><rect class=\"w\" x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"18\" rx=\"4\"/><text class=\"v\" x=\"%.1f\" y=\"%.1f\">%s</text></g>\n", \
    bmark[p, k], cx - w / 2, cy - 9, w, cx, cy + 4, esc(word[bmark[p, k]]))
}

# arrowhead(name, size, fill): a marker for the end of a line.
function arrowhead(name, size, fill) {
  return sprintf("<marker id=\"%s\" viewBox=\"0 0 10 10\" refX=\"9\" refY=\"5\" markerWidth=\"%s\" markerHeight=\"%s\" orient=\"auto\"><path d=\"M0 0L10 5L0 10z\" fill=\"%s\"/></marker>", \
    name, size, size, fill)
}

# draw(p): the section of page p.
function draw(p,   k, g, i, a, b, n, m, x0, x1, y0, y1, w, h, y, boxes, extra, heads, out, key) {
  split("", group)
  ng = 0
  placed = 0
  lines = labels = boxes = extra = ""
  # Arrows with the same direction between the same boxes share one line.
  for (i = 1; i <= na[p]; i++) {
    a = index_of[p, af[p, i]]
    b = index_of[p, at[p, i]]
    key = a SUBSEP b
    if (!(key in group)) {
      group[key] = ++ng
      ga[ng] = a
      gb[ng] = b
      gsure[ng] = 0
      gtext[ng] = ""
      gline[ng] = aline[p, i]
      gmark[ng] = amark[p, i]
    }
    g = group[key]
    if (!unsure[p, i]) gsure[g] = 1
    if (kind[p] == "overview") gtext[g] = atext[p, i] (unsure[p, i] ? " ?" : "")
    else gtext[g] = gtext[g] (gtext[g] == "" ? "" : ", ") i (unsure[p, i] ? "?" : "")
  }
  # Steps inside one box: a badge on its corner. Placed first, because it cannot move.
  for (g = 1; g <= ng; g++) if (ga[g] == gb[g]) {
    a = ga[g]
    w = chars(gtext[g]) * 8 + 12
    if (w < 24) w = 24
    labels = labels badge(X[p, a] + BW / 2 - w / 2 + 6, Y[p, a] - BH / 2, w, gtext[g])
    place(X[p, a] + BW / 2 - w + 6, Y[p, a] - BH / 2 - 12, X[p, a] + BW / 2 + 6, Y[p, a] - BH / 2 + 12)
  }
  for (k = 1; k <= nb[p]; k++) if (bmark[p, k] != "") labels = labels mark_badge(p, k)
  for (g = 1; g <= ng; g++) if (ga[g] != gb[g]) arrow(p, g)

  x0 = y0 = 99999
  x1 = y1 = 0
  for (k = 1; k <= nb[p]; k++) {
    if (X[p, k] < x0) x0 = X[p, k]
    if (X[p, k] > x1) x1 = X[p, k]
    if (Y[p, k] < y0) y0 = Y[p, k]
    if (Y[p, k] > y1) y1 = Y[p, k]
    boxes = boxes sprintf("<g class=\"%s\"><rect class=\"b\" x=\"%.1f\" y=\"%.1f\" width=\"%d\" height=\"%d\" rx=\"%d\"/>", \
      bkind[p, k] (bmark[p, k] == "" ? "" : " " bmark[p, k]), X[p, k] - BW / 2, Y[p, k] - BH / 2, BW, BH, radius[bkind[p, k]])
    if (bkind[p, k] == "data")
      boxes = boxes sprintf("<line class=\"d\" x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\"/>", \
        X[p, k] - BW / 2, Y[p, k] - BH / 2 + 8, X[p, k] + BW / 2, Y[p, k] - BH / 2 + 8)
    m = wrap(bnote[p, k], 24, 2)
    n = wrap(bname[p, k], 15, 2)
    y = Y[p, k] - (n * 18 + (m ? m * 14 + 2 : 0)) / 2 + 14
    # Room for the line at the top of a data box.
    if (bkind[p, k] == "data") y += 5
    boxes = boxes text_lines("t", X[p, k], y, n, 18)
    if (m) {
      wrap(bnote[p, k], 24, 2)
      boxes = boxes text_lines("n", X[p, k], y + n * 18 - 1, m, 14)
    }
    boxes = boxes "</g>\n"
  }

  out = sprintf("<section>\n<h1>%s</h1>\n<h2>%s</h2>\n", esc(title), esc(ptitle[p]))
  # The page is as wide as the drawing needs, so a small one is drawn larger. The height decides
  # too: with 10 sentences below, everything must fit one A4 page.
  h = y1 - y0 + BH + 28
  w = x1 - x0 + BW + 40
  if (w < 700) w = 700
  if (w < h * 2.7) w = h * 2.7
  out = out sprintf("<svg role=\"img\" aria-label=\"%s\" viewBox=\"%.1f %.1f %.1f %.1f\">\n", \
    esc(ptitle[p]), (x0 + x1 - w) / 2, y0 - BH / 2 - 16, w, h)
  heads = arrowhead("m" p, 7, "#475569")
  for (i = 1; i <= 3; i++) if (index(lines, "url(#m" p "-" change[i] ")"))
    heads = heads arrowhead("m" p "-" change[i], "4.5", color[change[i]])
  out = out "<defs>" heads "</defs>\n" lines boxes labels "</svg>\n"
  if (kind[p] == "overview") {
    for (i = 1; i <= nn[p]; i++) extra = extra "<li>" esc(note[p, i]) "</li>\n"
    for (i = 1; i <= na[p]; i++) if (unsure[p, i])
      extra = extra "<li><b>?</b> " esc(bname[p, index_of[p, af[p, i]]] " \342\206\222 " bname[p, index_of[p, at[p, i]]] ": " why[p, i]) "</li>\n"
    if (extra != "") out = out "<ul>\n" extra "</ul>\n"
  } else {
    for (i = 1; i <= na[p]; i++) extra = extra "<li>" esc(atext[p, i]) (unsure[p, i] ? " <b>?</b> " esc(why[p, i]) : "") "</li>\n"
    out = out "<ol>\n" extra "</ol>\n"
  }
  return out sprintf("<footer>%s \302\267 %s%s</footer>\n</section>\n", esc(title), esc(today), (commit == "" ? "" : " \302\267 " esc(commit)))
}

# print_page(): the whole document.
function print_page(   p, i) {
  print "<!DOCTYPE html>"
  print "<html><head><meta charset=\"utf-8\">"
  print "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'\">"
  print "<meta name=\"viewport\" content=\"width=device-width\">"
  print "<title>" esc(title) "</title>"
  print "<style>"
  print "@page{size:A4 landscape;margin:12mm}"
  print "*{print-color-adjust:exact;-webkit-print-color-adjust:exact}"
  print "body{margin:0;background:#fff;color:#0f172a;font-family:\"Helvetica Neue\",Arial,\"Liberation Sans\",\"Noto Sans\",sans-serif}"
  print "section{break-after:page}section:last-child{break-after:auto}"
  print "h1{font-size:13px;font-weight:400;color:#475569;margin:0}h2{font-size:24px;margin:2px 0 10px}"
  print "svg{display:block;width:100%;height:auto}text{text-anchor:middle}"
  print ".b{stroke-width:2}.person .b{fill:#ecfdf5;stroke:#047857}.part .b{fill:#eff6ff;stroke:#1d4ed8}.data .b{fill:#fffbeb;stroke:#b45309}.outside .b{fill:#f8fafc;stroke:#475569}"
  print ".d{stroke:#b45309;stroke-width:2}.a{stroke:#475569;stroke-width:2}"
  print ".t{font-size:15px;font-weight:600;fill:#0f172a}.n{font-size:11px;fill:#334155}"
  print ".h{fill:#fff}.l{font-size:12px;fill:#1e293b}"
  print ".k{fill:#0f172a}.m{font-size:13px;font-weight:600;fill:#fff}"
  print "ul,ol{margin:12px 0 0;padding:0 0 0 24px;font-size:14px;line-height:1.55}"
  print "footer{margin-top:12px;font-size:11px;color:#475569}"
  if (marked) {
    for (i = 1; i <= 3; i++)
      printf ".%s .b,.a.%s{stroke:%s;stroke-width:4}.%s .d{stroke:%s}.%s .w{fill:%s}\n", \
        change[i], change[i], color[change[i]], change[i], color[change[i]], change[i], color[change[i]]
    print ".v{font-size:11px;font-weight:600;fill:#fff}"
  }
  print "@media screen{body{max-width:1080px;margin:24px auto;padding:0 16px}section{margin-bottom:56px}}"
  print "</style></head><body>"
  for (p = 1; p <= np; p++) printf "%s", page[p]
  print "</body></html>"
}

BEGIN {
  BW = 146
  BH = 84
  today = ENVIRON["DCB_MAP_DATE"]
  commit = ENVIRON["DCB_MAP_COMMIT"]
  radius["person"] = 30
  radius["part"] = 10
  radius["data"] = 3
  radius["outside"] = 0
  split("new changed removed", change, " ")
  color["new"] = "#15803d"
  color["changed"] = "#b45309"
  color["removed"] = "#b91c1c"
  # Invisible characters that change the order or the look of a text (as in policy.sh).
  hidden = "\330\234|\341\240\216|\342\200[\213-\217\252-\256]|\342\201[\240-\244\246-\251]|\357\273\277"
}

{
  if (NR == 1 && substr($0, 1, 3) == "\357\273\277") $0 = substr($0, 4)
  sub(/\r$/, "")
  gsub(/\t/, " ")
  if ($0 ~ "[\001-\037\177]" || $0 ~ hidden) {
    problem(NR, "control character or invisible character")
    next
  }
  line = trim($0)
  if (line == "" || substr(line, 1, 1) == "#") next
  nf = split(line, f, "|")
  for (i = 1; i <= nf; i++) f[i] = trim(f[i])
  for (i = nf + 1; i <= 8; i++) f[i] = ""
  item = f[1]
  most = 0
  if (item == "title" || item == "overview" || item == "feature" || item == "note") { least = most = 2 }
  else if (item == "box") { least = 6; most = 7 }
  else if (item == "arrow" || item == "step") { least = 4; most = 6 }
  else if (item == "words") { least = most = 6 }
  else if (item == "mark-box") { least = 3; most = 4 }
  else if (item == "mark-arrow") { least = 4; most = 5 }
  if (!most) { problem(NR, "unknown item: " item); next }
  if (nf < least) { problem(NR, "missing field in " item); next }
  if (nf > most) { problem(NR, "too many fields in " item " (a text cannot hold |)"); next }

  if (item == "title") {
    if (titles++) { problem(NR, "more than one title"); next }
    if (np) problem(NR, "the title must come first")
    title = f[2]
    sentence(NR, title, "title", 60)
    next
  }
  if (!titles && !told_title++) problem(NR, "the title must come first")

  if (item == "overview" || item == "feature") {
    if (item == "overview" && overviews++) problem(NR, "more than one overview")
    if (item == "feature" && !np) problem(NR, "the first page must be the overview")
    if (item == "feature" && ++features > 6) problem(NR, "more than 6 feature pages")
    new_page(item, f[2])
    next
  }
  if (!np) { problem(NR, item " outside a page"); next }

  if (item == "note") {
    if (kind[np] != "overview") { problem(NR, "note belongs to the overview"); next }
    sentence(NR, f[2], "sentence", 130)
    note[np, ++nn[np]] = f[2]
    nline[np, nn[np]] = NR
    next
  }

  if (item == "words" || item == "mark-box" || item == "mark-arrow") {
    if (kind[np] != "overview") { problem(NR, item " belongs to the overview"); next }
    if (nb[np]) { problem(NR, item " must come before the first box"); next }
    marked = np
  }

  if (item == "words") {
    if (words_line) { problem(NR, "more than one words"); next }
    words_line = NR
    n = split("today after new changed removed", part, " ")
    for (i = 1; i <= n; i++) {
      word[part[i]] = f[i + 1]
      sentence(NR, f[i + 1], "word for " part[i], (i < 3 ? 20 : 10))
    }
    next
  }

  if (item == "mark-box" || item == "mark-arrow") {
    if (!marks++ && !words_line) problem(NR, item " needs words before it")
    # The mark is the field after the id, or after the two ids.
    i = (item == "mark-box" ? 3 : 4)
    key = (i == 3 ? f[2] : f[2] SUBSEP f[3])
    if (f[i] !~ /^(new|changed|removed)$/) { problem(NR, "the mark must be new, changed or removed"); next }
    if (key in mark) {
      problem(NR, "a second mark for the " (i == 3 ? "box " f[2] : "arrow from " f[2] " to " f[3]))
      next
    }
    mark[key] = f[i]
    mark_line[key] = NR
    if (f[i + 1] == "") next
    if (f[i] != "changed") { problem(NR, "only changed takes a text of today"); next }
    if (i == 3 && !wrap(f[4], 24, 2)) problem(NR, "box note too long (2 lines of 24 characters)")
    old[key] = f[i + 1]
    next
  }

  if (item == "box") {
    if (f[2] !~ /^[a-z0-9-]+$/ || length(f[2]) > 20) { problem(NR, "the id must be 1 to 20 of a-z, 0-9 and -"); next }
    if (f[3] !~ /^(person|part|data|outside)$/) { problem(NR, "the kind must be person, part, data or outside"); next }
    if (f[4] !~ /^[1-5]$/) { problem(NR, "the column must be 1 to 5"); next }
    if (f[5] !~ /^[1-3]$/) { problem(NR, "the row must be 1 to 3"); next }
    if ((np, f[2]) in index_of) { problem(NR, "two boxes with the id " f[2]); next }
    # A new box is not there today, and a removed one is not there after: those two can share a place.
    m = (np == marked ? mark_of(f[2]) : "")
    if ((m != "new" && (np, f[4], f[5], "today") in taken) || (m != "removed" && (np, f[4], f[5], "after") in taken)) {
      problem(NR, "two boxes at column " f[4] ", row " f[5])
      next
    }
    if (m != "new") taken[np, f[4], f[5], "today"] = 1
    if (m != "removed") taken[np, f[4], f[5], "after"] = 1
    k = ++nb[np]
    bline[np, k] = NR
    index_of[np, f[2]] = k
    id[np, k] = f[2]
    bkind[np, k] = f[3]
    X[np, k] = 83 + (f[4] - 1) * 246
    Y[np, k] = 58 + (f[5] - 1) * 158
    bname[np, k] = f[6]
    bnote[np, k] = f[7]
    if (f[6] == "") problem(NR, "empty box name")
    else if (!wrap(f[6], 15, 2)) problem(NR, "box name too long (2 lines of 15 characters)")
    if (f[7] != "" && !wrap(f[7], 24, 2)) problem(NR, "box note too long (2 lines of 24 characters)")
    next
  }

  # arrow or step
  if (item == "arrow" && kind[np] != "overview") { problem(NR, "arrow belongs to the overview: use step"); next }
  if (item == "step" && kind[np] != "feature") { problem(NR, "step belongs to a feature page: use arrow"); next }
  if (item == "arrow" && f[2] == f[3]) { problem(NR, "an arrow needs two different boxes"); next }
  if (nf > 4 && f[5] != "unsure") { problem(NR, "expected unsure in the fifth field, or nothing"); next }
  if (f[5] == "unsure" && f[6] == "") { problem(NR, "missing reason after unsure"); next }
  if (item == "step" && f[5] == "unsure" && chars(f[4] f[6]) > 125) problem(NR, "sentence too long (125 characters with its reason)")
  else if (item == "step") sentence(NR, f[4], "sentence", 130)
  else if (f[4] == "") problem(NR, "empty arrow label")
  else if (!wrap(f[4] (f[5] == "" ? "" : " ?"), 14, 2)) problem(NR, "arrow label too long (2 lines of 14 characters)")
  if (item == "arrow" && f[5] == "unsure") sentence(NR, f[6], "sentence", 75)
  if (item == "arrow" && (np, f[2], f[3]) in drawn) {
    problem(NR, "a second arrow from " f[2] " to " f[3] ": join the two texts")
    next
  }
  drawn[np, f[2], f[3]] = 1
  i = ++na[np]
  af[np, i] = f[2]
  at[np, i] = f[3]
  atext[np, i] = f[4]
  unsure[np, i] = (f[5] == "unsure")
  why[np, i] = f[6]
  aline[np, i] = NR
}

END {
  if (!titles && !told_title) problem(1, "no title")
  else if (!overviews && !features) problem(1, "no overview")
  for (p = 1; p <= np; p++) {
    # The second page of a marked overview, still to be filled.
    if (!(p in kind)) continue
    if (!nb[p]) problem(pline[p], "page without boxes")
    if (kind[p] == "feature" && !na[p]) problem(pline[p], "feature without steps")
    for (i = 1; i <= na[p]; i++) {
      if (!((p, af[p, i]) in index_of)) problem(aline[p, i], "unknown box: " af[p, i])
      if (af[p, i] != at[p, i] && !((p, at[p, i]) in index_of)) problem(aline[p, i], "unknown box: " at[p, i])
    }
  }
  if (marked) {
    if (marked == np) np++
    check_marks(marked)
    expand(marked)
  }
  for (p = 1; p <= np; p++) limits(p)
  # Drawing needs a sound description. It can still find problems of its own.
  for (p = 1; p <= np; p++) {
    sound = nb[p] > 0
    for (i = 1; i <= na[p]; i++)
      if (!((p, af[p, i]) in index_of) || !((p, at[p, i]) in index_of)) sound = 0
    if (sound) page[p] = draw(p)
  }
  if (problems) {
    n = 0
    for (i = 1; i <= NR || i == 1; i++)
      for (k = 1; k <= pcount[i] && n < 20; k++) printf "problem.%d=line %d: %s\n", ++n, i, ptext[i, k]
    exit 5
  }
  if (ENVIRON["DCB_MAP_FORMAT"] != "mermaid") print_page()
}
