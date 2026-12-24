# anfs tool validate's calls rule (lib/anfs/tool.sh, units/cli/07 4b): file:line of each call in
# bash <files> to another tool's install or remove (ppm, psm, or through anfs: anfs ppm|psm|
# package|skill) that does not pass --by. Quoted text with a space in it (a message, help; across
# lines), heredoc bodies and comments are left out; a quoted word stays ("$BIN/ppm"); a line
# ending in \ is joined to the next. -v self=<tool>: its own calls are its business. Usage: awk -v self=<tool> -f calls.awk <file>...
function strip(s,   out, i, c, n) {
  out = ""; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (q != "") {
      if (c == "\\" && q == "\"") { i++; qb = qb "x"; continue }
      if (c != q) { qb = qb c; continue }
      out = out (qb ~ /[ \t]/ ? "" : qb); q = ""; continue
    }
    if (c == "\\") { out = out " "; i++; continue }
    if (c == "\"" || c == "'") { q = c; qb = ""; continue }
    if (c == "#" && (i == 1 || substr(s, i - 1, 1) ~ /[ \t;]/)) break
    out = out c
  }
  if (q != "") qb = qb " "
  return out
}
FNR == 1 { q = ""; hd = ""; buf = ""; start = 0 }
{
  line = $0
  if (hd != "") { t = line; sub(/^[ \t]+/, "", t); if (t == hd) hd = ""; next }
  hl = line; gsub(/<<</, "   ", hl)
  if (q == "" && match(hl, /<<-?[ \t]*['"]?[A-Za-z_]+['"]?/)) {
    h = substr(hl, RSTART, RLENGTH); sub(/^<<-?[ \t]*['"]?/, "", h); sub(/['"]$/, "", h); hd = h
  }
  if (buf == "") start = FNR
  cont = (q == "" && line ~ /\\$/)
  if (cont) line = substr(line, 1, length(line) - 1)
  buf = buf strip(line) " "
  if (cont || q != "") next
  line = buf; buf = ""
  pre = "(^|[;&|(`!{}]|[ \t])"
  wrap = "((tool|exec|command|run|then|do|else|if|time)[ \t]+)?"
  path = "([$][{]?[A-Za-z_]+[}]?/|[A-Za-z0-9_.~/-]*/)?"
  who = "(ppm|psm|anfs[ \t]+(ppm|psm|package|skill))"
  verb = "([ \t]+-[A-Za-z0-9-]+)*[ \t]+(install|remove|rm|add|uninstall)([ \t;)&|]|$)"
  if (match(line, pre wrap path who verb) == 0) next
  w = substr(line, RSTART, RLENGTH)
  if (self != "" && w ~ ("(^|[^A-Za-z0-9_-])" self "[ \t]")) next
  if (line ~ /(^|[ \t])--by([ \t=]|$)/) next
  print FILENAME ":" start
}
