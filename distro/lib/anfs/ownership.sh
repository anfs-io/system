#!/usr/bin/env bash
# anfs: one tool keeps each kind (core AGENTS.md, "One tool keeps each kind"; anfs-860hm). What
# each package declares it keeps, and the lines of other packages' code that read or write it.
# Sourced by tests/ownership.sh (the ratchet) and lib/anfs/tool.sh (anfs tool validate's keeps row);
# functions only, the bash floor (lib/anfs/bash.sh), git, yq and awk.
#
#   anfs_ownership_rules <checkout>...   the declarations of every package.yml under the
#                                        checkouts' packages/ (the first checkout's package of a
#                                        name wins) and core's kinds file, as rules: <package> TAB
#                                        <tool> TAB <what> TAB <mode> TAB <needle> TAB <ERE>, one a
#                                        line (the needle a fixed string every hit has: git grep -F
#                                        finds the lines, awk holds them to the ERE); a declared
#                                        resource kind's folder is a `dir` rule (<what> its name,
#                                        no needle): whose code a file under it is
#   anfs_ownership_scan [--cached] <repo> <rules> [<path>...]
#                                        the hits in <repo>'s tracked files (the index with
#                                        --cached; <path>s: pathspecs, default all of it):
#                                        <path> TAB <tool> TAB <what> TAB <line>, one a line
#   anfs_ownership_owner <path>          the package a repo path's code is (the awk below; tests)
#   anfs_ownership_handouts [--cached] <repo> [<path>...]
#                                        the paths handed out in --json (below): <path> TAB <tool>
#                                        TAB handout TAB <line> <command>: <key>, one a line
#
# THE DECLARATION, in package.yml's meta (the tool: the kind's tool:, else the package's name):
#
#   kinds:
#     - {name: items, class: record, files: ["records/*.md"], fields: [state, alias]}
#     - {name: items, class: record, files: ["records/*.md"], fields: [state], store: dsm}
#                                  a record kind with store: has its files kept by that tool (the
#                                  store layer writes them, from its declarations) and its fields by
#                                  its own: the store's code names no field, its tool's no path
#   keeps:
#     state: [dsm]                 XDG directories: $XDG_{STATE,CONFIG,DATA,CACHE}_HOME/anfs/tools/dsm, their
#                                  ~/.local/state/anfs/tools/dsm forms and DSM_{STATE,...}_HOME. A package
#                                  with home/.local/bin/<its name> keeps its own name's without
#                                  saying so
#     files: {store: [store.yml]}   files that are not a kind's records, by what they are
#                                  (<what>; a list: files)
#     trailers: [Dsm-Item]         commit trailers it parses (writing one is everyone's)
#     library: .local/lib/anfs/tools/<name>   its library under home/: the functions defined there whose
#                                  names begin with _ are private
#     tool: anfs                   the keeper, when not the package's name (core's: anfs)
#   section: {schema: ...}         its block of space.yml, keyed by the package's name (wsm's file,
#                                  this package's block: anfs-98gdy)
#
# A resource kind's manifest (manifest:, else <noun>.yml; core's kinds file: package.yml ppm's,
# stack.yml stm's) is its tool's too.
#
# WHAT IS A HIT (<what> in brackets): a code line of another package that names
#   - a kept XDG directory or its variable                                  [state]
#   - a kind's files: a glob (* any run of non-blanks but /) as a path segment  [<kind>]
#   - a kind's field matched or written as front matter text (^state:, "state: ")  [<kind>]
#   - a resource kind's manifest, with a parser on the line (yq, awk, grep, sed, read, File.read,
#     a redirect from it ...)                                                [<kind>]
#   - a kept file (a glob as above)                       [its group's name, or files]
#   - a kept trailer, with a parser on the line (grep, awk, sed, trailers, =~) [trailers]
#   - a kept block of space.yml, read with yq (.dsm; a package.yml's .meta.dsm is not)   [section]
#   - a private function of a kept library, in a package that sources it   [library]
# Never a hit: a comment, a message (echo, printf, warn, ... with no redirect or pipe; a line of a
# string that starts with a capital), a cli.sh --arg or --opt spec (a field's name as an argument's:
# --arg "entry: ..."), a package.yml's files:, fields: and place: declarations, a package reading its own manifest (BASH_SOURCE, pkg_dir, its
# own meta.<name>), a path written with <placeholders> (help text), docs (*.md), tests, fixtures
# and vendored code, and a package's own code. A trailing ` # comment` is left out. Whose code a
# path is: its package (packages/<p>/); a drop-in (home/.local/lib/<tool>.d/, an adapter its tool
# runs) is that tool's; distro/ is core's, but for a tool's own (distro/bin/ppm, distro/lib/ppm/);
# a container's hooks (containers/<c>/<file>) pcm's, its app's code (containers/<c>/<dir>/...) its
# own; images/ and machines/ pmm's, stacks/ stm's, isos/ iso's, agents/ agm's, and any other
# resource kind's folder its tool's, as its package declares it (meta.kinds: the rules' dir rows).
#
# What it cannot see: a path in a variable (`yq ... "$file"`), a path from another tool's JSON,
# then read. The cure is the keeper's: hand out the data, not the path. So a HAND-OUT is a hit too
# [handout]: a package that keeps a kind (meta.kinds) declaring a key file, manifest or <x>_file in
# a command's --table or --detail (its --json), the path its callers would read past it
# (anfs-860hm Q10). Never one: a record's path (the key path; or a command of a record kind's noun,
# and record in a tool that keeps one: dsm's doc, question, record, wim's item and unit: prose is
# edited by hand, a person's editor needs it), a validate command's findings (file= is the
# finding's place, for the person).
[[ -z "${_ANFS_OWNERSHIP_SH:-}" ]] || return 0
_ANFS_OWNERSHIP_SH=1

