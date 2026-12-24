#!/usr/bin/env bash
# ppm validate: each package's layer (package.yml meta: {layer: ...}) against what it depends on
# (anfs-k61py, task 2). Repos do not move: the layer is a mark, the rule what it may depend on.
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
# A directory (a path: /, ., ~; packages.sh's ppm_dir_arg) is a package in a checkout, not
# installed: its package.yml's own rows (_validate_dir), the checks anfs tool check shows
# (anfs-y7xwg): it parses with a version, the description, meta.anfs.min. The CHECK column says
# which: layer for a package by name. Functions only.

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

# The package.yml rows of package <dir> (a checkout's, not installed), appended to out (cmd_validate's):
# package.yml (fail: does not parse, no version), description (fail: none, not one line of text, 80
# characters or more; warn: not quoted, SHOULD), anfs.min (when given: warn when it is above the anfs
# the package is developed against, which ppm install then refuses; skip when that is not known).
# That anfs: the package's own source's when it is core (distro/lib/anfs/VERSION beside its
# packages/), else core's (ANFS_CORE_DIR), else this ppm's. bad counts the fails. The package is
# <org>/<name> when it is a source's, else its directory.
# Usage: _validate_dir <dir>
_validate_dir() {
  local dir meta id layer line tag desc min have err
  dir=$(anfs_canon "${1/#\~/$HOME}") meta="$dir/package.yml"
  if ppm_pkg_id_reply "$dir"; then id="$REPLY"; else id="$dir"; fi
  if ! err=$(yq '.' "$meta" 2>&1 >/dev/null); then
    layer=""
    _validate_row package.yml fail "does not parse: ${err%%$'\n'*}"
    return 0
  fi
  layer=$(yq -r '(.meta.layer // "") | tostring' "$meta" 2>/dev/null || true)
  if [[ -z "$(yq -r '.version // ""' "$meta" 2>/dev/null)" ]]; then
    _validate_row package.yml fail "no version:"
  else
    _validate_row package.yml ok "parses, version $(yq -r '.version' "$meta")"
  fi
  # MUST: one string (one line) under 80; SHOULD: quoted (a ': ' in it then cannot break the file)
  line=$(grep -m1 -E '^description:' "$meta" 2>/dev/null || true)
  tag=$(yq -r '.description | tag' "$meta" 2>/dev/null || true)
  desc=$(yq -r '.description // ""' "$meta" 2>/dev/null || true)
  if [[ -z "$line" || -z "$desc" ]]; then
    _validate_row description fail "package.yml has no description:"
  elif [[ "$tag" != '!!str' || "$desc" == *$'\n'* ]]; then
    _validate_row description fail "not one line of text (${tag:-?})"
  elif (( ${#desc} >= 80 )); then
    _validate_row description fail "${#desc} characters (under 80)"
  elif [[ ! "$line" =~ ^description:[[:space:]]*[\"\'] ]]; then
    _validate_row description warn "${#desc} characters; not quoted (SHOULD)"
  else
    _validate_row description ok "quoted, ${#desc} characters"
  fi
  min=$(yq -r '.meta.anfs.min // ""' "$meta" 2>/dev/null || true)
  [[ -n "$min" && "$min" != null ]] || return 0
  REPLY=""
  [[ "$dir" != */packages/* ]] || anfs_installed_version "${dir%/packages/*}/distro"
  [[ -n "$REPLY" || -z "${ANFS_CORE_DIR:-}" ]] || anfs_installed_version "$ANFS_CORE_DIR/distro"
  [[ -n "$REPLY" ]] || anfs_installed_version
  have="$REPLY"
  if [[ -z "$have" ]]; then
    _validate_row anfs.min skip "min $min; the anfs it is developed against is not known"
  elif [[ "$(anfs_version_cmp "$have" "$min")" == -1 ]]; then
    _validate_row anfs.min warn "min $min is above anfs $have, the one it is developed against: ppm install refuses it there"
  else
    _validate_row anfs.min ok "min $min, at or below anfs $have"
  fi
}

# A row of _validate_dir's: <check> <status> <detail> (its id and layer, its out and bad)
_validate_row() {
  [[ "$2" != fail ]] || bad=$((bad + 1))
  out+="$(anfs_row "$id" "$1" "$2" "${layer:--}" "$3")"$'\n'
}

cmd_validate() {
  local q dir f layer deps d dq dl status why warn n=0 bad=0 org a out=""
  local -a ids=() files=() want=() dirs=()
  local -A L=() DEPS=() HAS=() FIRST=() OLD=()
  for a in "$@"; do
    if ppm_dir_arg "$a"; then dirs+=("$a"); else want+=("$a"); fi
  done
  _ppm_repos_loaded
  for a in ${dirs[@]+"${dirs[@]}"}; do _validate_dir "$a"; done
  # only directories: their rows alone (none named: every package of every source)
  if (( ${#dirs[@]} && ! ${#want[@]} )); then
    printf '%s' "$out" | anfs_table
    (( bad == 0 )) || return 1
    return 0
  fi
  collect_packages
  for q in ${PACKAGES[@]+"${PACKAGES[@]}"}; do
    ppm_pkg_dir_reply "$q" || continue
    [[ -f "$REPLY/package.yml" ]] || continue
    ids+=("$q") files+=("$REPLY/package.yml")
    HAS[$q]=1
    # a bare name's first organisation, in priority order
    [[ -n "${FIRST[${q#*/}]:-}" ]] || FIRST[${q#*/}]="$q"
  done
  # every package's layer and depends in one yq (its file, then the fields)
  local -A byfile=()
  for n in "${!ids[@]}"; do byfile[${files[$n]}]="${ids[$n]}"; done
  while IFS=$'\t' read -r f layer deps; do
    q="${byfile[$f]:-}"
    [[ -n "$q" ]] || continue
    layer="${layer#=}"
    [[ -z "$layer" || -z "${PPM_LAYER_RENAMED[$layer]:-}" ]] || { OLD[$q]="$layer"; layer="${PPM_LAYER_RENAMED[$layer]}"; }
    L[$q]="$layer" DEPS[$q]="${deps#=}"
  done < <(_yq_metas 'filename + "\t=" + ((.meta.layer // "") | tostring) + "\t=" + ([.depends // []] | flatten | join(" "))' \
    ${files[@]+"${files[@]}"})

  for q in ${ids[@]+"${ids[@]}"}; do
      if (( ${#want[@]} )); then
        local hit=false w
        for w in "${want[@]}"; do [[ "$q" == "$w" || "${q#*/}" == "$w" || "$w" == "${q%%/*}/" ]] && hit=true; done
        $hit || continue
      fi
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
          if [[ "$d" == */* ]]; then dq="$d"; [[ -n "${HAS[$dq]:-}" ]] || dq=""
          elif [[ -n "${HAS[$org/$d]:-}" ]]; then dq="$org/$d"
          else dq="${FIRST[$d]:-}"
          fi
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
      fi
      [[ "$status" != fail ]] || bad=$((bad + 1))
      out+="$(anfs_row "$q" layer "$status" "${layer:--}" "${why:--}")"$'\n'
  done
  printf '%s' "$out" | anfs_table
  (( bad == 0 )) || return 1
}
