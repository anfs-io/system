#!/usr/bin/env bash
# anfs: the kinds register (anfs-x11ls), read. Sourced by paths.sh, and by resolve.sh and
# sources.sh when a caller sourced them without it; nothing but functions and variables. Needs
# nothing else: ANFS_STATE_HOME and _ANFS_DISTRO_BIN when paths.sh set them, else XDG's defaults,
# and ppm's library beside it for what is installed (lib/ppm/installed.sh; no package's
# declarations without ppm).
[[ -z "${_ANFS_KINDS_SH:-}" ]] || return 0
_ANFS_KINDS_SH=1

# The kinds register (anfs-x11ls): the data file kinds beside this library (core's kinds, its
# format and fields), then the kinds ppm's installed packages declare (package.yml meta: kinds),
# cached in $ANFS_STATE_HOME/kinds/declared and read again when ppm's tracker, or an installed
# package's package.yml (a pull), has changed since.
# Every list of kinds reads it, never a list of its own. Loaded once a process, on first use:
#   ANFS_KINDS                      every kind's name, core's first, in the register's order
#   ANFS_KIND_CLASS[<name>]         resource, record or state
#   ANFS_KIND_NOUN, _TOOL, _MANIFEST, _FLAGS (space-separated), _PACKAGE (core for core's),
#   _SUMMARY (the text after --; empty: none). _MANIFEST is the kind's anfs manifest, the file its
#   resource's head (version, description, ...) is read from (container.yml, package.yml);
#   ANFS_KIND_MARKER[<name>] the file that marks a resource's directory in a source, what finds
#   it (marker=, a declaration's marker:; compose.yml for a container), the manifest when the
#   kind names none (sage ndtesnoyxz Q16)
#   anfs_kind_tools                 the tools that own a resource kind, one a line in the
#                                   register's order: <noun> TAB <tool> TAB <summary> (anfs -h's Tools)
#   anfs_kinds [resource|record|state]
#                                   the names, one a line (of one class)
#   anfs_kind_has <name> <flag>     whether the kind has a flag (installed, nested, entries)
#   ANFS_KIND_ORDER[<name>]         its place among the declared kinds (order:, default 50): the
#                                   install order of `anfs source install` and of a stack's kinds
#   ANFS_KIND_STACK[<name>]         what stm needs of a kind a stack may hold (stack:, base64 of its
#                                   JSON; lib/anfs/stacks.sh reads it); empty: none
#   ANFS_KIND_FILES[<name>]         the globs of its records' files (files:, the ownership check's
#                                   declarations), space-separated; empty: none declared (a resource
#                                   kind's files are then its folder's: lib/anfs/git.sh)
#   ANFS_KIND_FIELDS[<name>]        a record kind's front matter fields its tool writes (fields:),
#                                   space-separated
#   ANFS_KIND_STORE[<name>]         the tool that keeps a record kind's files for it (store:, e.g.
#                                   dsm: the store layer writes them, its tool their fields; empty:
#                                   its own tool keeps both)
#   ANFS_KIND_PLACE[<name>]         where the store writes a new record (place:, e.g.
#                                   "records/{id}-{slug}.md"); ANFS_KIND_ID[<name>] how its id is given
#                                   (id: prefix, the store's prefix and a hash; name, the name given)
#   ANFS_KIND_ALIAS[<name>]         the rule for its aliases (alias:, base64 of its JSON, as
#                                   ANFS_KIND_STACK: {"while": {<field>: [<value>...]}}, while a
#                                   record holds its word); empty: none
#   ANFS_KIND_LINKS[<name>]         its fields that hold ids (links:, space-separated): the store's
#                                   index keeps them as links
#   ANFS_KIND_TYPE[<name>]          the command of its tool that gives a store's type of it (type:,
#                                   its words space-separated, e.g. "type show --json"): what
#                                   the store asks the kind's meaning by (anfs-akuyt; padlock Q1 b)
#   ANFS_KIND_ROWS[<name>]          the command of its tool that gives a store's catalog rows of it
#                                   (rows:, its words space-separated, e.g. "list --kind feature --json":
#                                   each row's slug, <record>#<slug>, and the item it names, item_id): what
#                                   the store resolves a row's ref by (anfs-1vgw0)
#   ANFS_KIND_DECISIONS[<name>]     the command of its tool that gives a store's decisions of it
#                                   (decisions:, e.g. "list --kind decision --json": each one's ref): what
#                                   the store checks a decision's ref by (anfs-l2a6f)
#   ANFS_KIND_LIST[<name>]          the command of its tool that lists a store's records of it
#                                   (list:, e.g. "list --json": each one's id and state): what the
#                                   store chooses its records by state from (anfs-l2a6f)
#   ANFS_KIND_QUIRE[<name>]         the Quire type (and kind) a stored record kind's records are
#                                   (quire:, {type: item} or {type: document, kind: unit}: "item",
#                                   "document/unit"): a store's records are all in records/, each
#                                   one's kind by its front matter (spigot, 43zj1tmiuo); empty: none
#   ANFS_KIND_ROLES[<name>]         the fields the store reads for what they are (roles:, a map of a
#                                   role to a field: state, the workflow state; closed, when it was
#                                   closed; unit, the unit it is of), "<role>:<field>" space-separated
#                                   (anfs-89xei: the store names no field of another's kind)
#   ANFS_KIND_PATH[<name>]          where an instance's data is on this host (path:, an activity of
#                                   the paths register, lib/anfs/paths: space, job, machine,
#                                   container, organization; anfs-384f5): an instance kind's
#                                   directory under its organisation, organizations/<org>/<kind>/;
#                                   empty: none (a definition only, or a tool's own state)
#   anfs_kinds_stored <tool>        the record kinds whose files <tool> keeps (store: <tool>), one
#                                   a line in the register's order
#   ANFS_TOOLS                      core's tools and those that install a kind (flag installed), in
#                                   the register's order: ppm first, stm last (paths.sh's default
#                                   until the register is loaded: core's two)
#   anfs_kinds_declare <pkg> <yml>  a package.yml's declarations into the register, uncached: the
#                                   running tool's own (a checkout's, before ppm installs it) and
#                                   those of the packages a stack is about to install (stm)
#   anfs_kinds_declare_json <pkg> <json>
#                                   the same from a package's meta.kinds as JSON (ppm list --meta
#                                   kinds --json's value): a package not installed yet (stm)
#
# Core's kinds file names only core's own kinds (packages: ppm; stacks: stm). Every other kind is
# its tool's package's declaration (anfs-k61py, task 1: core names nothing above it).
_ANFS_KINDS_FILE="${_ANFS_KINDS_FILE:-${BASH_SOURCE[0]%/*}/kinds}"
ANFS_KINDS=()
declare -gA ANFS_KIND_CLASS=() ANFS_KIND_NOUN=() ANFS_KIND_TOOL=() ANFS_KIND_MANIFEST=() ANFS_KIND_MARKER=() ANFS_KIND_FLAGS=() ANFS_KIND_PACKAGE=()
declare -gA ANFS_KIND_SUMMARY=() ANFS_KIND_ORDER=() ANFS_KIND_STACK=() ANFS_KIND_FILES=() _ANFS_KIND_CORE=()
declare -gA ANFS_KIND_FIELDS=() ANFS_KIND_STORE=() ANFS_KIND_PLACE=() ANFS_KIND_ID=() ANFS_KIND_ALIAS=() ANFS_KIND_LINKS=() ANFS_KIND_PATH=()
declare -gA ANFS_KIND_TYPE=() ANFS_KIND_ROWS=() ANFS_KIND_DECISIONS=() ANFS_KIND_LIST=() ANFS_KIND_ROLES=() ANFS_KIND_QUIRE=()
_ANFS_KINDS_LOADED=""

