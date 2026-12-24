# dsm's reading of a commit message's trailers (FORMAT.md 7; anfs-860hm). One reader for the
# index, dsm git history list, progress without the index, and dsm git check commit-msg, so all
# four agree.
#
# A TRAILER is a "Key: value" line (the key letters, digits and -, a colon, then a blank and the
# value, or nothing: git's empty one; a line that starts with a blank continues the one above it, as git folds them) in a
# trailer paragraph: a paragraph after the subject whose every line is one. git reads only the
# message's last paragraph (git interpret-trailers); dsm reads every such paragraph, so a
# Dsm-Item: set apart from Co-Authored-By: by a blank line still names its item, and a
# "Dsm-Item:" in a sentence, or in a paragraph of prose, never does. final: the trailer is in the
# message's last paragraph (where git reads it).
#
#   -v mode=index     records "<sha> US <message>" (RS-separated): every trailer, a line
#                     "<sha> US <k> US <key> US <value> US <final>" (k from 1) into the file -v out;
#                     on stdout, each commit with a -v key trailer: "<sha> US <values, RS-joined>"
#   -v mode=items     records "<m> US <short> US <subject> US <message>": a line "<m> US <short> US
#                     <subject> US <values of -v key, RS-joined>" for each commit with one
#   -v mode=commits   dsm git history list's records (RS-separated: <sha> US <short> US <time> US
#                     <author> US <subject> US <message> US <files>), those in [lo, hi) only, the
#                     message replaced by the -v key values (GS-joined); with -v shas (a file, a
#                     sha a line) only the commits it names; with -v want (KEY or KEY=VALUE, a key
#                     in any case; several GS-joined) only those with each such trailer
#   -v mode=check     one message (the whole input): "final <n>" and "other <n>", how many -v key
#                     trailers with a value are in its last paragraph and how many in another
#
# Keys compare in any case, as git's do (Dsm-Item:, dsm-item:).

# The trailers of <msg> into NT, TK[1..NT], TV[], TF[] (1: in the last paragraph)
function dsm_trailers(msg,    L, n, i, j, s, e, last, ok, c, line, k, v) {
  NT = 0
  n = split(msg, L, "\n")
  last = 0
  for (i = n; i >= 1; i--) if (L[i] !~ /^[ \t]*$/) { last = i; break }
  # the subject: the first paragraph
  i = 1
  while (i <= n && L[i] ~ /^[ \t]*$/) i++
  while (i <= n && L[i] !~ /^[ \t]*$/) i++
  while (i <= n) {
    while (i <= n && L[i] ~ /^[ \t]*$/) i++
    if (i > n) break
    s = i
    while (i <= n && L[i] !~ /^[ \t]*$/) i++
    e = i - 1
    ok = 1
    for (j = s; j <= e; j++) {
      if (L[j] ~ /^[A-Za-z0-9][A-Za-z0-9-]*:([ \t]+[^ \t]|[ \t]*$)/) continue
      if (j > s && L[j] ~ /^[ \t]+[^ \t]/) continue
      ok = 0; break
    }
    if (!ok) continue
    c = NT
    for (j = s; j <= e; j++) {
      line = L[j]
      if (line ~ /^[ \t]/) {
        sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line)
        TV[c] = TV[c] " " line
        continue
      }
      k = line; sub(/:.*/, "", k)
      v = line; sub(/^[^:]*:[ \t]*/, "", v); sub(/[ \t]+$/, "", v)
      c++
      TK[c] = k; TV[c] = v; TF[c] = (e == last) ? 1 : 0
    }
    NT = c
  }
  return NT
}

# The values of the trailers keyed <key> (in any case), joined by <sep>
function dsm_values(key, sep,    i, r, lk) {
  r = ""; lk = tolower(key)
  for (i = 1; i <= NT; i++) if (tolower(TK[i]) == lk) r = r (r == "" ? "" : sep) TV[i]
  return r
}

BEGIN {
  # the shas first, a line each (RS is the records' below)
  if (mode == "commits" && shas != "") { useshas = 1; while ((getline l < shas) > 0) if (l != "") keep[l] = 1; close(shas) }
  FS = US; OFS = US
  if (mode == "check") RS = "\001"
  else RS = LS
  if (mode == "commits") ORS = LS
  if (mode == "commits" && want != "") {
    NW = split(want, WS, GS)
    for (w = 1; w <= NW; w++) {
      WK[w] = WS[w]; WV[w] = ""; WKV[w] = 0
      if (index(WS[w], "=") > 0) { WK[w] = substr(WS[w], 1, index(WS[w], "=") - 1); WV[w] = substr(WS[w], index(WS[w], "=") + 1); WKV[w] = 1 }
      WK[w] = tolower(WK[w])
    }
  }
}

mode == "check" {
  msg = msg (NR > 1 ? RS : "") $0
  next
}

{
  sub(/^\n+/, "")
  if ($0 == "") next
}

mode == "index" {
  sha = $1; msg = substr($0, index($0, US) + 1)
  dsm_trailers(msg)
  for (i = 1; i <= NT; i++) {
    gsub(US, " ", TV[i]); gsub(LS, " ", TV[i])
    print sha US i US TK[i] US TV[i] US TF[i] > out
  }
  v = dsm_values(key, LS)
  if (v != "") print sha US v
  next
}

mode == "items" {
  msg = $0
  for (i = 0; i < 3; i++) msg = substr(msg, index(msg, US) + 1)
  dsm_trailers(msg)
  v = dsm_values(key, LS)
  if (v != "") print $1 US $2 US $3 US v
  next
}

mode == "commits" {
  if (!($3 >= lo && $3 < hi)) next
  if (useshas && !($1 in keep)) next
  dsm_trailers($6)
  for (w = 1; w <= NW; w++) {
    hit = 0
    for (i = 1; i <= NT; i++) if (tolower(TK[i]) == WK[w] && (!WKV[w] || TV[i] == WV[w])) { hit = 1; break }
    if (!hit) next
  }
  $6 = dsm_values(key, GS)
  print
  next
}

END {
  if (mode != "check") exit 0
  sub(/\n+$/, "", msg)
  dsm_trailers(msg)
  nf = 0; no = 0; lk = tolower(key)
  for (i = 1; i <= NT; i++) if (tolower(TK[i]) == lk && TV[i] != "") { if (TF[i]) nf++; else no++ }
  print "final " nf
  print "other " no
}