# A line that parses what it names
_ANFS_OWN_PARSE='(^|[^A-Za-z0-9_])(yq|jq|awk|grep|egrep|sed|cat|head|tail|cut|read)[[:space:]]+([-"$.]|e[a]?[[:space:]]|eval)|(^|[^A-Za-z0-9_])(yq|jq|awk|sed|grep)[[:space:]]+'"'"'|File[.](read|open|foreach)|YAML[.]|safe_load|ReadFile|readFile|<[[:space:]]*["$]'
# A line that parses a trailer
_ANFS_OWN_TRAILER_PARSE='(^|[^A-Za-z0-9_])(grep|awk|sed|match|scan)([^A-Za-z0-9_]|$)|trailers|=~|BASH_REMATCH|--grep'
# Paths never scanned: docs, tests and their fixtures, vendored code, this check and its allowlist
_ANFS_OWN_EXCLUDE=(':(exclude,glob)**/*.md' ':(exclude,glob)**/tests/**' ':(exclude,glob)tests/**'
  ':(exclude,glob)**/test/**' ':(exclude,glob)**/spec/**' ':(exclude,glob)**/fixtures/**'
  ':(exclude,glob)**/testdata/**' ':(exclude,glob)**/vendor/**' ':(exclude,glob)**/*.json' ':(exclude,glob)**/*.tsv'
  ':(exclude,glob)**/*.lock' ':(exclude,glob)**/*.svg' ':(exclude,glob)**/*.css'
  ':(exclude,glob)**/*.js' ':(exclude,glob)**/*.mjs' ':(exclude).ownership-allow'
  ':(exclude).layering-allow')

# A glob as a needle and an ERE path segment: . + ( ) { } | $ literal, * any run of non-blanks
# but /
_anfs_own_glob() {
  local g="$1"
  g=$(printf '%s' "$g" | sed -e 's/[.+(){}|$]/[&]/g' -e 's/\*/[^[:space:]\/]*/g')
  printf '%s\t(^|[^A-Za-z0-9_.-])%s' "${1%%\**}" "$g"
}

# A name as a needle and an ERE word with path characters inside: . literal
_anfs_own_word() {
  local w
  w=$(printf '%s' "$1" | sed -e 's/[.+(){}|$]/[&]/g')
  printf '%s\t(^|[^A-Za-z0-9_.-])%s([^A-Za-z0-9_.-]|$)' "$1" "$w"
}

# The state rules of tool <t> in package <p>
_anfs_own_state() {
  local p="$1" t="$2" n="$3" v
  v=$(printf '%s' "$n" | tr 'a-z-' 'A-Z_')
  printf '%s\t%s\tstate\tany\ttools/%s\t((XDG_(STATE|CONFIG|DATA|CACHE)_HOME[}]?|[.]local/(state|share)|[.]config|[.]cache)/anfs|ANFS_(STATE|CONFIG|DATA|CACHE)_HOME[}]?)/tools/%s([^A-Za-z0-9_.-]|$)\n' \
    "$p" "$t" "$n" "$n"
  printf '%s\t%s\tstate\tany\t%s_\t(^|[^A-Za-z0-9_])%s_(STATE|CONFIG|DATA|CACHE)_HOME([^A-Za-z0-9_]|$)\n' "$p" "$t" "$v" "$v"
}

