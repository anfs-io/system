#!/usr/bin/env bash
# ppm validate package: each package against its rules, in the validate group's rows (lib/anfs/
# validate.sh, anfs-g2buy): cli_validate_package, the kind packages' (`ppm validate package`, the
# group's default: `ppm validate pcm`). Read-only, static.
#
# THE MANIFEST, every package's (one yq for them all): package.yml (fail: none, it does not parse,
# it is no YAML map; none has no version until vrm freeze sets it: ok), categories (fail: not a list), description (fail: not one line of text; none (skip) or 80 characters or more (warn):
# a package's SHOULD, a tool's MUST (fail: one that ships a command in home/.local/bin); warn: not
# quoted, a SHOULD), anfs.min (when given: warn when it is above the anfs the package is developed against,
# which ppm install then refuses; skip when that is not known). That anfs: the package's own
# source's when it is core (distro/lib/anfs/VERSION beside its packages/), else core's
# (ANFS_CORE_DIR), else this ppm's. anfs tool validate shows these rows (anfs-y7xwg), from
# `ppm validate package <dir> --json`.
#
# THE LAYER (anfs-k61py, task 2), a package's by name (a source's: the layer is a mark, the rule
# what it may depend on; repos do not move):
#
#   core              the libraries, ppm, stm: depends on core only (names nothing above it)
#   agents            what agents need (dsm, wsm, anfsd, agm, psm, ...): core, common and agents
#   common            on core only, for either way in (pcm, pmm, iso, mise, ...): core and common
#   agents-extensions on an agents tool (the harnesses, agents): core, common, agents, its own
#   fleet             the fleet tool: core, common and fleet
#   fleet-extensions  on the fleet tool (tsm, a secrets manager): core, common, fleet, its own
#   person            a person's own config, over anything: no rule
#
# A package of anfs's own with no layer, or any with one not above, fails (another organisation's
# with none warns: its packages are not marked yet, and nothing checks them); a dependency on a layer its own may not use
# fails; a dependency no source has, or one with no layer, warns; an extensions package that
# depends on nothing of its own layer's tool warns (by the rule it is common). A mark by a layer's
# name before anfs-mku3m (anfs, anfs-extensions) is read as the new one and warns, naming it.
#
# THE DEPENDS GRAPH (anfs-vkbjd): a source's packages' depends: (every package of every source,
# the installed ones among them: a dependency is resolved as the layer's is) has no cycle. Each
# package validated is a depends row: ok, or fail naming the shortest loop through it (a -> b -> a;
# a package that depends on itself as <org>/<name> is one too; its own name bare is its other
# organisations' layers, installed with it, no edge). ppm install's resolver does not detect a
# cycle, so it is caught here, where the manifest is written: static, before anything is installed
# (an installed package no source has any more has no manifest to read, and validate installed
# checks its links, not what it declares).
#
# WHICH: those named (a name, <org>/<name>, <org>/ for an organisation's; one no source has fails),
# or every package of every source. A directory (a path: /, ., ~; packages.sh's ppm_dir_arg) is a
# package in a checkout, not installed: its manifest's rows alone (no sources needed). The thing is
# <org>/<name>, or the directory for one no source has. Functions only.

PPM_LAYERS="core agents common agents-extensions fleet fleet-extensions person"
declare -gA PPM_LAYER_MAY=(
  [core]="core"
  [agents]="core common agents"
  [common]="core common"
  [agents-extensions]="core common agents agents-extensions"
  [fleet]="core common fleet"
  [fleet-extensions]="core common fleet fleet-extensions"
  [person]="*"
)
# The layers' names before anfs-mku3m (anfs is the umbrella's name now)
declare -gA PPM_LAYER_RENAMED=([anfs]=agents [anfs-extensions]=agents-extensions)

