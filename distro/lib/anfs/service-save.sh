#!/usr/bin/env bash
# anfs: `anfs service down --save` and `anfs service up --saved` (anfs-r161v): everything anfs runs
# here brought down for an upgrade, and exactly what ran brought back after it, each package's own
# state with it (an agent's sessions, dispatch's pause).
#
# THE ORDER (anfs_service_order): a service goes down before the services of the packages its
# package depends on (ppm show's dependencies, followed through), and before the services its
# package names in meta: {service: {after: [<service>...]}} (ordering only, as systemd's After=:
# only when that service is here); up is the reverse. Ties by name. A cycle: the rest by name.
#
# A PACKAGE'S HOOK is its declaration (package.yml meta: save; core names no package, anfs-k61py),
# read through ppm (`ppm list --meta save --json`), as anfs migrate's steps are (migrate.sh):
#
#   meta:
#     save: {order: 20, run: [agm, __save]}
#
# order its place (down: save in order, before any service goes down; up: restore in reverse,
# after every service is up); run its argv, the first word a tool on PATH or a path from ~/. It is
# called `<run> save|restore --json -n|-y` (log.sh's anfs_changes_from: its rows nested under the
# package), stdin /dev/null, with _ANFS_SERVICE_STATE a file: save writes the package's state
# there (one JSON value; under -n what it would save), restore finds it there. Exit 0 done, 75
# refused (nothing changed: the down stops before any service, the hooks saved before it restored
# again), 1 failed.
#
# THE SAVED FILE (anfs_service_saved_file): the paths register's tool state for anfs,
# services/saved.json: {saved_at, services: [{service, package, kind, status}] in the order they
# went down, packages: [{package, order, state}]}. Written before the first service goes down; a
# second down --save is refused while it is there (73). up --saved brings its services up, then
# each package's state back, and takes each package's entry out once it is back (so a second up
# --saved never restores one twice); the file goes when everything came back, else it stays.
#
# _ANFS_SERVICE_HOOKS, _ANFS_SERVICE_AFTER and _ANFS_SERVICE_DEPS stand in for ppm (a test's): ppm
# list --meta save --json, ppm list --meta service --json and ppm show --json (every package's
# dependencies). Functions only, the bash floor. Needs paths.sh, log.sh, service.sh.
[[ -z "${_ANFS_SERVICE_SAVE_SH:-}" ]] || return 0
_ANFS_SERVICE_SAVE_SH=1

# The saved file, into REPLY
anfs_service_saved_file() {
  anfs_path_reply tool state tool=anfs || return 70
  REPLY="$REPLY/services/saved.json"
}

# ppm <args...> --json, its output; [] when there is none
_anfs_svs_ppm() {
  local out
  anfs_tool_bin ppm
  [[ -x "$REPLY" ]] || { echo '[]'; return 0; }
  out=$(ANFS_LOG=off ANFS_JSON= "$REPLY" "$@" --json </dev/null 2>/dev/null) || out=""
  [[ "$out" == *[![:space:]]* ]] || out='[]'
  printf '%s\n' "$out"
}

# A package's meta value (JSON or a string of it) as an object: jq's
_ANFS_SVS_VALUE='(.value | if type == "string" then (try fromjson catch .) else . end)'

