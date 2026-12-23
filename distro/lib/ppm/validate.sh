#!/usr/bin/env bash
# ppm validate: each package's layer (package.yml meta: {layer: ...}) against what it depends on
# (anfs-k61py, task 2). Repos do not move: the layer is a mark, the rule what it may depend on.
#
#   core              the libraries, ppm, stm: depends on core only (names nothing above it)
#   anfs              what agents need (dsm, wsm, anfsd, agm, psm, ...): core, common and anfs
#   common            on core only, for either way in (pcm, pmm, iso, mise, ...): core and common
#   anfs-extensions   on an anfs tool (the harnesses, agents): core, common, anfs and its own
#   fleet             the fleet tool: core, common and fleet
#   fleet-extensions  on the fleet tool (tsm, a secrets manager): core, common, fleet, its own
#   person            a person's own config, over anything: no rule
#
# A package of anfs's own with no layer, or any with one not above, fails (another organisation's
# with none warns: its packages are not marked yet, and nothing checks them); a dependency on a layer its own may not use
# fails; a dependency no source has, or one with no layer, warns; an extensions package that
# depends on nothing of its own layer's tool warns (by the rule it is common). Functions only.

PPM_LAYERS="core anfs common anfs-extensions fleet fleet-extensions person"
declare -gA PPM_LAYER_MAY=(
  [core]="core"
  [anfs]="core common anfs"
  [common]="core common"
  [anfs-extensions]="core common anfs anfs-extensions"
  [fleet]="core common fleet"
  [fleet-extensions]="core common fleet fleet-extensions"
  [person]="*"
)

cmd_validate() {
  local q dir f layer deps d dq dl status why warn n=0 bad=0 org
  local -a ids=() files=() want=("$@")
  local -A L=() DEPS=() HAS=() FIRST=()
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
    L[$q]="${layer#=}" DEPS[$q]="${deps#=}"
  done < <(_yq_metas 'filename + "\t=" + ((.meta.layer // "") | tostring) + "\t=" + ([.depends // []] | flatten | join(" "))' \
    ${files[@]+"${files[@]}"})

  local out=""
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
          case "$layer:$dl" in anfs-extensions:anfs|anfs-extensions:anfs-extensions|fleet-extensions:fleet|fleet-extensions:fleet-extensions) own=true ;; esac
          [[ "${PPM_LAYER_MAY[$layer]}" == "*" || " ${PPM_LAYER_MAY[$layer]} " == *" $dl "* ]] ||
            why+="${why:+; }depends on $dq ($dl): $layer may depend on ${PPM_LAYER_MAY[$layer]// /, } only"
        done
        if [[ -n "$why" ]]; then status=fail
        else
          case "$layer" in
            anfs-extensions|fleet-extensions)
              $own || warn+="${warn:+; }depends on no ${layer%-extensions} package: by the rule it is common" ;;
          esac
          [[ -z "$warn" ]] || { status=warn why="$warn"; }
        fi
      fi
      [[ "$status" != fail ]] || bad=$((bad + 1))
      out+="$(anfs_row "$q" "$status" "${layer:--}" "${why:--}")"$'\n'
  done
  printf '%s' "$out" | anfs_table
  (( bad == 0 )) || return 1
}