anfs_ownership_rules() {
  local c yml p t what type val seen=" " kinds="" n
  local -a ymls=()
  local -A dirs=()
  for c in "$@"; do
    [[ -d "$c/packages" ]] || continue
    for yml in "$c"/packages/*/package.yml; do
      [[ -f "$yml" ]] || continue
      p="${yml%/package.yml}" p="${p##*/}"
      [[ "$seen" != *" $p "* ]] || continue
      seen+="$p "
      ymls+=("$yml") dirs[$p]=$(cd "${yml%/package.yml}" && pwd)
      # a tool keeps its own name's directories
      [[ ! -x "${yml%/package.yml}/home/.local/bin/$p" ]] || _anfs_own_state "$p" "$p" "$p"
    done
    [[ -n "$kinds" || ! -f "$c/distro/lib/anfs/kinds" ]] || kinds="$c/distro/lib/anfs/kinds"
  done
  # core's kinds: its tools (ppm, stm) keep their directories and their manifests
  if [[ -n "$kinds" ]]; then
    # a tool with its own library in distro/lib/<tool>/ is its own package (ppm); else core's (stm)
    local name class noun manifest kp
    while read -r name class noun t manifest _; do
      [[ -n "$name" && "$name" != \#* ]] || continue
      # anfs's own state kinds (organizations, sources: anfs-gptfs Q8) are core's, shared by every
      # tool (the log, the event log, the kinds register): no keeper beside core
      [[ "$class" != state ]] || continue
      # anfs's own resource kinds (feeds) are core's too: no state of a tool beside core's
      kp=core
      if [[ "$t" != anfs ]]; then
        [[ ! -d "${kinds%/anfs/kinds}/$t" ]] || kp="$t"
        _anfs_own_state "$kp" "$t" "$t"
      fi
      [[ "$class" != resource || -z "$manifest" || "$manifest" == - ]] ||
        printf '%s\t%s\t%s\tparse\t%s\n' "$kp" "$t" "$name" "$(_anfs_own_word "$manifest")"
    done < "$kinds"
  fi
  (( ${#ymls[@]} )) || return 0
  # one yq over every package.yml: <package> TAB <tool> TAB <what> TAB <type> TAB <value>
  while IFS=$'\t' read -r p t what type val; do
    [[ -n "$p" && -n "$val" ]] || continue
    case "$type" in
      file) printf '%s\t%s\t%s\tany\t%s\n' "$p" "$t" "$what" "$(_anfs_own_glob "$val")" ;;
      field) printf '%s\t%s\t%s\tfield\t%s:\t(\\^%s:|["'"'"']%s:[[:space:]])\n' "$p" "$t" "$what" "$val" "$val" "$val" ;;
      manifest) printf '%s\t%s\t%s\tparse\t%s\n' "$p" "$t" "$what" "$(_anfs_own_word "$val")"
        printf '%s\t%s\t%s\tdir\t\t\n' "$p" "$t" "$what" ;;
      state) _anfs_own_state "$p" "$t" "$val" ;;
      trailer) printf '%s\t%s\ttrailers\ttrailer\t%s\t(^|[^A-Za-z0-9_-])%s([^A-Za-z0-9_-]|$)\n' "$p" "$t" "$val" "$val" ;;
      section) printf '%s\t%s\tsection\tyq\t.%s\t[.]%s([^A-Za-z0-9_-]|$)\n' "$p" "$t" "$val" "$val" ;;
      library) printf '%s\t%s\tlibrary\tlibrary\t%s\t%s\n' "$p" "$t" "${dirs[$p]}" "$val" ;;
    esac
  done < <(yq -r '
    (filename | sub("/package.yml$"; "")) as $dir | ($dir | sub("^.*/"; "")) as $p
    | (.meta // {}) as $m | ($m.keeps.tool // $p) as $kt
    | (([$m.kinds // []] | flatten | .[] | select(tag == "!!map")
        | (.class // "resource") as $c | (.noun // (.name | sub("s$"; ""))) as $n
        | (.tool // $p) as $t | .name as $k | (.store // $t) as $ft | (.store // $p) as $fp
        | (((.files // [])[] | [$fp, $ft, $k, "file", .]),
           ((.fields // [])[] | [$p, $t, $k, "field", .]),
           (select($c == "resource") | [$p, $t, $k, "manifest", (.manifest // ($n + ".yml"))]))),
       (($m.keeps.state // [])[] | [$p, $kt, "state", "state", .]),
       (($m.keeps.files // []) | if tag == "!!map" then (to_entries[] | .key as $k | .value[] | [$p, $kt, $k, "file", .])
          else (.[] | [$p, $kt, "files", "file", .]) end),
       (($m.keeps.trailers // [])[] | [$p, $kt, "trailers", "trailer", .]),
       (select(($m.keeps.library // "") != "") | [$p, $kt, "library", "library", $m.keeps.library]),
       (select(($m.section // "") != "") | [$p, $kt, "section", "section", $p]))
    | @tsv' "${ymls[@]}" 2>/dev/null)
}

# The awk that names a path's package (owner()) and skips what is not code (skip())
_ANFS_OWN_AWK='
function owner(path,   p, n, x) {
  n = split(path, p, "/")
  if (p[1] == "packages") {
    if (match(path, /\/\.local\/lib\/[a-z0-9-]+\.d\//)) {
      x = substr(path, RSTART + 12, RLENGTH - 15)
      if (x != "anfs") return x
    }
    return p[2]
  }
  if (p[1] == "distro") {
    if (p[2] == "bin" && p[3] != "anfs" && (p[3] in tools)) return p[3]
    if (p[2] == "lib" && n > 3 && p[3] != "anfs" && (p[3] in tools)) return p[3]
    return "core"
  }
  if (p[1] == "containers") return (n <= 3) ? "pcm" : p[2]
  if (p[1] == "images" || p[1] == "machines") return "pmm"
  if (p[1] == "stacks") return "stm"
  if (p[1] == "isos") return "iso"
  if (p[1] == "agents") return "agm"
  if (p[1] == "skills") return "skill:" p[2]
  if (p[1] in kdir) return kdir[p[1]]
  return (kernel ? "core" : repo)
}
function skip(text,   t) {
  t = text; sub(/^[ \t]+/, "", t)
  if (t ~ /^(#|\/\/|\*|-- |<!--|;)/) return 1
  # a line of a string a person reads (a message, help text continued)
  if (t ~ /^["'"'"'][A-Z]/) return 1
  if (t ~ /^(echo|printf|warn|info|note|die|fail|say|log|_?anfs_(die|warn|info|next|hint|note|die_next|fail_next|fail|log)[a-z_]*|log_[a-z]+|_?(msg|hint|warn|die|fail)[a-z_]*|[a-z_]*_(message|msg))[ \t(]/) {
    gsub(/[0-9]?>&[0-9]|[0-9]?>[ \t]*\/dev\/null/, "", t)
    if (t !~ />|\|/) return 1
  }
  return 0
}'

anfs_ownership_owner() {
  awk -v kernel="${2:-1}" -v repo="${3:-repo}" "$_ANFS_OWN_AWK"'
    BEGIN { tools["ppm"]; tools["stm"] } { print owner($0) }' <<< "$1"
}

anfs_ownership_scan() {
  local -a cached=()
  [[ "${1:-}" != --cached ]] || { cached=(--cached); shift; }
  local repo="$1" rules="$2" kernel=0
  shift 2
  local -a paths=("$@") pats=()
  (( ${#paths[@]} )) || paths=(.)
  [[ ! -d "$repo/distro" ]] || kernel=1
  local p t what mode nd ere
  while IFS=$'\t' read -r p t what mode nd ere; do
    [[ "$mode" == library || -z "$nd" ]] || pats+=(-e "$nd")
  done < "$rules"
  # the tools with their own code in distro/ (distro/lib/<tool>/: ppm)
  local tools="" d
  for d in "$repo"/distro/lib/*/; do
    d="${d%/}" d="${d##*/}"
    [[ "$d" == anfs || ! -d "$repo/distro/lib/$d" ]] || tools+="$d "
  done
  if (( ${#pats[@]} )); then
    (cd "$repo" && git grep "${cached[@]}" -I -n --no-color -F "${pats[@]}" -- "${paths[@]}" "${_ANFS_OWN_EXCLUDE[@]}") |
      awk -v rules="$rules" -v kernel="$kernel" -v repo="${repo##*/}" -v tl="$tools" \
        -v parse="$_ANFS_OWN_PARSE" -v tparse="$_ANFS_OWN_TRAILER_PARSE" "$_ANFS_OWN_AWK"'
      BEGIN {
        FS = "\t"; nt = split(tl, tt, " "); for (i = 1; i <= nt; i++) tools[tt[i]]
        while ((getline line < rules) > 0) {
          split(line, f, "\t")
          if (f[4] == "dir") { kdir[f[3]] = f[2]; continue }    # a resource kind folder: the tool keeps it
          if (f[4] == "library" || f[6] == "") continue
          n++; rp[n] = f[1]; rt[n] = f[2]; rw[n] = f[3]; rm[n] = f[4]; nd[n] = f[5]; re[n] = f[6]
        }
        FS = ":"
      }
      {
        path = $1; lno = $2; text = $0; sub(/^[^:]*:[0-9]+:/, "", text)
        if (skip(text)) next
        sub(/[ \t]#[ \t].*$/, "", text)       # a comment after the code
        o = owner(path)
        # a package.yml declares what is kept (a record kind kept in the store of another tool names
        # its files there): a declaration, not code reading them
        if (path ~ /(^|\/)package[.]yml$/ && text ~ /(files|fields|place):/) next
        # its own manifest: its directory from BASH_SOURCE or pkg_dir, its meta.<name>
        self = (text ~ ("BASH_SOURCE|pkg_dir|[.]meta[.]" o "[.]|/home/[.]local/lib/(anfs/tools/)?" o "[^A-Za-z0-9_-]"))
        for (i = 1; i <= n; i++) {
          if (rp[i] == o || rt[i] == o) continue
          if (!index(text, nd[i]) || text !~ re[i]) continue
          if (rm[i] == "parse" && (self || text !~ parse)) continue
          # a cli.sh declaration spec (--arg "entry: An entry of network.yml") is the name of an argument
          # and its help, not front matter: the line without its specs
          if (rm[i] == "field") { t2 = text; gsub(/--(arg|opt)[ \t]+("[^"]*"|\047[^\047]*\047)/, "", t2); if (t2 !~ re[i]) continue }
          if (rm[i] == "trailer" && text !~ tparse) continue
          if (rm[i] == "yq" && (text !~ /(^|[^A-Za-z0-9_])yq([^A-Za-z0-9_]|$)/ || text ~ /-p[ =]?json|<<</)) continue
          # a meta key of the same name in a package.yml (.meta.skills) is not the section
          if (rm[i] == "yq") { t2 = text; gsub(/[.]meta[.][A-Za-z0-9_-]+/, "", t2); if (t2 !~ re[i]) continue }
          # a path in <placeholders> is a description (help, a message), not code
          if (match(text, re[i]) && substr(text, RSTART, RLENGTH) ~ /</) continue
          k = path SUBSEP rt[i] SUBSEP rw[i] SUBSEP lno
          if (k in done) continue
          done[k] = 1
          print path "\t" rt[i] "\t" rw[i] "\t" lno
        }
      }' || true
  fi
  # private functions of a kept library, in the packages that source it
  local dir lib name q defs own users
  while IFS=$'\t' read -r p t what mode dir lib; do
    [[ "$mode" == library && -d "$dir/home/$lib" ]] || continue
    name="${lib##*/}"
    defs=$(grep -rhoE '^[[:space:]]*(function[[:space:]]+)?_[A-Za-z0-9_]+[[:space:]]*\(\)' "$dir/home/$lib" 2>/dev/null |
      sed -E 's/^[[:space:]]*(function[[:space:]]+)?//; s/[[:space:]]*\(\)$//' | sort -u) || true
    [[ -n "$defs" ]] || continue
    # the packages whose code sources it (by its directory, or anfs_lib_dir <name>)
    users=$(cd "$repo" && git grep "${cached[@]}" -l -I -E \
      -e "lib/$name([/\"'[:space:]]|\$)" -e "anfs_lib_dir[[:space:]]+$name([^A-Za-z0-9_-]|\$)" \
      -- 'packages/*' "${_ANFS_OWN_EXCLUDE[@]}" 2>/dev/null | awk -F/ '{ print $2 }' | sort -u) || true
    for q in $users; do
      [[ "$q" != "$p" ]] || continue
      # a name its own package defines is its own (a generic _json)
      own=$(cd "$repo" && git grep "${cached[@]}" -h -o -I -E '^[[:space:]]*(function[[:space:]]+)?_[A-Za-z0-9_]+[[:space:]]*\(\)' \
        -- "packages/$q" 2>/dev/null | sed -E 's/^[[:space:]]*(function[[:space:]]+)?//; s/[[:space:]]*\(\)$//' | sort -u) || true
      local alt
      alt=$(comm -23 <(printf '%s\n' "$defs") <(printf '%s\n' "$own") | paste -sd'|' -)
      [[ -n "$alt" ]] || continue
      # the scanned paths' files of that package: the package, when a path holds it
      local -a in=()
      local x
      for x in "${paths[@]}"; do
        x="${x#./}" x="${x%/}"
        if [[ "$x" == . || "$x" == "" || "packages/$q/" == "$x/"* ]]; then in=("packages/$q"); break
        elif [[ "$x/" == "packages/$q/"* ]]; then in+=("$x")
        fi
      done
      (( ${#in[@]} )) || continue
      (cd "$repo" && git grep "${cached[@]}" -n -I --no-color -E "(^|[^A-Za-z0-9_])($alt)([^A-Za-z0-9_]|\$)" \
        -- "${in[@]}" "${_ANFS_OWN_EXCLUDE[@]}") | awk -v t="$t" "$_ANFS_OWN_AWK"'
        { path = $0; sub(/:.*/, "", path); rest = substr($0, length(path) + 2)
          lno = rest; sub(/:.*/, "", lno); text = substr(rest, length(lno) + 2)
          if (skip(text)) next
          print path "\t" t "\tlibrary\t" lno }' || true
    done
  done < <(awk -F'\t' '$4 == "library"' "$rules")
  return 0
}

# The hand-outs (above) in <repo>'s tracked tools (packages/<p>/home/.local/bin/*; the index with
# --cached): <path> TAB <package> TAB handout TAB <line> <command>: <key>
anfs_ownership_handouts() {
  local -a cached=()
  [[ "${1:-}" != --cached ]] || { cached=(--cached); shift; }
  local repo="$1" f p y k rn text
  shift
  local -a paths=("$@")
  (( ${#paths[@]} )) || paths=(.)
  while IFS= read -r f; do
    [[ "$f" =~ ^packages/([^/]+)/home/\.local/bin/[^/]+$ ]] || continue
    p="${BASH_REMATCH[1]}" y="$repo/packages/$p/package.yml"
    [[ -f "$y" ]] || continue
    # a package that keeps a kind; the nouns of its record kinds (and record, when it has one: dsm's
    # records) hand out records' files
    k=$(yq -r '[(.meta.kinds // [])[] | (.class // "resource") + ":" + (.noun // .name)] | join(" ")' "$y" 2>/dev/null) || continue
    [[ -n "$k" ]] || continue
    k=" $k "
    rn=""
    while [[ "$k" =~ \ record:([^ ]+)\  ]]; do rn+=" ${BASH_REMATCH[1]}"; k="${k/ record:${BASH_REMATCH[1]} / }"; done
    [[ -z "$rn" ]] || rn+=" record"
    if (( ${#cached[@]} )); then text=$(git -C "$repo" show ":$f" 2>/dev/null) || continue
    else text=$(<"$repo/$f") || continue
    fi
    awk -v F="$f" -v P="$p" -v R="$rn " '
      /^[[:space:]]*cli_cmd[[:space:]]/ {
        c = $0; sub(/^[[:space:]]*cli_cmd[[:space:]]+/, "", c)
        if (c ~ /^"/) { sub(/^"/, "", c); sub(/".*/, "", c) } else sub(/[[:space:]].*/, "", c) }
      /--(table|detail) "/ {
        if (c ~ /(^| )validate( |$)/) next
        w = c; sub(/ .*/, "", w)
        if (index(R, " " w " ") && c ~ / /) next
        s = $0; sub(/.*--(table|detail) "/, "", s); sub(/".*/, "", s); n = split(s, k, " ")
        for (i = 1; i <= n; i++)
          if (k[i] ~ /^([A-Z][A-Z_]*:|:)?(file|manifest|[a-z_]+_file)(:[A-Za-z_-]+)?$/) {
            x = k[i]; sub(/^[A-Z_]*:/, "", x); sub(/:.*/, "", x)
            printf "%s\t%s\thandout\t%d %s: %s\n", F, P, NR, c, x }
      }' <<< "$text"
  done < <(git -C "$repo" ls-files "${cached[@]}" -- "${paths[@]}" 2>/dev/null)
  return 0
}

# --- The store side (core AGENTS.md, "The document layers"; anfs-tzel4) -------------------------
#
# What "one tool keeps each kind" cannot see: a record kind declared with store: <tool> (wim's items
# and units, store: dsm) has its files kept by the store tool, which so passes the scan above while
# it interprets them. The store side holds the store engine to the bytes: the store tool's code
# naming a place or a field of a kind another package declares is a hit, and so is a copy of the
# id grammar anywhere, whose one definition is the store tool's (given out by its command).
#
#   anfs_ownership_store_rules <checkout>...
#                                        the rules, from every package.yml's meta.kinds (the first
#                                        checkout's package of a name wins): <store tool> TAB
#                                        <kind> TAB <what> TAB <ERE>, one a line; <what> place or
#                                        a field's name; then the id rule, `*` TAB records TAB id
#                                        TAB <ERE> TAB <the store tools>
#   anfs_ownership_store_scan [--cached] <repo> <rules> [<path>...]
#                                        the hits in <repo>'s tracked code: <path> TAB <kind> TAB
#                                        <what> TAB <line>, one a line (the id grammar's kind:
#                                        records)
#
# WHAT IS A HIT, in the store tool's code (packages/<store tool>/home/: its ui plugin is a client,
# its URLs' words are the kinds' names): a kind's place, each files: glob's and place:'s first
# directory (items/), written as a path ("$src"/items/, "items/, ^items/, items/*, ${rel#items/},
# -- items) [place]; a kind's field (fields:, alias:'s fields, unless: keys and latest:, links:),
# but one the store tool declares for a kind of its own (dsm's docs' item_ids), read as front
# matter: the reader's value (${US}state, $US"state"), the index's fields' '$.state' (its view
# record_fields, the JSON of Quire's columns), the
# text ^state:, an awk map's M["state"] [<field>]. In any package's code: a regular expression of
# the id grammar's shape ([a-z][a-z0-9]{0,11}-[0-9a-z]{4,8}, [a-z][a-z0-9]*-[a-z0-9]{4,} ...)
# [id], but a store tool's own top-level definition (NAME='...'). Never a hit: what the ownership
# scan skips (comments, messages, docs, tests, fixtures, vendored code) and a path written with
# <placeholders>. What it cannot see: a field read through jq or yq (.state over JSON or a file,
# where a notice's state and an item's are one word), a place in a variable: still debts.

# The id grammar's shape as a regular expression's text: [a-z], then [a-z0-9] with *, + or {0,11}
# (or [a-z]+), a dash, then [0-9a-z] or [a-z0-9]
_ANFS_OWN_ID_SHAPE='\[a-z\](\+|\[a-z0-9\](\*|\+|\{0,11\}))?-\[(0-9a-z|a-z0-9)\]'

anfs_ownership_store_rules() {
  local c yml p seen=" " st kind what val d
  local -a ymls=()
  for c in "$@"; do
    [[ -d "$c/packages" ]] || continue
    for yml in "$c"/packages/*/package.yml; do
      [[ -f "$yml" ]] || continue
      p="${yml%/package.yml}" p="${p##*/}"
      [[ "$seen" != *" $p "* ]] || continue
      seen+="$p " ymls+=("$yml")
    done
  done
  (( ${#ymls[@]} )) || return 0
  local stores="" own=" "
  # one yq over every package.yml: <store tool> TAB <kind> TAB <type> TAB <value>; a store tool's
  # own kinds' fields first (type own), the names it may read as its own
  while IFS=$'\t' read -r st kind what val; do
    [[ -n "$st" && -n "$val" ]] || continue
    if [[ "$what" == own ]]; then own+="$st:$val "; continue; fi
    [[ " $stores " == *" $st "* ]] || stores+="${stores:+ }$st"
    case "$what" in
      dir)
        d=$(printf '%s' "$val" | sed -e 's/[.+(){}|$]/[&]/g')
        printf '%s\t%s\tplace\t([/"'"'"'=#%%^`({]%s/|/%s(["'"'"'[:space:])}]|$)|(^|[^A-Za-z0-9_.-])%s/[*$"'"'"'{]|--[[:space:]]+%s([/[:space:]]|$))\n' \
          "$st" "$kind" "$d" "$d" "$d" "$d" ;;
      field)
        [[ "$own" != *" $st:$val "* ]] || continue
        printf '%s\t%s\t%s\t(US[}]?"?%s([^A-Za-z0-9_]|$)|fields[^()]*[$][.]%s([^A-Za-z0-9_]|$)|\\^%s:|M\\["%s"\\])\n' \
          "$st" "$kind" "$val" "$val" "$val" "$val" "$val" ;;
    esac
  done < <(yq -r '
    (filename | sub("/package.yml$"; "") | sub("^.*/"; "")) as $p
    | ([(.meta.kinds // [])[] | select(tag == "!!map" and (.store // "") == "" and (.tool // $p) == $p)]
        | .[] | .name as $k | (.fields // [])[] | [$p, $k, "own", .] | @tsv),
      ([(.meta.kinds // [])[] | select(tag == "!!map" and (.store // "") != "" and .store != (.tool // $p))]
        | .[] | .store as $s | .name as $k
        | ((([(.files // [])[]] + [.place // ""]) | map(sub("/.*$"; "")) | unique | .[]
              | select(test("^[A-Za-z0-9_-]+$")) | [$s, $k, "dir", .]),
           (((.fields // []) + ((.alias // {}).fields // []) + (((.alias // {}).unless // {}) | keys)
              + [(.alias // {}).latest // ""] + (.links // [])) | map(select(. != "")) | unique | .[]
              | [$s, $k, "field", .]))
        | @tsv)' "${ymls[@]}" 2>/dev/null | sort -t$'\t' -k3,3r)
  [[ -z "$stores" ]] || printf '*\trecords\tid\t%s\t%s\n' "$_ANFS_OWN_ID_SHAPE" "$stores"
}

anfs_ownership_store_scan() {
  local -a cached=()
  [[ "${1:-}" != --cached ]] || { cached=(--cached); shift; }
  local repo="$1" rules="$2" kernel=0 tools="" d
  shift 2
  local -a paths=("$@")
  (( ${#paths[@]} )) || paths=(.)
  [[ ! -d "$repo/distro" ]] || kernel=1
  for d in "$repo"/distro/lib/*/; do
    d="${d%/}" d="${d##*/}"
    [[ "$d" == anfs || ! -d "$repo/distro/lib/$d" ]] || tools+="$d "
  done
  [[ -s "$rules" ]] || return 0
  # every line of a store tool's package and every line with the id grammar's shape
  local -a pats=(-e '[a-z0-9]')
  (cd "$repo" && git grep "${cached[@]}" -I -n --no-color -E "${pats[@]}" -- "${paths[@]}" "${_ANFS_OWN_EXCLUDE[@]}") |
    awk -v rules="$rules" -v kernel="$kernel" -v repo="${repo##*/}" -v tl="$tools" "$_ANFS_OWN_AWK"'
    BEGIN {
      FS = "\t"; nt = split(tl, tt, " "); for (i = 1; i <= nt; i++) tools[tt[i]]
      while ((getline line < rules) > 0) {
        split(line, f, "\t")
        if (f[1] == "*") { idre = f[4]; ns = split(f[5], sa, " "); for (i = 1; i <= ns; i++) store[sa[i]]; continue }
        n++; rs[n] = f[1]; rk[n] = f[2]; rw[n] = f[3]; re[n] = f[4]; store[f[1]]
      }
      FS = ":"
    }
    {
      path = $1; lno = $2; text = $0; sub(/^[^:]*:[0-9]+:/, "", text)
      if (skip(text)) next
      sub(/[ \t]#[ \t].*$/, "", text)
      o = owner(path)
      if (idre != "" && text ~ idre && !((o in store) && text ~ /^[ \t]*[A-Z][A-Z0-9_]*=["\047]/)) {
        k = path SUBSEP "records" SUBSEP "id"
        if (!(k in done)) { done[k] = 1; print path "\trecords\tid\t" lno }
      }
      # the store tool: its code under home/ (its ui plugin is a client)
      if (!(o in store) || path !~ ("^packages/" o "/home/")) next
      for (i = 1; i <= n; i++) {
        if (rs[i] != o || text !~ re[i]) continue
        if (match(text, re[i]) && substr(text, RSTART, RLENGTH + 1) ~ /</) continue
        k = path SUBSEP rk[i] SUBSEP rw[i]
        if (k in done) continue
        done[k] = 1
        print path "\t" rk[i] "\t" rw[i] "\t" lno
      }
    }' || true
  return 0
}
