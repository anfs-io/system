#!/usr/bin/env bash
# The glossaries (FORMAT.md 2.13): a store's builders' GLOSSARY.md, at its root, and its tree's
# consumers' glossaries (docs/concepts/glossary.md in a repository the store counts, or the
# store's glossary.consumers), each term in one of them only. Sourced by format.sh for lint.
#
#   _gl_files             the glossaries: GL_FILES (absolute paths), GL_AUD[f] (builders or
#                         consumers), GL_SHOW[f] (the path a finding names)
#   _gl_load              their terms, into GL_T_* (below)
#   _gl_lint              [lint: glossary], the shape, and [lint: vocabulary], an avoided word
#                         in an open item, a unit, a standard, a guide or a consumers' page
#
# A glossary's shape: an intro, then one `### <term>` heading per term (`## ` headings group
# them), each with its definition, one paragraph of at most two sentences, then a list of its
# fields, each `- <Field>: <value>`: Avoid (the words not to use for it, comma-separated), Old
# names, Decided (where it was settled: an item's id, a unit's decision, an ADR) and See (the page
# that explains it). Fenced code is not read.

# shellcheck disable=SC2034,SC2153 # the globals here are read by format.sh and the tests; U_FILE is format.sh's
GL_FIELDS="avoid|old names|decided|see"
GL_STORE_FILE="GLOSSARY.md"
GL_CONSUMERS_DEFAULT="docs/concepts/glossary.md"

# The glossaries of the source (after _fmt_load, _fmt_config): its own GLOSSARY.md, and each
# repository of its tree (FMT_PI's, P_RCANON) that has the consumers' glossary
_gl_files() {
  local r rel="${_CFG_GLOSS_CONSUMERS:-$GL_CONSUMERS_DEFAULT}"
  local -a rs=()
  GL_FILES=()
  declare -gA GL_AUD=() GL_SHOW=()
  if [[ -f "$FMT_SRC/$GL_STORE_FILE" ]]; then
    GL_FILES+=("$FMT_SRC/$GL_STORE_FILE"); GL_AUD["$FMT_SRC/$GL_STORE_FILE"]=builders GL_SHOW["$FMT_SRC/$GL_STORE_FILE"]="$GL_STORE_FILE"
  fi
  # the store's own repository has a consumers' glossary too when it is a product's (an
  # organisation with user docs in its store's repo is rare; it is read the same way)
  if [[ -f "$FMT_SRC/$rel" ]]; then
    GL_FILES+=("$FMT_SRC/$rel"); GL_AUD["$FMT_SRC/$rel"]=consumers GL_SHOW["$FMT_SRC/$rel"]="$rel"
  fi
  [[ -n "${FMT_PI:-}" && -n "${P_RCANON[$FMT_PI]:-}" ]] || return 0
  IFS="$RS" read -ra rs <<< "${P_RCANON[$FMT_PI]}"
  for r in "${rs[@]}"; do
    [[ -n "$r" && "$r" != "$FMT_SRC" && -f "$r/$rel" ]] || continue
    [[ -z "${GL_AUD["$r/$rel"]:-}" ]] || continue
    GL_FILES+=("$r/$rel"); GL_AUD["$r/$rel"]=consumers GL_SHOW["$r/$rel"]="$(anfs_display "$r/$rel")"
  done
}

# One record per term: T file line term sentences extra avoid old decided see (US-joined).
# sentences: the definition's ("" none); extra: the lines that are neither the definition nor a
# field; fields: their values, a field given twice joined by ", "
# shellcheck disable=SC2016 # awk's program, not bash's
_GL_AWK='
function flush() {
  if (term != "") printf "T%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s\n", US, tfile, US, tline, US, term, US, sent, US, extra, US, f["avoid"], US, f["old names"], US, f["decided"], US, f["see"]
  term = ""; sent = ""; extra = 0; def = ""; indef = 0; done = 0
  delete f
}
function sentences(t,   n) {
  gsub(/`[^`]*`/, "x", t)
  gsub(/\]\([^)]*\)/, "]", t)
  gsub(/(^|[ (])(e\.g|i\.e|etc|vs|cf)\./, " x", t)
  n = gsub(/[.!?]["'"'"')]*([ \t]+|$)/, "|", t)
  sub(/[ \t]+$/, "", t)
  if (t != "" && t !~ /\|$/) n++
  return n
}
FNR == 1 { if (term != "") flush(); fm = ($0 ~ /^---[ \t]*$/); fence = 0; if (fm) next }
fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
/^[ \t]*(```|~~~)/ { fence = !fence; if (term != "") extra++; next }
fence { next }
/^### / { flush(); term = substr($0, 5); sub(/[ \t#]+$/, "", term); gsub(/\*\*|`/, "", term); tline = FNR; tfile = FILENAME; next }
/^##? / { flush(); next }
term == "" { next }
{
  line = $0
  if (line ~ /^[ \t]*$/) { if (indef) { sent = sentences(def); indef = 0; done = 1 } next }
  l = tolower(line)
  if (match(l, /^[-*] (avoid|old names|decided|see):/)) {
    if (indef) { sent = sentences(def); indef = 0 }
    done = 1
    k = substr(l, 3, RLENGTH - 3); v = substr(line, RLENGTH + 1); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
    gsub(/\t/, " ", v)
    f[k] = (f[k] == "" ? v : f[k] ", " v)
    next
  }
  if (!done && !indef && line !~ /^[ \t]*([-*+] |[0-9]+\. |>|\|)/) { indef = 1; def = line; next }
  if (indef) { def = def " " line; next }
  extra++
}
END { if (indef) sent = sentences(def); flush() }'