# The declared hooks, in order, "<order> TAB <package> TAB <argv as JSON>" a line
anfs_service_hooks() {
  local json
  if [[ -n "${_ANFS_SERVICE_HOOKS+x}" ]]; then json="$_ANFS_SERVICE_HOOKS"; else json=$(_anfs_svs_ppm list --meta save); fi
  [[ "$json" == *[![:space:]]* && "$json" != "[]" ]] || return 0
  printf '%s' "$json" | jq -r ".[] | select(.status == null or .status == \"installed\" or .status == \"outdated\")
    | $_ANFS_SVS_VALUE as \$v
    | select((\$v | type) == \"object\" and ((\$v.run // []) | length) > 0)
    | [((\$v.order // 50) | tostring), .package, (\$v.run | tojson)] | @tsv" 2>/dev/null | sort -n -k1,1 -s
}

# A hook's argv (JSON) into the array _ANFS_SVS_ARGV: ~/ the home's, else the package root's
# (anfs_home_path); 1 when its first word is no executable here
_anfs_svs_argv() {
  local w
  _ANFS_SVS_ARGV=()
  while IFS= read -r w; do
    if [[ "$w" == "~/"* ]]; then anfs_home_path "${w#\~/}" || true; w="$REPLY"; fi
    _ANFS_SVS_ARGV+=("$w")
  done < <(printf '%s' "$1" | jq -r '.[]')
  (( ${#_ANFS_SVS_ARGV[@]} )) || return 1
  w="${_ANFS_SVS_ARGV[0]}"
  if [[ "$w" == */* ]]; then [[ -x "$w" ]] || return 1
  else
    anfs_tool_bin "$w"
    if [[ -x "$REPLY" ]]; then _ANFS_SVS_ARGV[0]="$REPLY"; else command -v "$w" >/dev/null 2>&1 || return 1; fi
  fi
}

# Run package <pkg>'s hook (<argv as JSON>) for <phase> (save|restore), its state in <file>, its
# rows nested under a row of its own; its exit
anfs_service_hook_run() {
  local pkg="$1" argv="$2" phase="$3" file="$4" rc=0 tool
  if ! _anfs_svs_argv "$argv"; then
    anfs_change "$pkg" run failed "its $phase hook is not here ($(printf '%s' "$argv" | jq -r 'join(" ")'))" kind=package
    return 1
  fi
  tool="${_ANFS_SVS_ARGV[0]##*/}"
  anfs_change "$pkg" run - "$phase its state ($tool)" kind=package
  export _ANFS_SERVICE_STATE="$file"
  anfs_changes_from "$tool" "$pkg" -- "${_ANFS_SVS_ARGV[@]}" "$phase" || rc=$?
  unset _ANFS_SERVICE_STATE
  return "$rc"
}

# Package <pkg>'s dependencies as <org>/<name> words (a bare name is <pkg>'s organisation's),
# from the JSON of ppm show
_anfs_svs_deps_of() {
  local pkg="$1" json="$2"
  P="$pkg" jq -r '.[] | select(.package == env.P) | (.dependencies // [])[]
    | if test("/") then . else ((env.P | sub("/.*"; "")) + "/" + .) end' <<< "$json" 2>/dev/null | tr '\n' ' '
}

# The services <name...> in the order they go down, one a line. Needs anfs_service_units.
anfs_service_order() {
  local n m p d json after id file by desc kind level new
  local -A pkg=() deps=() shown=() reach=() before=() indeg=() later=()
  local -a frontier=() names=("$@") ready=() out=()
  (( $# )) || return 0
  for n in "${names[@]}"; do
    IFS=$'\t' read -r id file by desc kind <<< "${ANFS_SVC_OF[$n]:-}"
    pkg[$n]="$by"
    [[ -z "$by" || -n "${shown[$by]:-}" ]] || { frontier+=("$by"); shown[$by]=1; }
  done
  # every package's dependencies, followed through (a level of ppm show at a time)
  if [[ -n "${_ANFS_SERVICE_DEPS+x}" ]]; then json="$_ANFS_SERVICE_DEPS"; fi
  for level in 1 2 3 4 5 6 7 8; do
    (( ${#frontier[@]} )) || break
    [[ -n "${_ANFS_SERVICE_DEPS+x}" ]] || json=$(_anfs_svs_ppm show "${frontier[@]}")
    new=()
    for p in "${frontier[@]}"; do
      deps[$p]=$(_anfs_svs_deps_of "$p" "$json")
      for d in ${deps[$p]}; do
        [[ -n "${shown[$d]:-}" ]] || { shown[$d]=1; new+=("$d"); }
      done
    done
    frontier=("${new[@]}")
  done
  # what each service's package reaches through its dependencies: a word list
  for n in "${names[@]}"; do
    p="${pkg[$n]}"
    [[ -n "$p" && -z "${reach[$p]+x}" ]] || continue
    local -a todo=($p) seen=()
    local -A got=()
    while (( ${#todo[@]} )); do
      d="${todo[0]}"; todo=("${todo[@]:1}")
      for m in ${deps[$d]:-}; do
        [[ -z "${got[$m]:-}" ]] || continue
        got[$m]=1; seen+=("$m"); todo+=("$m")
      done
    done
    reach[$p]=" ${seen[*]} "
    unset got
  done
  # the declared after: a package's services go down before the services it names
  if [[ -n "${_ANFS_SERVICE_AFTER+x}" ]]; then after="$_ANFS_SERVICE_AFTER"; else after=$(_anfs_svs_ppm list --meta service); fi
  while IFS=$'\t' read -r p d; do
    [[ -n "$p" ]] || continue
    later[$p]+=" $d"
  done < <(jq -r ".[] | $_ANFS_SVS_VALUE as \$v | select((\$v | type) == \"object\")
    | .package as \$p | (\$v.after // [])[] | [\$p, .] | @tsv" <<< "${after:-[]}" 2>/dev/null)
  # n before m: m's package is one n's reaches, or n's package names m in after
  for n in "${names[@]}"; do indeg[$n]=0; before[$n]=""; done
  for n in "${names[@]}"; do
    for m in "${names[@]}"; do
      [[ "$n" != "$m" ]] || continue
      if { [[ -n "${pkg[$m]}" && "${pkg[$m]}" != "${pkg[$n]}" && "${reach[${pkg[$n]}]:-}" == *" ${pkg[$m]} "* ]]; } ||
        [[ " ${later[${pkg[$n]}]:-} " == *" $m "* ]]; then
        before[$n]+=" $m"; indeg[$m]=$(( ${indeg[$m]} + 1 ))
      fi
    done
  done
  # Kahn's, ready ones by name
  local -A done_=()
  while (( ${#out[@]} < ${#names[@]} )); do
    ready=()
    for n in "${names[@]}"; do
      [[ -z "${done_[$n]:-}" && "${indeg[$n]}" -eq 0 ]] && ready+=("$n")
    done
    if (( ! ${#ready[@]} )); then
      # a cycle: the rest by name
      for n in "${names[@]}"; do [[ -n "${done_[$n]:-}" ]] || ready+=("$n"); done
      mapfile -t ready < <(printf '%s\n' "${ready[@]}" | sort)
      out+=("${ready[@]}")
      break
    fi
    mapfile -t ready < <(printf '%s\n' "${ready[@]}" | sort)
    n="${ready[0]}"
    done_[$n]=1; out+=("$n")
    for m in ${before[$n]}; do indeg[$m]=$(( ${indeg[$m]} - 1 )); done
  done
  printf '%s\n' "${out[@]}"
}

# Wait at most ANFS_SERVICE_UP_WAIT seconds (30) for service <spec> to be up (running; a timer:
# waiting): its state in REPLY, its pid in _ANFS_SVC_PID; 1 when it is not up by then
anfs_service_wait_up() {
  local deadline=$((SECONDS + ${ANFS_SERVICE_UP_WAIT:-30}))
  while :; do
    anfs_service_now "$1"
    [[ "$REPLY" != running && "$REPLY" != waiting ]] || return 0
    (( SECONDS < deadline )) || return 1
    sleep 0.5
  done
}