# What one yq says of each package.yml: its file, version, the description's tag, length and
# whether it has a newline, meta.anfs.min, meta.layer, depends, the categories' tag, the
# file's (each field after "\t=")
_PPM_V_EXPR='filename + "\t=" + ((.version // "") | tostring) + "\t=" + (.description | tag) +
  "\t=" + ((.description // "") | tostring | length | tostring) +
  "\t=" + ((.description // "") | tostring | test("\n") | tostring) +
  "\t=" + ((.meta.anfs.min // "") | tostring) + "\t=" + ((.meta.layer // "") | tostring) +
  "\t=" + ([.depends // []] | flatten | join(" ")) + "\t=" + (.categories | tag) + "\t=" + tag'

# The fields of <files...> (_PPM_V_EXPR's, a line each), one yq; a file that does not parse is a
# line of its own, "<file> TAB !<yq's first line>"
_ppm_v_fields() {
  local out f err
  (( $# )) || return 0
  if out=$(yq -N -r "$_PPM_V_EXPR" "$@" 2>/dev/null); then
    [[ -z "$out" ]] || printf '%s\n' "$out"
    return 0
  fi
  for f in "$@"; do
    if out=$(yq -N -r "$_PPM_V_EXPR" "$f" 2>/dev/null); then printf '%s\n' "$out"
    else
      err=$(yq '.' "$f" 2>&1 >/dev/null) || true
      printf '%s\t!%s\n' "$f" "${err%%$'\n'*}"
    fi
  done
}

# The manifest's rows of package <id>, from its fields (_ppm_v_fields' line, after the file)
# Usage: _ppm_v_manifest <id> <file> <fields line>
_ppm_v_manifest() {
  local id="$1" meta="$2" ver tag len nl min line dir have
  local cats root
  if [[ ! -f "$meta" ]]; then
    anfs_finding "$id" package.yml fail "no package.yml: a package keeps its manifest (deleted alone?)" file="$meta"
    return 1
  fi
  if [[ "$3" == '!'* ]]; then
    anfs_finding "$id" package.yml fail "does not parse: ${3#!}" file="$meta"
    return 1
  fi
  IFS=$'\t' read -r ver tag len nl min _ _ cats root <<< "$3"
  ver="${ver#=}" tag="${tag#=}" len="${len#=}" nl="${nl#=}" min="${min#=}" cats="${cats#=}" root="${root#=}"
  if [[ "$root" != '!!map' ]]; then
    anfs_finding "$id" package.yml fail "not a YAML map (${root:-empty})" file="$meta"
    return 1
  fi
  # a new package has none until the release (vrm freeze sets every manifest's: anfs-0iq1y)
  if [[ -z "$ver" ]]; then anfs_finding "$id" package.yml ok "parses, no version yet (vrm freeze sets it)" file="$meta" field=version
  else anfs_finding "$id" package.yml ok "parses, version $ver" file="$meta"
  fi
  case "$cats" in
    '!!null'|'!!seq'|'') ;;
    *) anfs_finding "$id" categories fail "not a list (${cats}): categories: [a, b]" file="$meta" field=categories ;;
  esac
  # one string (one line): a MUST; under 80 and there at all: a package's SHOULD (AGENTS.md:
  # optional), a tool's MUST (the anfs-tool skill: a package that ships a command in
  # home/.local/bin); quoted: a SHOULD (a ': ' in it then cannot break the file)
  local must=warn f
  for f in "${meta%/package.yml}"/home/.local/bin/*; do [[ ! -f "$f" ]] || { must=fail; break; }; done
  line=""
  while IFS= read -r line || [[ -n "$line" ]]; do [[ "$line" != description:* ]] || break; line=""; done < "$meta"
  if [[ -z "$line" || "$tag" == '!!null' || "$len" == 0 ]]; then
    if [[ "$must" == fail ]]; then anfs_finding "$id" description fail "package.yml has no description: (it ships a command)" file="$meta" field=description
    else anfs_finding "$id" description skip "no description: (optional)" file="$meta" field=description
    fi
  elif [[ "$tag" != '!!str' || "$nl" == true ]]; then
    anfs_finding "$id" description fail "not one line of text (${tag:-?})" file="$meta" field=description
  elif (( len >= 80 )); then
    local why=", SHOULD"
    [[ "$must" != fail ]] || why=": it ships a command"
    anfs_finding "$id" description "$must" "$len characters (under 80$why)" file="$meta" field=description
  elif [[ ! "$line" =~ ^description:[[:space:]]*[\"\'] ]]; then
    anfs_finding "$id" description warn "$len characters; not quoted (SHOULD)" file="$meta" field=description
  else
    anfs_finding "$id" description ok "quoted, $len characters" file="$meta" field=description
  fi
  [[ -n "$min" && "$min" != null ]] || return 0
  dir="${meta%/package.yml}" REPLY=""
  [[ "$dir" != */packages/* ]] || anfs_installed_version "${dir%/packages/*}/distro"
  [[ -n "$REPLY" || -z "${ANFS_CORE_DIR:-}" ]] || anfs_installed_version "$ANFS_CORE_DIR/distro"
  [[ -n "$REPLY" ]] || anfs_installed_version
  have="$REPLY"
  if [[ -z "$have" ]]; then
    anfs_finding "$id" anfs.min skip "min $min; the anfs it is developed against is not known" file="$meta" field=meta.anfs.min
  elif [[ "$(anfs_version_cmp "$have" "$min")" == -1 ]]; then
    anfs_finding "$id" anfs.min warn "min $min is above anfs $have, the one it is developed against: ppm install refuses it there" \
      file="$meta" field=meta.anfs.min
  else
    anfs_finding "$id" anfs.min ok "min $min, at or below anfs $have" file="$meta" field=meta.anfs.min
  fi
}

# ppm validate package [package|dir...]
cli_validate_package() {
  local q f a d dq dl status why warn n org meta w
  local -a ids=() files=() want=() dirs=()
  local -A L=() DEPS=() HAS=() FIRST=() OLD=() FIELDS=() HIT=()
  for a in "$@"; do
    # a directory; one with no package.yml is one still (a staged tree's, its manifest deleted)
    if ppm_dir_arg "$a" || [[ "$a" == /* && -d "$a" ]]; then dirs+=("$a"); else want+=("$a"); fi
  done
  # the directories: their manifests' rows (a checkout's, not installed: no sources needed)
  if (( ${#dirs[@]} )); then
    local -a dfiles=()
    for a in "${dirs[@]}"; do dfiles+=("$(anfs_canon "${a/#\~/$HOME}")/package.yml"); done
    while IFS=$'\t' read -r f meta; do FIELDS[$f]="$meta"; done < <(_ppm_v_fields "${dfiles[@]}")
    for f in "${dfiles[@]}"; do
      if ppm_pkg_id_reply "${f%/package.yml}" 2>/dev/null; then q="$REPLY"; else q="${f%/package.yml}"; fi
      # the bash floor's rules over its files, once its manifest parses (core's validate.sh)
      if _ppm_v_manifest "$q" "$f" "${FIELDS[$f]:-!no answer from yq}"; then anfs_validate_bash "$q" "${f%/package.yml}"; fi
    done
    (( ${#want[@]} )) || return 0
  fi
  collect_packages
  for q in ${PACKAGES[@]+"${PACKAGES[@]}"}; do
    ppm_pkg_dir_reply "$q" || continue
    [[ -f "$REPLY/package.yml" ]] || continue
    HAS[$q]=1
    # a bare name's first organisation, in priority order
    [[ -n "${FIRST[${q#*/}]:-}" ]] || FIRST[${q#*/}]="$q"
    if (( ${#want[@]} )); then
      local hit=false w
      for w in "${want[@]}"; do
        [[ "$q" == "$w" || "${q#*/}" == "$w" || "$w" == "${q%%/*}/" ]] || continue
        hit=true HIT[$w]=1
      done
      $hit || continue
    fi
    ids+=("$q") files+=("$REPLY/package.yml")
  done
  # the layers of every package (a dependency's too), the fields of those validated: one yq
  local -a all=()
  local -A byfile=()
  for q in "${!HAS[@]}"; do ppm_pkg_dir_reply "$q" && all+=("$REPLY/package.yml") && byfile[$REPLY/package.yml]="$q"; done
  local layer deps
  while IFS=$'\t' read -r f meta; do
    q="${byfile[$f]:-}"
    [[ -n "$q" ]] || continue
    FIELDS[$f]="$meta"
    [[ "$meta" != '!'* ]] || continue
    IFS=$'\t' read -r _ _ _ _ _ layer deps _ _ <<< "$meta"
    layer="${layer#=}"
    [[ -z "$layer" || -z "${PPM_LAYER_RENAMED[$layer]:-}" ]] || { OLD[$q]="$layer"; layer="${PPM_LAYER_RENAMED[$layer]}"; }
    L[$q]="$layer" DEPS[$q]="${deps#=}"
  done < <(_ppm_v_fields ${all[@]+"${all[@]}"})

  for w in ${want[@]+"${want[@]}"}; do
    [[ -n "${HIT[$w]:-}" ]] ||
      anfs_finding "$w" package.yml fail "no source has a package $w" fix="ppm list --all '$w'"
  done
  for n in "${!ids[@]}"; do
    q="${ids[$n]}" f="${files[$n]}"
    _ppm_v_manifest "$q" "$f" "${FIELDS[$f]:-!no answer from yq}" || continue
    anfs_validate_bash "$q" "${f%/package.yml}"
    layer="${L[$q]:-}" status=ok why="" warn=""
    if [[ -z "$layer" && "${q%%/*}" != anfs ]]; then
      status=warn why="no layer: unchecked (package.yml meta: {layer: ...}; one of: $PPM_LAYERS)"
    elif [[ -z "$layer" ]]; then
      status=fail why="no layer (package.yml meta: {layer: ...}; one of: $PPM_LAYERS)"
    elif [[ -z "${PPM_LAYER_MAY[$layer]:-}" ]]; then
      status=fail why="layer '$layer' is not one of: $PPM_LAYERS"
    else
      org="${q%%/*}"
      local own=false
      for d in ${DEPS[$q]:-}; do
        _ppm_v_dep "$org" "$d"; dq="$REPLY"
        if [[ -z "$dq" ]]; then warn+="${warn:+; }depends on $d, which no source has"; continue; fi
        dl="${L[$dq]:-}"
        if [[ -z "$dl" ]]; then warn+="${warn:+; }depends on $dq, which has no layer"; continue; fi
        case "$layer:$dl" in agents-extensions:agents|agents-extensions:agents-extensions|fleet-extensions:fleet|fleet-extensions:fleet-extensions) own=true ;; esac
        [[ "${PPM_LAYER_MAY[$layer]}" == "*" || " ${PPM_LAYER_MAY[$layer]} " == *" $dl "* ]] ||
          why+="${why:+; }depends on $dq ($dl): $layer may depend on ${PPM_LAYER_MAY[$layer]// /, } only"
      done
      if [[ -n "$why" ]]; then status=fail
      else
        [[ -z "${OLD[$q]:-}" ]] || warn+="${warn:+; }layer '${OLD[$q]}' is '$layer' now (anfs-mku3m): mark it so"
        case "$layer" in
          agents-extensions|fleet-extensions)
            $own || warn+="${warn:+; }depends on no ${layer%-extensions} package: by the rule it is common" ;;
        esac
        [[ -z "$warn" ]] || { status=warn why="$warn"; }
      fi
      why="$layer${why:+: $why}"
    fi
    anfs_finding "$q" layer "$status" "$why" file="$f" field=meta.layer
  done
  _ppm_v_cycles
}

# The package a dependency <d> of a package of organisation <org> is, into REPLY (empty: no source
# has it): <org>/<name> as given, a bare name its own organisation's first, else the first
# organisation's (HAS and FIRST: cli_validate_package's)
_ppm_v_dep() {
  if [[ "$2" == */* ]]; then REPLY="$2"; [[ -n "${HAS[$REPLY]:-}" ]] || REPLY=""
  elif [[ -n "${HAS[$1/$2]:-}" ]]; then REPLY="$1/$2"
  else REPLY="${FIRST[$2]:-}"
  fi
}

# The depends rows of the packages validated (ids, files: cli_validate_package's), over the graph
# of every package of every source (DEPS): the shortest loop through each, breadth first
_ppm_v_cycles() {
  local q d n i head path
  local -A ADJ=()
  for q in "${!HAS[@]}"; do
    ADJ[$q]=""
    for d in ${DEPS[$q]:-}; do
      # its own name, bare: its other organisations' layers, installed with it (no edge)
      [[ "$d" != "${q#*/}" ]] || continue
      _ppm_v_dep "${q%%/*}" "$d"
      [[ -z "$REPLY" || " ${ADJ[$q]} " == *" $REPLY "* ]] || ADJ[$q]+="${ADJ[$q]:+ }$REPLY"
    done
  done
  for n in "${!ids[@]}"; do
    q="${ids[$n]}"
    # one whose package.yml does not parse has its fail row already
    [[ -n "${FIELDS[${files[$n]}]:-}" && "${FIELDS[${files[$n]}]}" != '!'* ]] || continue
    local -A PREV=()
    local -a queue=(${ADJ[$q]})
    for d in "${queue[@]}"; do PREV[$d]="$q"; done
    i=0
    while [[ -z "${PREV[$q]:-}" ]] && (( i < ${#queue[@]} )); do
      head="${queue[$i]}" i=$((i + 1))
      for d in ${ADJ[$head]:-}; do
        [[ -z "${PREV[$d]:-}" ]] || continue
        PREV[$d]="$head" queue+=("$d")
      done
    done
    if [[ -z "${PREV[$q]:-}" ]]; then
      set -- ${ADJ[$q]}
      d=dependencies; (( $# != 1 )) || d=dependency
      anfs_finding "$q" depends ok "$# $d, no cycle" file="${files[$n]}" field=depends
      continue
    fi
    # back from q along PREV to q: the loop, q first
    path="$q" d="${PREV[$q]}"
    while [[ "$d" != "$q" ]]; do path="$d -> $path" d="${PREV[$d]}"; done
    anfs_finding "$q" depends fail \
      "a cycle: $q -> $path (ppm install cannot order it): drop one of these depends" \
      file="${files[$n]}" field=depends
  done
}