anfs_kinds_load() {
  [[ -z "$_ANFS_KINDS_LOADED" ]] || return 0
  _ANFS_KINDS_LOADED=1
  local cache="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/kinds/declared"
  [[ ! -f "$_ANFS_KINDS_FILE" ]] || _anfs_kinds_read core < "$_ANFS_KINDS_FILE"
  # ppm, asked for the declarations, loads the register too: it reads the cache as it is
  [[ -n "${_ANFS_KINDS_BUILDING:-}" ]] || _anfs_kinds_fresh "$cache" || _anfs_kinds_build "$cache" || true
  [[ ! -f "$cache" ]] || _anfs_kinds_read "" < "$cache"
  _anfs_kinds_self
  _anfs_kinds_sort
}

# The running tool's own declarations, when the register has no kind of its: a tool run from its
# package (a checkout, or before ppm recorded it) still knows the kinds it owns. Its package is
# the one its executable is in (<package>/home/.local/bin/<tool>); its package.yml is read only
# when it says kinds: (a bash read, no fork before that)
_anfs_kinds_self() {
  local self="${BASH_SOURCE[-1]:-$0}" tool n yml line
  [[ -n "$self" ]] || return 0
  tool="${self##*/}"
  [[ "$tool" =~ ^[a-z][a-z0-9-]*$ ]] || return 0
  for n in "${ANFS_KINDS[@]}"; do [[ "${ANFS_KIND_TOOL[$n]}" != "$tool" ]] || return 0; done
  [[ ! -L "$self" ]] || self=$(readlink -f "$self" 2>/dev/null) || return 0
  [[ "$self" == */home/.local/bin/"$tool" ]] || return 0
  yml="${self%/home/.local/bin/*}/package.yml"
  [[ -f "$yml" ]] || return 0
  while IFS= read -r line; do
    [[ "$line" != *kinds:* ]] || { line="${yml%/package.yml}"; anfs_kinds_declare "${line##*/}" "$yml"; return 0; }
  done < "$yml"
}