# Every term of every glossary (after _gl_files), into GL_T (indexes) and GL_T_FILE GL_T_LINE
# GL_T_TERM GL_T_SENT GL_T_EXTRA GL_T_AVOID GL_T_OLD GL_T_DECIDED GL_T_SEE, by index
_gl_load() {
  local k file line term sent extra avoid old decided see n=0
  GL_T=() GL_T_FILE=() GL_T_LINE=() GL_T_TERM=() GL_T_SENT=() GL_T_EXTRA=() GL_T_AVOID=() GL_T_OLD=() GL_T_DECIDED=() GL_T_SEE=()
  [[ ${#GL_FILES[@]} -gt 0 ]] || return 0
  while IFS="$US" read -r k file line term sent extra avoid old decided see; do
    [[ "$k" == T ]] || continue
    GL_T+=("$n")
    GL_T_FILE[n]="$file" GL_T_LINE[n]="$line" GL_T_TERM[n]="$term" GL_T_SENT[n]="$sent" GL_T_EXTRA[n]="$extra"
    GL_T_AVOID[n]="$avoid" GL_T_OLD[n]="$old" GL_T_DECIDED[n]="$decided" GL_T_SEE[n]="$see"
    n=$(( n + 1 ))
  done < <(awk -v US="$US" "$_GL_AWK" "${GL_FILES[@]}")
}

# A field's comma-separated words, cleaned (backticks, quotes, underscores and bold taken off),
# one per line on stdout, lowercased
_gl_words() {
  local w
  local -a ws=()
  IFS=, read -ra ws <<< "$1"
  for w in "${ws[@]}"; do
    w="${w//\`/}" w="${w//\*\*/}" w="${w//\"/}"
    w="${w#"${w%%[![:space:]_]*}"}" w="${w%"${w##*[![:space:]_]}"}"
    [[ -n "$w" ]] && printf '%s\n' "${w,,}"
  done
}

# [lint: glossary] and [lint: vocabulary]
_gl_lint() {
  local i j t show aud key w e target id
  _gl_files
  [[ ${#GL_FILES[@]} -gt 0 ]] || return 0
  _gl_load
  local -A seen=() where=() termof=() avoid=()
  for i in "${GL_T[@]}"; do
    key="${GL_T_TERM[$i],,}"
    if [[ -n "${seen["${GL_T_FILE[$i]}$US$key"]:-}" ]]; then
      _lint "${GL_SHOW[${GL_T_FILE[$i]}]}" "${GL_T_LINE[$i]}" glossary error "${GL_T_TERM[$i]} again (line ${seen["${GL_T_FILE[$i]}$US$key"]}): a term is defined once"
      continue
    fi
    seen["${GL_T_FILE[$i]}$US$key"]="${GL_T_LINE[$i]}"
    if [[ -n "${where[$key]:-}" ]]; then
      _lint "${GL_SHOW[${GL_T_FILE[$i]}]}" "${GL_T_LINE[$i]}" glossary error "${GL_T_TERM[$i]} is a term of ${GL_SHOW[${where[$key]}]} too: a term lives in one glossary, its audience's (the other links it)"
    else
      where[$key]="${GL_T_FILE[$i]}" termof[$key]="$i"
    fi
  done
  for i in "${GL_T[@]}"; do
    t="${GL_T_TERM[$i]}" show="${GL_SHOW[${GL_T_FILE[$i]}]}" aud="${GL_AUD[${GL_T_FILE[$i]}]}"
    if [[ -z "${GL_T_SENT[$i]}" ]]; then
      _lint "$show" "${GL_T_LINE[$i]}" glossary error "$t: no definition (one or two sentences under its heading)"
    elif (( GL_T_SENT[i] > 2 )); then
      _lint "$show" "${GL_T_LINE[$i]}" glossary warning "$t: its definition is ${GL_T_SENT[$i]} sentences: at most two (the why stays in its decision)"
    fi
    (( ${GL_T_EXTRA[$i]:-0} == 0 )) ||
      _lint "$show" "${GL_T_LINE[$i]}" glossary warning "$t: more than its definition and its fields (- Avoid:, - Old names:, - Decided:, - See:): a glossary and nothing else"
    if [[ "$aud" == consumers && -n "${GL_T_DECIDED[$i]}${GL_T_OLD[$i]}" ]]; then
      _lint "$show" "${GL_T_LINE[$i]}" glossary warning "$t: Decided and Old names are history, the builders' glossary's: a consumers' term has none"
    fi
    while IFS= read -r w; do
      [[ -n "$w" ]] || continue
      if [[ -n "${termof[$w]:-}" ]]; then
        j="${termof[$w]}"
        _lint "$show" "${GL_T_LINE[$i]}" glossary error "$t: it avoids $w, which is a term (${GL_SHOW[${GL_T_FILE[$j]}]}:${GL_T_LINE[$j]})"
      fi
      avoid[$w]="$t"
    done < <(_gl_words "${GL_T_AVOID[$i]}")
    # Decided: each part resolves (a link or a path of the store, a unit's decision, an item of
    # the store's prefix; another store's id is [lint: xref]'s)
    local -a parts=()
    IFS=, read -ra parts <<< "${GL_T_DECIDED[$i]}"
    for e in "${parts[@]}"; do
      e="${e#"${e%%[![:space:]]*}"}" e="${e%"${e##*[![:space:]]}"}"
      [[ -n "$e" ]] || continue
      target=""
      if [[ "$e" =~ \]\(([^\)]+)\) ]]; then target="${BASH_REMATCH[1]}"
      elif [[ "$e" =~ ^\`?([A-Za-z0-9_./-]+\.md(#[A-Za-z0-9_-]+)?)\`?$ ]]; then target="${BASH_REMATCH[1]}"
      fi
      if [[ -n "$target" ]]; then
        [[ "$target" != *://* ]] || continue
        if [[ "$aud" == builders ]]; then
          _doc_ref_ok "$target" || _lint "$show" "${GL_T_LINE[$i]}" glossary error "$t: Decided: $target is no file or unit decision of the store"
        else
          [[ -e "${GL_T_FILE[$i]%/*}/${target%%#*}" ]] || _lint "$show" "${GL_T_LINE[$i]}" glossary error "$t: Decided: $target: no such file"
        fi
        continue
      fi
      # shellcheck disable=SC2013 # ids are words
      for id in $(grep -oE "$FMT_ID_PAT" <<< "$e"); do
        [[ -z "$FMT_PREFIX" || "${id%-*}" == "$FMT_PREFIX" ]] || continue
        [[ -n "${I_FILE[$id]:-}" || -n "${ALIAS[$id]:-}" ]] || _lint "$show" "${GL_T_LINE[$i]}" glossary error "$t: Decided: $id is no item"
      done
    done
    # See: a relative link resolves from the glossary's directory
    local s="${GL_T_SEE[$i]}"
    while [[ "$s" =~ \]\(([^\)]+)\) ]]; do
      target="${BASH_REMATCH[1]}" s="${s#*"${BASH_REMATCH[0]}"}"
      [[ "$target" != *:* && "$target" != \#* ]] || continue
      [[ -e "${GL_T_FILE[$i]%/*}/${target%%#*}" ]] || _lint "$show" "${GL_T_LINE[$i]}" glossary error "$t: See: $target: no such file"
    done
  done
  _gl_lint_vocabulary avoid
}

# [lint: vocabulary]: a word a glossary avoids, in an open item, a unit, a standard or a guide of
# the store, or a page of a consumers' docs (the directory two up from its glossary: docs/);
# code, links, quotes and front matter are not read. The severity is glossary.vocabulary's
# (warning; info; off). Usage: _gl_lint_vocabulary <the name of the avoided words' map>
_gl_lint_vocabulary() {
  local -n _av="$1"
  local sev="${CFG_GLOSS_VOCAB:-warning}" id f file ln w rel g d
  [[ "$sev" != off && ${#_av[@]} -gt 0 ]] || return 0
  local -a files=()
  local -A skip=() show=()
  for g in "${GL_FILES[@]}"; do skip[$g]=1; done
  # the items not closed: those the items' tool lists (_fmt_listed: their states its) whose
  # state's category is not done or dropped (_fmt_meaning); every item's file when no tool lists
  # them (dsm reads no item's state: anfs-l2a6f)
  _fmt_meaning
  _fmt_listed
  if $FMT_LISTED; then
    for id in "${LISTED[@]}"; do
      case "${FMT_CAT[${LIST_STATE[$id]}]:-}" in done|dropped) continue ;; esac
      if [[ -n "${I_FILE[$id]:-}" ]]; then files+=("$FMT_SRC/${I_FILE[$id]}"); fi
    done
  else
    for id in "${ITEMS[@]}"; do files+=("$FMT_SRC/${I_FILE[$id]}"); done
  fi
  for f in "${UNITS[@]}"; do files+=("$FMT_SRC/${U_FILE[$f]}"); done
  if $FMT_V21; then
    for f in "${DOCS[@]}"; do
      case "${D_TYPE[$f]}" in standard|guide) files+=("$FMT_SRC/$f") ;; esac
    done
  fi
  # the consumers' pages: every page of the docs directory its glossary is in (docs/concepts/glossary.md: docs/)
  for g in "${GL_FILES[@]}"; do
    [[ "${GL_AUD[$g]}" == consumers ]] || continue
    d="${g%/*}"
    [[ "${_CFG_GLOSS_CONSUMERS:-$GL_CONSUMERS_DEFAULT}" != */*/* ]] || d="${d%/*}"
    while IFS= read -r -d '' f; do
      [[ -z "${skip[$f]:-}" ]] || continue
      files+=("$f")
    done < <(find "$d" -name '.*' -prune -o -type f -name '*.md' -print0 2>/dev/null | LC_ALL=C sort -z)
  done
  [[ ${#files[@]} -gt 0 ]] || return 0
  local words
  words=$(printf '%s\n' "${!_av[@]}")
  while IFS="$US" read -r file ln w; do
    if [[ "$file" == "$FMT_SRC"/* ]]; then rel="${file#"$FMT_SRC"/}"; else rel="$(anfs_display "$file")"; fi
    _lint "$rel" "$ln" vocabulary "$sev" "$w: a glossary avoids it (the term is ${_av[$w]})"
  done < <(GL_WORDS="$words" awk -v US="$US" '
    # RE: the longest run without a space of each word, any of them; what is left out of a line
    # below leaves a space, so a word is in what is left only when its run is in the line: a line
    # RE does not match is not read further (one match, not an index() a word)
    function lit(s,   o, c, i) {
      o = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c ~ /[A-Za-z0-9_-]/) o = o c
        else if (c == "^") o = o "\\^"
        else if (c == "\\") o = o "\\\\"
        else if (c == "]") o = o "[]]"
        else o = o "[" c "]"
      }
      return o
    }
    BEGIN {
      n = split(ENVIRON["GL_WORDS"], W, "\n"); RE = ""
      for (i = 1; i <= n; i++) {
        if (W[i] == "") continue
        m = split(W[i], P, " "); f = ""
        for (j = 1; j <= m; j++) if (length(P[j]) > length(f)) f = P[j]
        RE = RE (RE == "" ? "" : "|") lit(f)
      }
      if (RE == "") RE = "^$x"
    }
    FNR == 1 { fm = ($0 ~ /^---[ \t]*$/); fence = 0; if (fm) next }
    fm { if ($0 ~ /^(---|\.\.\.)[ \t]*$/) fm = 0; next }
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    fence || /^[ \t]*>/ || /^    / { next }
    {
      t = tolower($0)
      if (t !~ RE) next
      gsub(/`[^`]*`/, " ", t)
      gsub(/!?\[[^]]*\]\([^)]*\)/, " ", t)
      gsub(/<[^>]*>/, " ", t)
      gsub(/"[^"]*"/, " ", t)
      gsub(/\342\200\234[^\342]*\342\200\235/, " ", t)
      for (i = 1; i <= n; i++) {
        w = W[i]; if (w == "") continue
        s = t; p = 0
        while ((k = index(s, w)) > 0) {
          b = (k == 1) ? "" : substr(s, k - 1, 1)
          a = substr(s, k + length(w), 1)
          if (a == "s") a = substr(s, k + length(w) + 1, 1)
          if (b !~ /[a-z0-9_\/.-]/ && a !~ /[a-z0-9_\/-]/) { printf "%s%s%s%s%s\n", FILENAME, US, FNR, US, w; break }
          s = substr(s, k + length(w))
        }
      }
    }' "${files[@]}")
}