# The register's order: core's kinds as its file has them, then the declared ones by order: (a
# stable sort: the same order, the first declared first); ANFS_TOOLS from it
_anfs_kinds_sort() {
  local n o i
  local -a core=() rest=()
  for n in "${ANFS_KINDS[@]}"; do
    if [[ -n "${_ANFS_KIND_CORE[$n]:-}" ]]; then core+=("$n"); else rest+=("$n"); fi
  done
  if (( ${#rest[@]} > 1 )); then
    # by order:, stable (the first declared first): an insertion sort in the shell, no fork at
    # every start (a few kinds); each order as printf's %d reads it
    local -a sorted=() keys=()
    local j
    for n in "${rest[@]}"; do
      printf -v o '%d' "${ANFS_KIND_ORDER[$n]:-50}"
      j=${#sorted[@]}
      while (( j > 0 && keys[j - 1] > o )); do
        sorted[j]="${sorted[j - 1]}" keys[j]="${keys[j - 1]}"
        j=$((j - 1))
      done
      sorted[j]="$n" keys[j]="$o"
    done
    rest=("${sorted[@]}")
  fi
  ANFS_KINDS=("${core[@]}" "${rest[@]}")
  local tools=" " t
  for n in "${ANFS_KINDS[@]}"; do
    t="${ANFS_KIND_TOOL[$n]}"
    [[ "${ANFS_KIND_CLASS[$n]}" == resource && "$t" =~ ^[a-z][a-z0-9-]*$ && "$t" != ppm && "$t" != stm ]] || continue
    [[ " ${ANFS_KIND_FLAGS[$n]} " == *" installed "* && "$tools" != *" $t "* ]] || continue
    tools+="$t "
  done
  tools="${tools# }"
  ANFS_TOOLS="ppm ${tools}stm"
}

# The declarations of package.yml <yml> (package <pkg>: an address or a directory, for
# ANFS_KIND_PACKAGE) into the register, in the cache's line format; a kind already known is kept.
# Usage: anfs_kinds_declare <pkg> <yml>
anfs_kinds_declare() {
  local pkg="$1" yml="$2" lines
  [[ -f "$yml" ]] || return 1
  lines=$(P="${pkg##*/}" yq -r '(.meta.kinds // []) as $v | strenv(P) as $p | '"$_ANFS_KINDS_EXPR" "$yml" 2>/dev/null) || return 1
  [[ -n "$lines" ]] || return 0
  _anfs_kinds_read "$pkg" <<< "$lines"
  _anfs_kinds_sort
}

# Usage: anfs_kinds_declare_json <pkg> <meta.kinds as JSON>
anfs_kinds_declare_json() {
  local pkg="$1" lines
  lines=$(P="${pkg##*/}" V="$2" yq -n -r '(strenv(V) | from_json) as $v | strenv(P) as $p | '"$_ANFS_KINDS_EXPR" 2>/dev/null) || return 1
  [[ -n "$lines" ]] || return 0
  _anfs_kinds_read "$pkg" <<< "$lines"
  _anfs_kinds_sort
}

# One package's declarations ($v, its meta.kinds; $p, its name) as lines of the register's format:
# the cache's (with package=<org>/<name> when the caller adds it), marker=, order= and stack= flags, and a
# record kind's files=, fields=, store=, place=, id=, alias= (base64 JSON), links=, type=, rows=, decisions=, list=, roles= and quire=
# (<type>[/<kind>])
_ANFS_KINDS_EXPR='([$v] | flatten | .[]) | select(tag == "!!map")
    | (.class // "resource") as $c | (.noun // (.name | sub("s$"; ""))) as $n
    | (if $c == "resource" then $n + ".yml" else "-" end) as $m
    | [.name, $c, $n, (.tool // ($p | sub("^.*/"; ""))), (.manifest // $m),
       (if .installed == true then "installed" else "" end), (if .nested == true then "nested" else "" end),
       (if .entries == true then "entries" else "" end),
       (if (.marker // "") != "" then "marker=" + (.marker | tostring) else "" end),
       (if (.order // "") != "" then "order=" + (.order | tostring) else "" end),
       (if (.stack // "") != "" then "stack=" + (.stack | to_json(0) | @base64) else "" end),
       (if ((.files // []) | length) > 0 then "files=" + ([.files[] | tostring] | join(",")) else "" end),
       (if ((.fields // []) | length) > 0 then "fields=" + ([.fields[] | tostring] | join(",")) else "" end),
       (if (.store // "") != "" then "store=" + (.store | tostring) else "" end),
       (if (.place // "") != "" then "place=" + (.place | tostring) else "" end),
       (if (.id // "") != "" then "id=" + (.id | tostring) else "" end),
       (if (.alias // "") != "" then "alias=" + (.alias | to_json(0) | @base64) else "" end),
       (if ((.links // []) | length) > 0 then "links=" + ([.links[] | tostring] | join(",")) else "" end),
       (if ((.type // []) | length) > 0 then "type=" + ([.type[] | tostring] | join(",")) else "" end),
       (if ((.rows // []) | length) > 0 then "rows=" + ([.rows[] | tostring] | join(",")) else "" end),
       (if ((.decisions // []) | length) > 0 then "decisions=" + ([.decisions[] | tostring] | join(",")) else "" end),
       (if ((.list // []) | length) > 0 then "list=" + ([.list[] | tostring] | join(",")) else "" end),
       (if ((.roles // {}) | length) > 0 then "roles=" + ([.roles | to_entries[] | .key + ":" + (.value | tostring)] | join(",")) else "" end),
       (if (.quire.type // "") != "" then "quire=" + (.quire.type | tostring) + (if (.quire.kind // "") != "" then "/" + (.quire.kind | tostring) else "" end) else "" end),
       (if (.path // "") != "" then "path=" + (.path | tostring) else "" end),
       (if (.summary // "") != "" then "-- " + .summary else "" end)] | map(select(. != "")) | join(" ")'

# Lines of the register's format into the arrays; a name already known is kept as it was (core's
# win, then the first package's). <package>: core, or empty (a cache line's package= flag)
_anfs_kinds_read() {
  local pkg="$1" name class noun tool manifest flags f p x sum
  while read -r name class noun tool manifest flags; do
    [[ -n "$name" && "$name" != \#* ]] || continue
    [[ "$name" =~ ^[a-z][a-z0-9-]*$ && ( "$class" == resource || "$class" == record || "$class" == state ) ]] || continue
    [[ -z "${ANFS_KIND_CLASS[$name]:-}" ]] || continue
    p="$pkg" f="" sum=""
    # the summary: what follows -- (the manifest's place when a kind has no flags either)
    if [[ "$manifest" == -- ]]; then sum="$flags" manifest="" flags=""
    elif [[ "$flags" == "-- "* || "$flags" == -- ]]; then sum="${flags#--}" flags=""
    elif [[ "$flags" == *" -- "* ]]; then sum="${flags#* -- }" flags="${flags%% -- *}"
    fi
    sum="${sum# }"
    local mk="" o="" st="" fl="" fd="" so="" pl="" ir="" al="" ln="" pa="" ty="" rw="" dc="" li="" ro="" qu=""
    for x in $flags; do
      case "$x" in
        package=*) p="${x#package=}" ;;
        marker=*) mk="${x#marker=}" ;;
        order=*) o="${x#order=}" ;;
        stack=*) st="${x#stack=}" ;;
        files=*) fl="${x#files=}" fl="${fl//,/ }" ;;
        fields=*) fd="${x#fields=}" fd="${fd//,/ }" ;;
        store=*) so="${x#store=}" ;;
        place=*) pl="${x#place=}" ;;
        id=*) ir="${x#id=}" ;;
        alias=*) al="${x#alias=}" ;;
        links=*) ln="${x#links=}" ln="${ln//,/ }" ;;
        type=*) ty="${x#type=}" ty="${ty//,/ }" ;;
        rows=*) rw="${x#rows=}" rw="${rw//,/ }" ;;
        decisions=*) dc="${x#decisions=}" dc="${dc//,/ }" ;;
        list=*) li="${x#list=}" li="${li//,/ }" ;;
        roles=*) ro="${x#roles=}" ro="${ro//,/ }" ;;
        quire=*) qu="${x#quire=}" ;;
        path=*) pa="${x#path=}" ;;
        *) f+="${f:+ }$x" ;;
      esac
    done
    [[ "$o" =~ ^[0-9]{1,4}$ ]] || o=""
    [[ "$pkg" != core ]] || _ANFS_KIND_CORE[$name]=1
    ANFS_KIND_ORDER[$name]="${o:-50}" ANFS_KIND_STACK[$name]="$st" ANFS_KIND_FILES[$name]="$fl"
    ANFS_KIND_FIELDS[$name]="$fd" ANFS_KIND_STORE[$name]="$so" ANFS_KIND_PLACE[$name]="$pl"
    ANFS_KIND_ID[$name]="$ir" ANFS_KIND_ALIAS[$name]="$al" ANFS_KIND_LINKS[$name]="$ln"
    ANFS_KIND_PATH[$name]="$pa" ANFS_KIND_TYPE[$name]="$ty" ANFS_KIND_ROWS[$name]="$rw"
    ANFS_KIND_DECISIONS[$name]="$dc" ANFS_KIND_LIST[$name]="$li" ANFS_KIND_ROLES[$name]="$ro"
    [[ "$qu" =~ ^[a-z][a-z0-9_-]*(/[a-z][a-z0-9_-]*)?$ ]] || qu=""
    ANFS_KIND_QUIRE[$name]="$qu"
    ANFS_KINDS+=("$name")
    ANFS_KIND_CLASS[$name]="$class" ANFS_KIND_NOUN[$name]="${noun:-${name%s}}" ANFS_KIND_TOOL[$name]="${tool:--}"
    ANFS_KIND_MANIFEST[$name]="${manifest:--}" ANFS_KIND_FLAGS[$name]="$f" ANFS_KIND_PACKAGE[$name]="${p:-core}"
    ANFS_KIND_MARKER[$name]="${mk:-${manifest:--}}"
    ANFS_KIND_SUMMARY[$name]="$sum"
  done
}

# ppm's library, for what is installed (its records are its own); false without it
_anfs_kinds_ppm() {
  declare -F ppm_installed >/dev/null || source "${BASH_SOURCE[0]%/*}/../ppm/installed.sh" 2>/dev/null
}

# Whether the cache is there and nothing was installed, upgraded or removed since
# (ppm_installed_newer), this library is no newer, and no installed package's package.yml changed (its `# watch` lines: a
# pull that changes a declaration): no process, as every tool's start may ask. Nothing installed
# and no cache: nothing to read again (a test's own cache). No ppm tracker to read (none, or not
# readable: a library that looks for it elsewhere than ppm keeps it): the cache is read as it is,
# never built again from nothing
_anfs_kinds_fresh() {
  local w f n=0 first="" dir
  _anfs_kinds_ppm || return 0
  ppm_installed_watch
  dir="$REPLY"
  [[ -d "$dir" && -r "$dir" && -x "$dir" ]] || return 0
  if ppm_installed_newer "$1"; then return 1; fi
  [[ -f "$1" ]] || return 0
  # a library newer than the cache may read more of a declaration (files:): read them again
  [[ ! "${BASH_SOURCE[0]}" -nt "$1" ]] || return 1
  while read -r w f; do
    [[ "$w" == "#watch" ]] || { first="$w $f"; break; }
    n=$((n + 1))
    [[ ! "$f" -nt "$1" ]] || return 1
  done < "$1"
  # an empty or malformed cache is no register (vjrs9p6vf0: a test's emptied one, newer than the
  # tracker, emptied every index): with a package installed, a build always writes a #watch line
  # for each installed package.yml or a kind's line, so a cache with neither is built again
  (( n > 0 )) || [[ "$first" =~ ^[a-z][a-z0-9-]*\ (resource|record|state)( |$) ]] || ! compgen -G "$dir/*/*.yml" >/dev/null || return 1
}

# Write the cache from `ppm list --meta kinds`: first a `#watch <file>` line for each installed
# package's package.yml (ppm_installed_manifests: through the first link it made), then its
# declarations, one line each in the register's format with package=<org>/<name>. The cache is
# replaced only by a whole build (anfs-vrahl): a step that fails (ppm, the tracker's read, yq) or a
# build with no kind of an installed package that declares one (by ppm's rows, or by the installed
# manifests when ppm answers none: anfs-rzsxm) leaves it as it was and returns 1,
# so the next start builds it again (ppm's tracker is still newer) and a reader keeps the old one
_anfs_kinds_build() {
  local cache="$1" json manifests rows="" want f tmp
  _anfs_kinds_ppm || return 1
  # no tracker to read: no register to write (an empty one would hide every package's kinds)
  ppm_installed_watch
  [[ -d "$REPLY" && -r "$REPLY" && -x "$REPLY" ]] || return 1
  mkdir -p "${cache%/*}" 2>/dev/null || return 1
  [[ -x "${_ANFS_DISTRO_BIN:-}/ppm" ]] || return 1
  json=$(_ANFS_KINDS_BUILDING=1 ANFS_LOG=off ANFS_JSON= "$_ANFS_DISTRO_BIN/ppm" list --meta kinds --json </dev/null 2>/dev/null) ||
    return 1
  manifests=$(ppm_installed_manifests) || return 1
  if [[ "$json" == *[![:space:]]* && "$json" != "[]" ]]; then
    local sel='.[] | select(.status == "installed" or .status == "outdated") | .package as $p | (.value | from_json) as $v'
    # how many installed packages declare kinds (ppm's rows, whatever their values say): a build
    # with a kind of none of them is no register
    want=$(printf '%s' "$json" | yq -p json -r '[.[] | select((.status == "installed" or .status == "outdated") and .value != "[]")] | length' 2>/dev/null) ||
      return 1
    rows=$(printf '%s' "$json" | yq -p json -r "$sel"' | '"$_ANFS_KINDS_EXPR"' | sub(" -- "; " package=" + $p + " -- ") | (select(test(" package=")) // (. + " package=" + $p))' 2>/dev/null) ||
      return 1
    [[ "$want" =~ ^[0-9]+$ ]] || return 1
    # a row is a kind's (its name first: yq answers a line of no kind for a value it cannot read)
    (( want == 0 )) || [[ $'\n'"$rows" == *$'\n'[a-z]* ]] || return 1
  fi
  # no kind in the answer ([] or nothing from a ppm caught mid-merge, its package.yml files
  # changing under it: anfs-rzsxm) while an installed package's manifest declares kinds: no register
  if [[ $'\n'"$rows" != *$'\n'[a-z]* && -n "$manifests" ]]; then
    local -a mf=()
    mapfile -t mf <<< "$manifests"
    f=$(yq -r '.meta.kinds // [] | length' "${mf[@]}" 2>/dev/null) || return 1
    [[ $'\n'"$f" != *$'\n'[1-9]* ]] || return 1
  fi
  tmp="$cache.$$"
  {
    while IFS= read -r f; do
      [[ -z "$f" ]] || printf '#watch %s\n' "$f"
    done <<< "$manifests"
    [[ -z "$rows" ]] || printf '%s\n' "$rows"
  } > "$tmp" 2>/dev/null && mv -f "$tmp" "$cache" 2>/dev/null || { rm -f "$tmp"; return 1; }
}

anfs_kinds() {
  local n
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    [[ -z "${1:-}" || "${ANFS_KIND_CLASS[$n]}" == "$1" ]] && printf '%s\n' "$n"
  done
  return 0
}

anfs_kind_tools() {
  local n t seen=" " s
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    t="${ANFS_KIND_TOOL[$n]}"
    [[ "${ANFS_KIND_CLASS[$n]}" == resource && "$t" =~ ^[a-z][a-z0-9-]*$ && "$seen" != *" $t "* ]] || continue
    seen+="$t "
    s="${ANFS_KIND_SUMMARY[$n]:-}"
    [[ -n "$s" ]] || s="${n^}"
    printf '%s\t%s\t%s\n' "${ANFS_KIND_NOUN[$n]}" "$t" "$s"
  done
}

anfs_kinds_stored() {
  local n
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    [[ "${ANFS_KIND_CLASS[$n]}" != record || "${ANFS_KIND_STORE[$n]:-}" != "$1" ]] || printf '%s\n' "$n"
  done
  return 0
}

anfs_kind_has() {
  anfs_kinds_load
  [[ " ${ANFS_KIND_FLAGS[$1]:-} " == *" $2 "* ]]
}

# The resource kinds (top-level directories) of a source a tool reads, space-separated, in the
# register's order: one each, but pmm's two, machines/ and images/. 1 for a tool that owns none
anfs_tool_dir() {
  local n out=""
  anfs_kinds_load
  for n in "${ANFS_KINDS[@]}"; do
    [[ "${ANFS_KIND_CLASS[$n]}" == resource && "${ANFS_KIND_TOOL[$n]}" == "$1" ]] && out+=" $n"
  done
  [[ -n "$out" ]] || return 1
  echo "${out# }"
}
