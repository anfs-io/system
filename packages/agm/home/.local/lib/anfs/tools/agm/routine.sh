#!/usr/bin/env bash
# agm routine: the routines (beret, 1z8u88k7lm, Decided 27, 28, 30; swallow anfs-9h15d Q2-Q6).
# A routine is a catalog definition, routines/<name>/routine.yml in a source, addressed
# <org>/<name> (the kinds register's routines, agm's: packages/agm/package.yml), one copy, never
# linked or copied: its triggers (on: schedule, event, manual) and its steps (run:, skill:,
# approval:), its grammar packages/agm/routine.schema.yml. A space runs one by naming it in its
# space.yml agm.routines, with what it changes there (schedule, audience, inputs).
#
#   routine list [--space S|-a] [--tag T]   ROUTINE SPACE ON LAST NEXT: the installed spaces'
#                              entries (the space's alone with --space); -a adds the catalog's
#                              routines no space names (SPACE -)
#   routine show <name> [--space S]          its definition merged with the space's changes, its
#                              last runs
#   routine validate [<address>|<dir>...]    the validate family's rows (cli_validate_routine)
#   routine run <name> [--space S] [--input k=v]... [--resume RUN] [-n]
#                              one run, steps in order, recorded by agm
#   routine dispatch [-a]      what anfsd's clock runs (package.yml meta.schedule, anfs-qn379):
#                              each routine due (its schedule, or an event since the last look),
#                              claimed on the space's home host, routine.dispatched logged, run
#   routine migrate -n         the spaces' rsm: and cxm: blocks as agm.routines entries
#   __routine_skills <space>   the skills the space's routines run (wsm's, for their schemas)
#
# A run's record is agm's state: $ANFS_AGM_STATE_HOME/routines/runs/<run id>/run.json ({id,
# routine, address, space, status, reason, started, ended, inputs, steps: [{id, kind, status,
# exit, started, ended, output, record: {id, path}}], record}) and steps/<id>.out, the step's
# output; routines/last/<space>/<name> the last run's start (epoch) and id; routines/events.cursor
# the event log's positions (anfs event ls --cursor). A status: running, completed, failed, held
# (a skill step while dispatch is not running: nothing started), waiting (an approval step).
#
# The skill step is the agent step: agm's setting ANFS_AGM_SKILL_COMMAND, a shell command line run
# with sh -c in the space's directory, the prompt on stdin, its stdout the step's output. agm names
# no harness: a harness package sets it. Never while dispatch is paused (the bus's pause, as anfsd
# reads it: anything but running holds the run, and no bus holds it too). Sourced by agm after
# dispatch.sh (_ag_kv, _ag_pause_read) and message.sh.

# shellcheck source=/dev/null
declare -F anfs_schedule_due >/dev/null || source "$_ANFS_LIB_DIR/schedule.sh"

AR_MARKER=routine.yml
AR_KIND=routines
AR_LEASE=900
# a step's variable: ${name} or ${a.b} or ${steps.<id>.<what>}
AR_VAR_RE='\$\{([a-z][a-z0-9_]*(\.[a-z0-9][a-z0-9_-]*)*)\}'

cli_group routine "Routines: timed and triggered work a space runs"
cli_cmd "routine list" "The routines the installed spaces run: ROUTINE SPACE ON LAST NEXT

Each entry of an installed space's agm.routines (--space: that space's
alone): ROUTINE its address, ON what starts it (its schedule, the space's
over the routine's; event: a type; manual), LAST its last run here (when,
and how it ended), NEXT when its schedule falls due next. -a: also each
routine of the sources that no space names (SPACE -). --space, --tag: the
list's filters (a space's; those tagged)" \
  --opt "-a --all: Also the catalog's routines no space runs" \
  --example "agm routine ls" --example "agm routine ls -a --tag reports" --example "agm routine ls --space anfs/technical" \
  --table "ROUTINE:routine SPACE:space ON:on LAST:last NEXT:next :name :schedule :event :manual :last_status :last_run :audience :tags[] :description"
cli_cmd "routine show" "One routine: its definition, the space's changes over it, its last runs

NAME: its address, or its name (the space's entry of that name, else the
sources'). With a space (--space, ANFS_SPACE, the directory's), as that
space runs it: its schedule, audience and inputs the space's over the
routine's; and its last runs there" \
  --arg "routine" --space "space: As this space runs it" --detail text \
  --example "agm routine show weekly-summary --space anfs/technical"
cli_cmd "routine run" "Run a routine once in a space: its steps in order, recorded

Each step in order, in the space's directory: run: a command (its output a
file later steps read, \${steps.<id>.output}; a failure stops the run),
skill: the agent step (ANFS_AGM_SKILL_COMMAND: the prompt on stdin; never
while dispatch is not running: the run is held, nothing started), approval:
the person's go (the run waits; the coordinator is told; --resume RUN goes on
after it). A run's record: agm routine show. --input k=v gives an input (over
the space's and the routine's defaults). -n: the plan, nothing run. Exit 1
when a step failed" \
  --arg "routine" --space "space: The space it runs in (default: ANFS_SPACE, else the directory's)" \
  --opt "--input name=value...: An input's value (again for more)" \
  --opt "--resume run: Go on with a run held or waiting (its id, or its last 8)" \
  --opt "-n --dry-run: Print the plan: each step as it would run; run nothing" \
  --example "agm routine run weekly-summary -n" --example "agm routine run release-notes --input 'release=anfs 0.53.0'" --changes
cli_cmd "routine dispatch" "Run the routines that are due: what anfsd's clock runs

Each entry of the space's agm.routines (-a: every installed space's) whose
schedule is due since its last run, or whose on: event an event of the log
since the last look matches; claimed for its home host in agm's bucket on
the bus (routine.<space>.<name>: another host's claim not expired defers
it; no bus: this host runs all), routine.dispatched logged, then run (agm
routine run). anfsd runs agm routine dispatch -a every 5 minutes (agm's
meta.schedule). -n: what is due, nothing claimed or run" \
  --space "space: Only this space's (default: every one with -a)" \
  --opt "-a --all: Every installed space's" \
  --opt "-n --dry-run: Say what is due; claim and run nothing" \
  --example "agm routine dispatch -a -n" --changes
cli_cmd "routine migrate" "The spaces' rsm: and cxm: blocks, printed as agm.routines entries

Each installed space whose space.yml still has an rsm: block (its
reports: entries) or a cxm: block (its context:): the agm.routines
entries they become (a report's definition the routine anfs/<definition>,
its schedule and audience kept; the context, anfs/context). Writes
nothing: the person runs wsm section set for each (-n is the only form)" \
  --opt "-n --dry-run: Print the mapping (the only form: it writes nothing)" \
  --example "agm routine migrate -n" --changes
CLI_VALIDATE_HELP[routine]="Routines against their rules: those named, or every one

Each routine named (<org>/<name>, a name, or its directory: a path), or
every one of the sources: its routine.yml against routine.schema.yml, its
name its directory's, one kind of step each (run, skill or approval), ids
unique, a \${steps.x} an earlier step's, every skill: resolving (a source's
skill), every run: command on PATH. --staged, --at: as git holds them."
CLI_VALIDATE_ARG[routine]="[routine...]"
CLI_VALIDATE_EXAMPLES[routine]="agm routine validate
agm routine validate anfs/weekly-summary --json"

# --- the definitions ----------------------------------------------------------------------------

_ar_catalog() {
  [[ -z "${_AR_CATALOG:-}" ]] || return 0
  anfs_sources "$AR_KIND"
  _AR_CATALOG=1
}

# Routine <spec> (a name or <org>/<name>) of the sources into AR_ADDR (<org>/<name>), AR_DIR and
# AR_FILE; 1 when none has it
_ar_find() {
  local m line
  AR_ADDR="" AR_DIR="" AR_FILE=""
  [[ "$1" =~ ^([a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$ ]] || return 1
  _ar_catalog
  m=$(_ANFS_RESOLVE_MARKER="$AR_MARKER" _ANFS_NAME_NEST=false anfs_find "$AR_KIND" "$1" 2>/dev/null) || return 1
  [[ -n "$m" ]] || return 1
  line="${m%%$'\n'*}"
  AR_DIR=$(cut -f3 <<< "$line")
  AR_ADDR="$(cut -f2 <<< "$line")/${1##*/}"
  AR_FILE="$AR_DIR/$AR_MARKER"
  [[ -f "$AR_FILE" ]]
}

# Every routine of the sources, a line each: <org>/<name> TAB <dir>
_ar_all() {
  local id
  _ar_catalog
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    _ar_find "$id" && printf '%s\t%s\n' "$AR_ADDR" "$AR_DIR"
  done < <(_ANFS_RESOLVE_MARKER="$AR_MARKER" anfs_list "$AR_KIND" 2>/dev/null | LC_ALL=C sort -u)
}

# A routine.yml as JSON on stdout; 1 when it is not YAML
_ar_json() { yq -o=json -I=0 '. // {}' "$1" 2>/dev/null; }

# --- the spaces ---------------------------------------------------------------------------------

# The installed spaces (wsm ls --json --space all: each one ok with its directory), once a process,
# into AR_SPACES: [{space, id, dir, routines: [the agm.routines entries], rsm, cxm, lease_host}]
_ar_spaces() {
  [[ -z "${AR_SPACES:-}" ]] || return 0
  local json
  json=$(ANFS_LOG=off wsm ls --json --space all </dev/null 2>/dev/null) || anfs_fail_next 69 "wsm ls" "the installed spaces cannot be listed (wsm ls --json failed)"
  AR_SPACES=$(jq -c '[.[]? | select(.dir != null and .status != "invalid" and .status != "not installed" and .status != "not in the source")
    | {space, id:(.id // ""), dir,
       routines:((.sections.agm // {}) | if type == "object" then (.routines // []) else [] end),
       rsm:(.sections.rsm // null), cxm:(.sections.cxm // null),
       lease_host:((.lease // {}) | if type == "object" then (.host // "") else "" end)}]' <<< "${json:-[]}") || AR_SPACES='[]'
}

# The space a command is for into AR_SPACE (its path), AR_SDIR, AR_SJSON: --space's, else
# ANFS_SPACE, else the installed space whose directory holds the current one. 1 when none
_ar_space() {
  local want="${1:-${CLI_OPT[space]:-${ANFS_SPACE:-}}}" pwd
  AR_SPACE="" AR_SDIR="" AR_SJSON=""
  _ar_spaces
  if [[ -n "$want" ]]; then
    AR_SJSON=$(jq -c --arg s "$want" 'map(select(.space == $s or .id == $s)) | first // empty' <<< "$AR_SPACES")
  else
    # both sides physical: a space's directory wsm gives may be reached through a link (a TMPDIR
    # under /var, a source's link), the current one's pwd -P never is
    local d real="{}"
    pwd=$(pwd -P)
    while IFS= read -r d; do
      [[ -n "$d" && -d "$d" ]] || continue
      real=$(jq -c --arg d "$d" --arg r "$(cd -P -- "$d" && pwd -P)" '. + {($d): $r}' <<< "$real")
    done < <(jq -r '.[].dir // empty' <<< "$AR_SPACES")
    AR_SJSON=$(jq -c --arg p "$pwd" --argjson real "$real" 'map(select(($real[.dir] // .dir) as $d | $p == $d or ($p | startswith($d + "/"))))
      | sort_by(.dir | length) | last // empty' <<< "$AR_SPACES")
  fi
  [[ -n "$AR_SJSON" ]] || return 1
  AR_SPACE=$(jq -r .space <<< "$AR_SJSON") AR_SDIR=$(jq -r .dir <<< "$AR_SJSON")
}

# The space's entry for routine <spec> (an address, or a name: its entry's name) into AR_ENTRY
# ({routine, ...}; "" none)
_ar_entry() {
  AR_ENTRY=$(jq -c --arg r "$1" '.routines | map(select(.routine == $r or (.routine | sub("^.*/"; "")) == $r)) | first // empty' <<< "${2:-$AR_SJSON}")
}

# The definition <json> with the space's entry over it (its schedule, audience, inputs), on stdout:
# the routine as the space runs it, its on.schedule the space's when it gives one
_ar_merged() {
  jq -c --argjson e "${2:-null}" '. as $d | if $e == null then . else
    (if ($e.schedule // null) != null then .on = ((.on // {}) + {schedule:$e.schedule}) else . end)
    | (if ($e.audience // null) != null then .audience = $e.audience else . end)
    | .inputs = ((.inputs // {}) | with_entries(.value = ((.value // {}) + (if ($e.inputs // {})[.key] != null then {default:$e.inputs[.key]} else {} end))))
    | .space_inputs = ($e.inputs // {}) end' <<< "$1"
}

# A space path as a key's part: anfs/technical -> anfs.technical
_ar_key() { REPLY="${1//\//.}"; }

# --- the runs' records --------------------------------------------------------------------------

_ar_home() { REPLY="$ANFS_AGM_STATE_HOME/routines"; }

# The last run of <space> <name>: AR_LAST_T (its start, epoch; 0 never) and AR_LAST_ID
_ar_last() {
  local f
  _ar_home; f="$REPLY/last/$1/$2"
  AR_LAST_T=0 AR_LAST_ID=""
  [[ -f "$f" ]] || return 0
  { read -r AR_LAST_T AR_LAST_ID; } < "$f" || true
  [[ "$AR_LAST_T" =~ ^[0-9]+$ ]] || AR_LAST_T=0
}
_ar_last_write() {
  local d
  _ar_home; d="$REPLY/last/$1"
  mkdir -p -- "$d" && printf '%s %s\n' "$3" "$4" > "$d/$2.tmp" && mv -f -- "$d/$2.tmp" "$d/$2"
}

# The run <id> (in full, or its last 8) into AR_RUN_DIR and AR_RUN (run.json); 1 when none
_ar_run_find() {
  local d m=()
  _ar_home
  AR_RUN_DIR="" AR_RUN=""
  shopt -s nullglob
  for d in "$REPLY"/runs/*"$1"/; do m+=("${d%/}"); done
  shopt -u nullglob
  (( ${#m[@]} == 1 )) || return 1
  AR_RUN_DIR="${m[0]}"
  AR_RUN=$(cat "$AR_RUN_DIR/run.json" 2>/dev/null) || return 1
}

_ar_run_save() {
  printf '%s\n' "$AR_RUN" > "$AR_RUN_DIR/run.json.tmp" && mv -f -- "$AR_RUN_DIR/run.json.tmp" "$AR_RUN_DIR/run.json"
}

# Set <jq assignment> on the run, with its args (--arg k v ...), and save it
_ar_run_set() {
  local expr="$1"; shift
  AR_RUN=$(jq -c "$@" "$expr" <<< "$AR_RUN")
  _ar_run_save
}

_ar_utc() { TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "${1:--1}"; }
_ar_now() { REPLY="${_AGM_NOW:-$EPOCHSECONDS}"; }

# The runs of <space> <address> ("": any), newest first, at most <n>: their run.json, a line each
_ar_runs_of() {
  local f
  local -a files=()
  _ar_home
  shopt -s nullglob
  files=("$REPLY"/runs/*/run.json)
  shopt -u nullglob
  (( ${#files[@]} )) || return 0
  jq -c --arg s "$1" --arg a "$2" 'select(($s == "" or .space == $s) and ($a == "" or .address == $a))' "${files[@]}" |
    jq -cs --argjson n "${3:-5}" 'sort_by(.started) | reverse | .[0:$n][]'
}

# --- list and show ------------------------------------------------------------------------------

# When <schedule> falls due next after <now>, the last run at <last>, into REPLY (epoch; "" none)
_ar_next() {
  local s="$1" now="$2" last="$3"
  REPLY=""
  case "$s" in
    ""|none) return 0 ;;
    "every "*)
      anfs_schedule_due_at "$s" "$now" "$last" || return 0
      (( REPLY > 0 )) || REPLY="$now" ;;
    daily*) anfs_schedule_due_at "$s" "$now" 0 || return 0; REPLY=$(( REPLY + 86400 )) ;;
    weekly*) anfs_schedule_due_at "$s" "$now" 0 || return 0; REPLY=$(( REPLY + 7 * 86400 )) ;;
  esac
}

_ar_when() { [[ -n "$1" && "$1" != 0 ]] || { REPLY=-; return 0; }; printf -v REPLY '%(%Y-%m-%d %H:%M)T' "$1"; }

# One list row: <space> <address> <merged json>
_ar_row() {
  local space="$1" addr="$2" j="$3" sched ev man on last next st="" run=""
  sched=$(jq -r '.on.schedule // ""' <<< "$j")
  ev=$(jq -r '.on.event // "" | if type == "object" then (.type // "*") else . end' <<< "$j")
  man=$(jq -r '(.on.manual // false) | tostring' <<< "$j")
  on="$sched"
  [[ -z "$ev" ]] || on+="${on:+, }event: $ev"
  [[ -n "$on" && "$on" != none ]] || on=manual
  _ar_now; local now="$REPLY"
  if [[ "$space" != - ]]; then
    _ar_last "$space" "${addr##*/}"
    if [[ -n "$AR_LAST_ID" ]] && _ar_run_find "$AR_LAST_ID"; then st=$(jq -r .status <<< "$AR_RUN") run="$AR_LAST_ID"; fi
    _ar_when "$AR_LAST_T"; last="$REPLY${st:+ $st}"
    _ar_next "$sched" "$now" "$AR_LAST_T"; _ar_when "$REPLY"; next="$REPLY"
  else
    last=- next=-
  fi
  # shellcheck disable=SC2046
  anfs_row "$addr" "$space" "$on" "$last" "$next" "${addr##*/}" "$sched" "$ev" "$man" "$st" "$run" \
    "$(jq -r '.audience // "owner"' <<< "$j")" "$(jq -r '(.tags // []) | join(" ")' <<< "$j")" "$(jq -r '.description // ""' <<< "$j")"
}

cmd_routine_list() {
  local sp entry addr j named=" "
  anfs_require yq; anfs_require jq
  _ar_spaces
  local spaces="$AR_SPACES"
  {
    while IFS=$'\t' read -r sp entry; do
      [[ -n "$sp" ]] || continue
      addr=$(jq -r .routine <<< "$entry")
      named+="$addr "
      if _ar_find "$addr" && j=$(_ar_json "$AR_FILE"); then j=$(_ar_merged "$j" "$entry")
      else j='{"description":"not in any source (agm routine validate)"}'
      fi
      _ar_row "$sp" "$addr" "$j"
    done < <(jq -r '.[] | .space as $s | .routines[]? | [$s, tojson] | @tsv' <<< "$spaces")
    if ${CLI_OPT[all]:-false}; then
      while IFS=$'\t' read -r addr _; do
        [[ -n "$addr" && "$named" != *" $addr "* ]] || continue
        _ar_find "$addr" && j=$(_ar_json "$AR_FILE") || continue
        _ar_row - "$addr" "$j"
      done < <(_ar_all)
    fi
  } | anfs_table
}

complete_routine() { _ar_catalog 2>/dev/null; anfs_complete_kind "$AR_KIND" "$AR_MARKER" 2>/dev/null || true; }

cmd_routine_show() {
  local spec="$1" j entry="" runs
  anfs_require yq; anfs_require jq
  AR_SJSON=""
  _ar_space || true
  if [[ -n "$AR_SJSON" ]]; then _ar_entry "$spec"; entry="$AR_ENTRY"; fi
  [[ -z "$entry" ]] || spec=$(jq -r .routine <<< "$entry")
  _ar_find "$spec" || anfs_fail_next 1 "agm routine list -a" "$spec: no source has the routine"
  j=$(_ar_json "$AR_FILE") || anfs_fail_next 1 "agm routine validate $AR_ADDR" "$(anfs_display "$AR_FILE"): not YAML"
  j=$(_ar_merged "$j" "${entry:-null}")
  runs=$(_ar_runs_of "${entry:+$AR_SPACE}" "$AR_ADDR" 5 | jq -cs 'map({id, space, status, reason, started, ended, record})')
  if anfs_json_on; then
    jq -c --arg a "$AR_ADDR" --arg f "$AR_FILE" --arg s "${entry:+$AR_SPACE}" --argjson r "$runs" '
      ($s | if length > 0 then . else null end) as $in
      | {routine:$a, space:$in, file:$f} + . + {runs:$r}' <<< "$j"
    return 0
  fi
  printf 'Routine: %s\n' "$AR_ADDR"
  [[ -z "$entry" ]] || printf 'Space: %s\n' "$AR_SPACE"
  jq -r '"Description: \(.description // "")",
    "On: \([(.on.schedule // empty), (if .on.event then "event: \(.on.event | if type == "object" then tojson else . end)" else empty end), (if .on.manual then "manual" else empty end)] | join(", ") | if . == "" then "manual" else . end)",
    "Audience: \(.audience // "owner")",
    (if (.inputs // {}) | length > 0 then "Inputs:", (.inputs | to_entries[] | "  \(.key)\(if .value.required then " (required)" else "" end)\(if .value.default != null then ": \(.value.default)" else "" end)\(if .value.description then " - \(.value.description)" else "" end)") else empty end),
    (if .limits then "Limits: \(.limits | to_entries | map("\(.key) \(.value)") | join(", "))" else empty end),
    "Steps:", (.steps[] | "  \(.id): \(if .run then "run \(.run | join(" "))" elif .skill then "skill \(.skill)\(if .with then " " + (.with | to_entries | map("\(.key)=\(.value)") | join(" ")) else "" end)" elif .approval then "approval: \(.approval)" else "?" end)")' <<< "$j"
  printf 'Runs:'
  if [[ "$runs" == '[]' ]]; then printf ' none\n'; else
    printf '\n'; jq -r '.[] | "  \(.id[-8:]) \(.status)\(if .reason then " (" + .reason + ")" else "" end) \(.started)\(if .record.id then " record " + .record.id else "" end)"' <<< "$runs"
  fi
}

# --- validate -----------------------------------------------------------------------------------

# One routine's rows: <thing> <dir>
_ar_validate_one() {
  local thing="$1" dir="$2" f="$2/$AR_MARKER" schema rc=0 i st j name bad=0 ids=" " id kind w v ref k
  _ar_schema_file; schema="$REPLY"
  if [[ ! -f "$f" ]]; then anfs_finding "$thing" routine fail "no $AR_MARKER: a routine is routines/<name>/$AR_MARKER"; return 0; fi
  declare -F anfs_schema_check >/dev/null || source "$_ANFS_LIB_DIR/schema.sh"
  anfs_schema_check "$schema" "$f" . routine.yml || rc=$?
  for i in "${!ANFS_SCHEMA_F_PATH[@]}"; do
    st=fail; [[ "${ANFS_SCHEMA_F_LEVEL[$i]}" != warning ]] || st=warn
    [[ "$st" != fail ]] || bad=1
    anfs_finding "$thing" routine.yml "$st" "${ANFS_SCHEMA_F_PATH[$i]}: ${ANFS_SCHEMA_F_MSG[$i]}" file="$f"
  done
  (( rc == 0 && bad == 0 )) || return 0
  j=$(_ar_json "$f") || { anfs_finding "$thing" routine.yml fail "not YAML" file="$f"; return 0; }
  name=$(jq -r '.name // ""' <<< "$j")
  if [[ "$name" != "${dir##*/}" ]]; then anfs_finding "$thing" name fail "name: $name is not its directory's (${dir##*/})" file="$f" field=name; bad=1; fi
  # on.event: a type glob, or a map of type, subject, space and data
  if ! jq -e '(.on.event // null) | . == null or (type == "string" and test("^[a-z0-9*][a-z0-9.*_-]*$")) or
      (type == "object" and (keys - ["type","subject","space","data"] | length == 0) and ((.type // "*") | test("^[a-z0-9*][a-z0-9.*_-]*$"))
       and ((.data // {}) | type == "object" and all(.[]; type == "string")))' <<< "$j" >/dev/null; then
    anfs_finding "$thing" on.event fail "on.event: a type glob (report.written, run.*) or {type, subject, space, data: {key: glob}}" file="$f" field=on.event; bad=1
  fi
  local n
  n=$(jq '.steps | length' <<< "$j")
  (( n > 0 )) || { anfs_finding "$thing" steps fail "no steps" file="$f" field=steps; bad=1; }
  while IFS=$'\t' read -r id kind w; do
    [[ -n "$id" ]] || continue
    if [[ "$ids" == *" $id "* ]]; then anfs_finding "$thing" steps fail "$id: a second step of that id" file="$f" field=steps; bad=1; fi
    case "$kind" in
      run|skill|approval) ;;
      *) anfs_finding "$thing" steps fail "$id: one of run:, skill: or approval: (it has ${kind:-none})" file="$f" field=steps; bad=1 ;;
    esac
    # its words' variables: inputs it declares, the routine's own, an earlier step's
    while IFS= read -r v; do
      [[ -n "$v" ]] || continue
      ref="${v#\$\{}" ref="${ref%\}}"
      case "$ref" in
        space|routine|run) ;;
        inputs.*) jq -e --arg k "${ref#inputs.}" '(.inputs // {}) | has($k)' <<< "$j" >/dev/null ||
          { anfs_finding "$thing" steps fail "$id: \${$ref}: no input ${ref#inputs.} (inputs:)" file="$f" field=steps; bad=1; } ;;
        steps.*.output|steps.*.id|steps.*.path)
          k="${ref#steps.}" k="${k%.*}"
          [[ "$ids" == *" $k "* ]] || { anfs_finding "$thing" steps fail "$id: \${$ref}: no earlier step $k" file="$f" field=steps; bad=1; } ;;
        *) anfs_finding "$thing" steps fail "$id: \${$ref}: not a step's variable (inputs.<name>, space, routine, run, steps.<id>.output|id|path)" file="$f" field=steps; bad=1 ;;
      esac
    done < <(jq -r --arg i "$id" '.steps[] | select(.id == $i) | [(.run // [])[], (.with // {} | .[]), (.approval // "")] | .[]' <<< "$j" | grep -oE "$AR_VAR_RE" || true)
    case "$kind" in
      run)
        if ! command -v "$w" >/dev/null 2>&1; then anfs_finding "$thing" steps fail "$id: run: $w is not on PATH" file="$f" field=steps; bad=1; fi ;;
      skill)
        declare -F anfs_skill_parse >/dev/null || source "$_ANFS_LIB_DIR/skill.sh"
        if ! anfs_skill_parse "$w" 2>/dev/null || [[ "$ANFS_SKILL_HOW" != link ]]; then
          anfs_finding "$thing" steps fail "$id: skill: $w is no source's skill (psm list --all)" file="$f" field=steps; bad=1
        fi ;;
    esac
    ids+="$id "
  done < <(jq -r '.steps[]? | [.id // "", ([(if has("run") then "run" else empty end), (if has("skill") then "skill" else empty end), (if has("approval") then "approval" else empty end)] | join("+")),
    (if has("run") then (.run[0] // "") elif has("skill") then .skill else "" end)] | @tsv' <<< "$j")
  (( bad )) || anfs_finding "$thing" routine ok "routine.yml as routine.schema.yml says; $n steps" file="$f"
}

# routine.schema.yml, beside agm's package.yml (AGM_HOME_DIR is the package's home/.local)
_ar_schema_file() { REPLY="${AGM_HOME_DIR%/home/.local}/routine.schema.yml"; }

cli_validate_routine() {
  local a dir
  if (( $# == 0 )); then
    local any=false
    while IFS=$'\t' read -r a dir; do
      [[ -n "$a" ]] || continue
      any=true
      _ar_validate_one "$a" "$dir"
    done < <(_ar_all)
    $any || anfs_finding routines routine skip "no source has a routine (anfs catalog list routine)"
    return 0
  fi
  for a in "$@"; do
    case "$a" in
      /*|.|./*|..|../*|"~"|"~"/*)
        dir="${a/#\~/$HOME}"
        [[ -d "$dir" ]] || dir="${dir%/*}"
        _ar_validate_one "$a" "$(cd -P -- "$dir" && pwd -P)" ;;
      *)
        if _ar_find "$a"; then _ar_validate_one "$AR_ADDR" "$AR_DIR"
        else anfs_finding "$a" routine fail "no source has the routine" fix="agm routine list -a"
        fi ;;
    esac
  done
}

# --- run ----------------------------------------------------------------------------------------

# <text> with its variables given (AR_VARS: name -> value) into REPLY; 1 and AR_SUBST_WHY when it
# names one that has none
declare -gA AR_VARS=()
_ar_subst() {
  local s="$1" out="" k
  AR_SUBST_WHY=""
  while [[ "$s" =~ $AR_VAR_RE ]]; do
    k="${BASH_REMATCH[1]}"
    out+="${s%%"${BASH_REMATCH[0]}"*}"
    s="${s#*"${BASH_REMATCH[0]}"}"
    if [[ -z "${AR_VARS[$k]+x}" ]]; then AR_SUBST_WHY="\${$k} has no value"; return 1; fi
    out+="${AR_VARS[$k]}"
  done
  REPLY="$out$s"
}

# The prompt of a skill step: <address> <inputs json>
_ar_prompt() {
  printf 'Run the skill %s in the space %s: the step %s of the routine %s (run %s).\n\n' "$1" "$AR_SPACE" "$3" "$AR_ADDR" "$AR_RUN_ID"
  printf 'Load the skill %s and follow it. You run headless: nobody answers questions; do what\n' "${1##*/}"
  printf 'the skill says and nothing else. Its inputs:\n\n'
  jq -r 'to_entries[] | "- \(.key): \(.value)"' <<< "$2"
  printf '\nWhen it writes a record, print the JSON dsm gives (--json) as your last line.\n'
}

# The dispatch gate of an agent step: 0 when dispatch is running; else 1, the reason in REPLY
_ar_gate() {
  REPLY=""
  if ! _ag_kv_here; then REPLY="no bus here: dispatch cannot be read, so no agent starts"; return 1; fi
  _ag_pause_read
  case "$AG_PAUSE" in
    running) return 0 ;;
    paused) _ag_pause_line; REPLY="dispatch is paused ($REPLY)" ;;
    none) REPLY="dispatch has no pause key (agm dispatch resume): no agent starts" ;;
    *) REPLY="dispatch cannot be read (${_AG_PAUSE_WHY:-$AG_PAUSE}): no agent starts" ;;
  esac
  return 1
}

# One step of the run, its index <i> of the routine <json>: 0 done, 1 failed, 2 held, 3 waiting
_ar_step() {
  local i="$1" j="$2" step id kind out err rc=0 a t0 t1 lim
  local -a argv=()
  step=$(jq -c --argjson i "$i" '.steps[$i]' <<< "$j")
  id=$(jq -r .id <<< "$step")
  kind=$(jq -r 'if has("run") then "run" elif has("skill") then "skill" else "approval" end' <<< "$step")
  out="$AR_RUN_DIR/steps/$id.out" err="$AR_RUN_DIR/steps/$id.err"
  mkdir -p -- "$AR_RUN_DIR/steps"
  _ar_now; t0="$REPLY"; _ar_utc "$t0"; local started="$REPLY"
  _ar_run_set '.steps += [{id:$id, kind:$k, status:"running", started:$s}]' --arg id "$id" --arg k "$kind" --arg s "$started"
  local status=completed why="" record=null
  # the time the run has left (limits.timeout)
  lim=""
  if [[ -n "$AR_DEADLINE" ]]; then lim=$(( AR_DEADLINE - t0 )); (( lim > 0 )) || lim=1; fi
  export ANFS_AGM_ROUTINE="$AR_ADDR" ANFS_AGM_ROUTINE_RUN="$AR_RUN_ID" ANFS_SPACE="$AR_SPACE" ANFS_AGM_ROUTINE_DIR="$AR_RUN_DIR" ANFS_AGM_ROUTINE_STEP="$id"
  case "$kind" in
    run)
      while IFS= read -r -d '' a; do
        if ! _ar_subst "$a"; then status=failed why="$AR_SUBST_WHY"; break; fi
        argv+=("$REPLY")
      done < <(jq -j '.run[] | tostring + "\u0000"' <<< "$step")
      if [[ "$status" != failed ]]; then
        if [[ -n "$lim" ]] && command -v timeout >/dev/null 2>&1; then
          (cd -- "$AR_SDIR" && exec timeout "$lim" "${argv[@]}") > "$out" 2> "$err" </dev/null || rc=$?
        else
          (cd -- "$AR_SDIR" && exec "${argv[@]}") > "$out" 2> "$err" </dev/null || rc=$?
        fi
        (( rc == 0 )) || { status=failed why="exit $rc${lim:+$([[ $rc -eq 124 ]] && echo ": the run's timeout")}"; [[ ! -s "$err" ]] || why+=": $(tail -n 1 "$err")"; }
      fi ;;
    skill)
      local addr with w k v
      addr=$(jq -r .skill <<< "$step")
      with='{}'
      while IFS=$'\t' read -r k v; do
        [[ -n "$k" ]] || continue
        if ! _ar_subst "$v"; then status=failed why="$AR_SUBST_WHY"; break; fi
        with=$(jq -c --arg k "$k" --arg v "$REPLY" '. + {($k): $v}' <<< "$with")
      done < <(jq -r '(.with // {}) | to_entries[] | [.key, (.value | tostring)] | @tsv' <<< "$step")
      if [[ "$status" != failed ]]; then
        if ! _ar_gate; then
          status=held why="$REPLY"
        elif [[ -z "${ANFS_AGM_SKILL_COMMAND:-}" ]]; then
          status=failed why="no skill command: ANFS_AGM_SKILL_COMMAND (agm config list) runs an agent step; a harness package sets it" rc=69
        else
          _ar_prompt "$addr" "$with" "$id" > "$AR_RUN_DIR/steps/$id.prompt"
          if [[ -n "$lim" ]] && command -v timeout >/dev/null 2>&1; then
            (cd -- "$AR_SDIR" && exec timeout "$lim" sh -c "$ANFS_AGM_SKILL_COMMAND") < "$AR_RUN_DIR/steps/$id.prompt" > "$out" 2> "$err" || rc=$?
          else
            (cd -- "$AR_SDIR" && exec sh -c "$ANFS_AGM_SKILL_COMMAND") < "$AR_RUN_DIR/steps/$id.prompt" > "$out" 2> "$err" || rc=$?
          fi
          if (( rc )); then status=failed why="the skill command exited $rc"; [[ ! -s "$err" ]] || why+=": $(tail -n 1 "$err")"
          else
            # its result: the last line, a JSON object naming the record it wrote (dsm document create
            # --json's {"result": {path, ...}}, or {id, path}); its id the record's front matter's,
            # else its file name's (<id>-<slug>.md)
            local last rp rid f
            last=$(grep -v '^[[:space:]]*$' "$out" | tail -n 1) || last=""
            if jq -e 'type == "object" and ((.path // .result.path // .id // .result.id // "") != "")' <<< "$last" >/dev/null 2>&1; then
              rp=$(jq -r '.path // .result.path // ""' <<< "$last") rid=$(jq -r '.id // .result.id // ""' <<< "$last")
              if [[ -z "$rid" && -n "$rp" ]]; then
                f="$rp"; [[ "$f" == /* ]] || f="$AR_SDIR/$f"
                [[ ! -f "$f" ]] || rid=$(yq --front-matter=extract -r '.id // ""' "$f" 2>/dev/null) || rid=""
                if [[ -z "$rid" ]]; then rid="${rp##*/}"; rid="${rid%.md}"; rid="${rid%%-*}"; fi
              fi
              record=$(jq -cn --arg i "$rid" --arg p "$rp" '{id:$i, path:$p}')
            fi
          fi
        fi
      fi ;;
    approval)
      local p
      if _ar_subst "$(jq -r .approval <<< "$step")"; then p="$REPLY"; else p="$(jq -r .approval <<< "$step")"; fi
      status=waiting why="$p"
      printf '%s\n' "$p" > "$out"
      # the space's coordinator told (a note): the person's go is agm routine run --resume
      "$AGM_HOME_DIR/bin/agm" message send --to "$AR_SPACE" --space "$AR_SPACE" \
        "The routine $AR_ADDR (run ${AR_RUN_ID: -8}) waits on the person's go: $p. Go on: agm routine run ${AR_ADDR##*/} --space $AR_SPACE --resume ${AR_RUN_ID: -8}" \
        >/dev/null 2>&1 </dev/null || anfs_warn "the coordinator of $AR_SPACE not told (agm message send failed)"
      ;;
  esac
  _ar_now; t1="$REPLY"; _ar_utc "$t1"
  _ar_run_set '.steps[-1] += {status:$st, ended:$e, exit:$x, output:$o} + (if $w != "" then {reason:$w} else {} end) + (if $r != null then {record:$r} else {} end)
    | (if $r != null then .record = $r else . end)' \
    --arg st "$status" --arg e "$REPLY" --argjson x "$rc" --arg o "$out" --arg w "$why" --argjson r "$record"
  AR_VARS["steps.$id.output"]="$out"
  if [[ "$record" != null ]]; then
    AR_VARS["steps.$id.id"]=$(jq -r .id <<< "$record") AR_VARS["steps.$id.path"]=$(jq -r .path <<< "$record")
  fi
  AR_STEP_WHY="$why"
  anfs_item "$id" "$status" "${why:-$kind}"
  case "$status" in completed) return 0 ;; failed) return 1 ;; held) return 2 ;; waiting) return 3 ;; esac
}

# A duration (30m, 2h, 90s) in seconds into REPLY; 1 when none
_ar_secs() {
  [[ "$1" =~ ^([0-9]+)([smh])$ ]] || return 1
  case "${BASH_REMATCH[2]}" in s) REPLY=$(( 10#${BASH_REMATCH[1]} )) ;; m) REPLY=$(( 10#${BASH_REMATCH[1]} * 60 )) ;; h) REPLY=$(( 10#${BASH_REMATCH[1]} * 3600 )) ;; esac
}

cmd_routine_run() {
  local spec="$1" j entry start=0 i n rc=0 kv k v dry=${CLI_OPT[dry-run]:-false} resume="${CLI_OPT[resume]:-}"
  anfs_require yq; anfs_require jq
  _ar_space || anfs_fail_next 1 "agm routine run $spec --space <space>" "${CLI_OPT[space]:-${ANFS_SPACE:-the current directory}}: no installed space (wsm ls)"
  _ar_entry "$spec"; entry="$AR_ENTRY"
  [[ -z "$entry" ]] || spec=$(jq -r .routine <<< "$entry")
  _ar_find "$spec" || anfs_fail_next 1 "agm routine list -a" "$spec: no source has the routine"
  j=$(_ar_json "$AR_FILE") || anfs_fail_next 1 "agm routine validate $AR_ADDR" "$(anfs_display "$AR_FILE"): not YAML"
  j=$(_ar_merged "$j" "${entry:-null}")
  AR_VARS=([space]="$AR_SPACE" [routine]="$AR_ADDR")
  local inputs
  if [[ -n "$resume" ]]; then
    _ar_run_find "$resume" || anfs_fail_next 1 "agm routine show ${AR_ADDR##*/}" "$resume: no run of that id (or the last 8 of one)"
    [[ "$(jq -r .address <<< "$AR_RUN")" == "$AR_ADDR" && "$(jq -r .space <<< "$AR_RUN")" == "$AR_SPACE" ]] ||
      anfs_fail 1 "$resume: a run of $(jq -r '.address + " in " + .space' <<< "$AR_RUN"), not of $AR_ADDR in $AR_SPACE"
    local was; was=$(jq -r .status <<< "$AR_RUN")
    [[ "$was" == held || "$was" == waiting ]] || anfs_fail 1 "$resume: $was: only a run held or waiting goes on"
    AR_RUN_ID=$(jq -r .id <<< "$AR_RUN")
    inputs=$(jq -c '.inputs // {}' <<< "$AR_RUN")
    # the steps done: their outputs and results again; a waiting approval is the person's go (done),
    # a held step is tried again
    while IFS=$'\t' read -r k v; do
      [[ -n "$k" ]] || continue
      AR_VARS["steps.$k.output"]="$v"
    done < <(jq -r '.steps[] | select(.status == "completed" or .status == "waiting") | [.id, (.output // "")] | @tsv' <<< "$AR_RUN")
    while IFS=$'\t' read -r k v w; do
      [[ -n "$k" ]] || continue
      AR_VARS["steps.$k.id"]="$v" AR_VARS["steps.$k.path"]="$w"
    done < <(jq -r '.steps[] | select(.record != null) | [.id, .record.id, (.record.path // "")] | @tsv' <<< "$AR_RUN")
    if [[ "$was" == waiting ]]; then
      _ar_run_set '.steps[-1].status = "completed" | .steps[-1].approved = {by:$b, at:$t} | .status = "running" | del(.reason)' \
        --arg b "${ANFS_ACTOR:-shell:${USER:-$(id -un)}}" --arg t "$(TZ=UTC date +%Y-%m-%dT%H:%M:%SZ)"
      start=$(jq '.steps | length' <<< "$AR_RUN")
    else
      _ar_run_set '.steps = .steps[0:-1] | .status = "running" | del(.reason)'
      start=$(jq '.steps | length' <<< "$AR_RUN")
    fi
  else
    inputs=$(jq -c '(.inputs // {}) | with_entries(.value = (.value.default // null)) | with_entries(select(.value != null))' <<< "$j")
    while IFS= read -r kv; do
      [[ -n "$kv" ]] || continue
      [[ "$kv" == *=* ]] || cli_usage_err "--input takes k=v, not '$kv'"
      k="${kv%%=*}" v="${kv#*=}"
      jq -e --arg k "$k" '(.inputs // {}) | has($k)' <<< "$j" >/dev/null || cli_usage_err "--input $k: $AR_ADDR has no input $k (agm routine show ${AR_ADDR##*/})"
      inputs=$(jq -c --arg k "$k" --arg v "$v" '. + {($k): $v}' <<< "$inputs")
    done <<< "${CLI_OPT[input]:-}"
    local miss
    miss=$(jq -r --argjson in "$inputs" '(.inputs // {}) | to_entries | map(select(.value.required == true and ($in[.key] // "") == "") | .key) | join(", ")' <<< "$j")
    [[ -z "$miss" ]] || cli_usage_err "$AR_ADDR needs --input for: $miss"
  fi
  while IFS=$'\t' read -r k v; do [[ -z "$k" ]] || AR_VARS["inputs.$k"]="$v"; done < <(jq -r 'to_entries[] | [.key, (.value | tostring)] | @tsv' <<< "$inputs")
  n=$(jq '.steps | length' <<< "$j")
  if $dry; then
    AR_VARS[run]="<run>"
    for (( i = 0; i < n; i++ )); do
      local id kind line
      id=$(jq -r --argjson i "$i" '.steps[$i].id' <<< "$j")
      kind=$(jq -r --argjson i "$i" '.steps[$i] | if has("run") then "run" elif has("skill") then "skill" else "approval" end' <<< "$j")
      line=$(jq -r --argjson i "$i" '.steps[$i] | if has("run") then (.run | join(" ")) elif has("skill") then "\(.skill) \((.with // {}) | to_entries | map("\(.key)=\(.value)") | join(" "))" else .approval end' <<< "$j")
      AR_VARS["steps.$id.output"]="<$id's output>" AR_VARS["steps.$id.id"]="<$id's record>" AR_VARS["steps.$id.path"]="<$id's record's path>"
      _ar_subst "$line" || true
      anfs_change "$id" run plan "$kind: ${REPLY:-$line}"
    done
    anfs_changes_end "Would run $AR_ADDR in $AR_SPACE: $n steps"
    return 0
  fi
  local t lim=""
  _ar_now; t="$REPLY"
  AR_DEADLINE=""
  if _ar_secs "$(jq -r '.limits.timeout // ""' <<< "$j")"; then AR_DEADLINE=$(( t + REPLY )); fi
  if [[ -z "$resume" ]]; then
    local us="${EPOCHREALTIME//[!0-9]/}"
    anfs_uuid7 $(( 10#$us / 1000 )); AR_RUN_ID="$REPLY"
    _ar_home; AR_RUN_DIR="$REPLY/runs/$AR_RUN_ID"
    mkdir -p -- "$AR_RUN_DIR/steps"
    _ar_utc "$t"
    AR_RUN=$(jq -cn --arg id "$AR_RUN_ID" --arg a "$AR_ADDR" --arg s "$AR_SPACE" --arg t "$REPLY" --argjson in "$inputs" \
      --arg by "${ANFS_ACTOR:-shell:${USER:-$(id -un)}}" --arg why "${_AGM_ROUTINE_REASON:-manual}" \
      '{id:$id, routine:($a | sub("^.*/"; "")), address:$a, space:$s, status:"running", trigger:$why, by:$by, started:$t, inputs:$in, steps:[], record:null}')
    _ar_run_save
    _ar_last_write "$AR_SPACE" "${AR_ADDR##*/}" "$t" "$AR_RUN_ID"
  fi
  AR_VARS[run]="$AR_RUN_ID"
  anfs_item_width 24
  local final=completed
  for (( i = start; i < n; i++ )); do
    rc=0
    _ar_step "$i" "$j" || rc=$?
    case "$rc" in
      0) ;;
      1) final=failed; break ;;
      2) final=held; break ;;
      3) final=waiting; break ;;
    esac
  done
  _ar_now; _ar_utc "$REPLY"
  if [[ "$final" == completed || "$final" == failed ]]; then
    _ar_run_set '.status = $st | .ended = $e | (if $w != "" then .reason = $w else . end)' --arg st "$final" --arg e "$REPLY" --arg w "${AR_STEP_WHY:-}"
  else
    _ar_run_set '.status = $st | .reason = $w' --arg st "$final" --arg w "${AR_STEP_WHY:-}"
  fi
  if anfs_json_on; then
    anfs_result id "$AR_RUN_ID" routine "$AR_ADDR" space "$AR_SPACE" status "$final" \
      record "$(jq -r '.record.id // ""' <<< "$AR_RUN")" path "$(jq -r '.record.path // ""' <<< "$AR_RUN")"
  else
    case "$final" in
      completed) anfs_info "$AR_ADDR in $AR_SPACE: run ${AR_RUN_ID: -8} completed$(jq -r 'if .record.id then ", record " + .record.id else "" end' <<< "$AR_RUN")" ;;
      failed) anfs_warn "$AR_ADDR in $AR_SPACE: run ${AR_RUN_ID: -8} failed: ${AR_STEP_WHY:-}" ;;
      held) anfs_info "$AR_ADDR in $AR_SPACE: run ${AR_RUN_ID: -8} held: ${AR_STEP_WHY:-}; agm routine run ${AR_ADDR##*/} --resume ${AR_RUN_ID: -8} once it can" ;;
      waiting) anfs_info "$AR_ADDR in $AR_SPACE: run ${AR_RUN_ID: -8} waits on the person's go: ${AR_STEP_WHY:-}; agm routine run ${AR_ADDR##*/} --resume ${AR_RUN_ID: -8}" ;;
    esac
  fi
  [[ "$final" != failed ]]
}

# --- due ----------------------------------------------------------------------------------------

# Whether event <json line> matches routine trigger <on.event json> for space <space>
_ar_event_match() {
  jq -e --argjson m "$2" --arg sp "$3" '
    def glob($g): test("^" + ($g | gsub("(?<c>[.+?()\\[\\]{}|^$\\\\])"; "\\\(.c)") | gsub("\\*"; ".*")) + "$");
    (if ($m | type) == "string" then {type:$m} else $m end) as $w
    | (.data // {}) as $d
    | ((.type // "") | sub("^io\\.[a-z0-9-]+\\."; "")) as $short
    | (($w.type // "*") as $t | ($short | glob($t)) or ((.type // "") | glob($t)))
      and ((.subject // "") | glob($w.subject // "*"))
      and ((.spacepath // "") | glob($w.space // $sp))
      and (($w.data // {}) | to_entries | all(.value as $g | ($d[.key] // "" | tostring) | glob($g)))' <<< "$1" >/dev/null 2>&1
}

# The new events of the log since the last look (anfs event ls --cursor: the first look starts at
# the ends), into AR_EVENTS (JSON lines)
_ar_events() {
  local c
  _ar_home; c="$REPLY/events.cursor"
  mkdir -p -- "$REPLY"
  AR_EVENTS=""
  command -v anfs >/dev/null 2>&1 || return 0
  AR_EVENTS=$(anfs event ls --all --cursor "$c" --json </dev/null 2>/dev/null) || AR_EVENTS=""
}

# The home host's claim on <space> <name> in agm's bucket: 0 this host holds it now (taken or
# renewed); 1 another host's claim holds it (AR_CLAIM_WHY); with no bus, 0
_ar_claim() {
  local key now v host until rc=0 me
  AR_CLAIM_WHY=""
  _ag_kv_here || return 0
  _ag_kv
  declare -F anfs_event_host >/dev/null || source "$_ANFS_LIB_DIR/events.sh"
  anfs_event_host; me="$REPLY"
  _ar_key "$1"; key="routine.$REPLY.$2"
  _ar_now; now="$REPLY"
  anfs_kv_get agm agm "$key" || rc=$?
  if (( rc == 2 )); then AR_CLAIM_WHY="the bus cannot be asked: $ANFS_KV_ERR"; return 1; fi
  if (( rc == 0 )); then
    host=$(jq -r '.host // ""' <<< "$REPLY" 2>/dev/null) || host=""
    until=$(jq -r '.until_epoch // 0' <<< "$REPLY" 2>/dev/null) || until=0
    if [[ -n "$host" && "$host" != "$me" ]] && (( until > now )); then
      _ar_utc "$until"; AR_CLAIM_WHY="$host's (until $REPLY)"; return 1
    fi
  fi
  _ar_utc $(( now + AR_LEASE )); local u="$REPLY"
  _ar_utc "$now"
  v=$(jq -cn --arg h "$me" --arg u "$u" --argjson ue $(( now + AR_LEASE )) --arg a "$REPLY" '{host:$h, until:$u, until_epoch:$ue, at:$a}')
  anfs_kv_put agm "$key" "$v" || { AR_CLAIM_WHY="not claimed: $ANFS_KV_ERR"; return 1; }
}

cmd_routine_dispatch() {
  local sp entry addr j sched ev reason dry=${CLI_OPT[dry-run]:-false} n=0 bad=0 now me lh
  anfs_require yq; anfs_require jq
  _ar_spaces
  local spaces
  if ${CLI_OPT[all]:-false}; then spaces="$AR_SPACES"
  else
    _ar_space || anfs_fail_next 1 "agm routine dispatch -a" "${CLI_OPT[space]:-${ANFS_SPACE:-the current directory}}: no installed space (wsm ls)"
    spaces="[$AR_SJSON]"
  fi
  _ar_now; now="$REPLY"
  declare -F anfs_event_host >/dev/null || source "$_ANFS_LIB_DIR/events.sh"
  anfs_event_host; me="$REPLY"
  # the events since the last look, once (a dry run reads them without moving the cursor)
  AR_EVENTS=""
  if jq -e 'any(.[]; .routines | length > 0)' <<< "$spaces" >/dev/null; then
    if $dry; then
      command -v anfs >/dev/null 2>&1 && AR_EVENTS=$(_ar_home; c="$REPLY/events.cursor"; t="$c.dry"; [[ -f "$c" ]] && cp -- "$c" "$t"; anfs event ls --all --cursor "$t" --json </dev/null 2>/dev/null; rm -f -- "$t") || true
    else _ar_events
    fi
  fi
  anfs_item_width 40
  while IFS="$ANFS_US" read -r sp lh entry; do
    [[ -n "$sp" ]] || continue
    addr=$(jq -r .routine <<< "$entry")
    if ! _ar_find "$addr" || ! j=$(_ar_json "$AR_FILE"); then anfs_warn "$sp: $addr: no source has the routine (agm routine validate)"; bad=1; continue; fi
    j=$(_ar_merged "$j" "$entry")
    sched=$(jq -r '.on.schedule // ""' <<< "$j") ev=$(jq -c '.on.event // null' <<< "$j")
    reason=""
    _ar_last "$sp" "${addr##*/}"
    if [[ -n "$sched" && "$sched" != none ]]; then
      if ! anfs_schedule_valid "$sched"; then anfs_warn "$sp: $addr: schedule: $sched: $ANFS_SCHEDULE_HELP"; bad=1
      elif anfs_schedule_due "$sched" "$now" "$AR_LAST_T"; then reason=schedule
      fi
    fi
    if [[ -z "$reason" && "$ev" != null && -n "$AR_EVENTS" ]]; then
      local line
      while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        # its own runs' events never start it again
        [[ "$(jq -r '.type // ""' <<< "$line")" != *routine.dispatched ]] || continue
        if _ar_event_match "$line" "$ev" "$sp"; then reason="event:$(jq -r .id <<< "$line")"; break; fi
      done <<< "$AR_EVENTS"
    fi
    [[ -n "$reason" ]] || continue
    # the home host: the coordinator's, when its lease names another host
    if [[ -n "$lh" && "$lh" != "$me" ]]; then anfs_item "$sp ${addr##*/}" deferred "its home host is $lh (its coordinator's)"; continue; fi
    if $dry; then anfs_item "$sp ${addr##*/}" due "$reason"; n=$((n + 1)); continue; fi
    if ! _ar_claim "$sp" "${addr##*/}"; then anfs_item "$sp ${addr##*/}" deferred "claimed: $AR_CLAIM_WHY"; continue; fi
    n=$((n + 1))
    local sdir
    sdir=$(jq -r --arg s "$sp" '.[] | select(.space == $s) | .dir' <<< "$AR_SPACES")
    anfs_event_log --at "$sdir" routine.dispatched "$sp/${addr##*/}" "space=$sp" "routine=$addr" "reason=$reason"
    anfs_item "$sp ${addr##*/}" due "$reason: running"
    # dispatched: the run in the space, its own process (its failure is its record's)
    local rrc=0
    _AGM_ROUTINE_REASON="$reason" ANFS_LOG=off "$AGM_HOME_DIR/bin/agm" routine run "$addr" --space "$sp" </dev/null || rrc=$?
    (( rrc == 0 || rrc == 1 )) || bad=1
  done < <(jq -r --arg us "$ANFS_US" '.[] | .space as $s | .lease_host as $h | .routines[]? | [$s, $h, tojson] | join($us)' <<< "$spaces")
  (( n )) || anfs_info "nothing is due"
  return "$bad"
}

# --- migrate ------------------------------------------------------------------------------------

cmd_routine_migrate() {
  ${CLI_OPT[dry-run]:-false} || cli_usage_err "agm routine migrate -n: it prints the mapping and writes nothing (the person runs wsm section set)"
  local n=0 sp
  anfs_require yq; anfs_require jq
  _ar_spaces
  while IFS= read -r sp; do
    [[ -n "$sp" ]] || continue
    local j
    j=$(jq -c --arg s "$sp" '.[] | select(.space == $s) | .routines as $have |
      ([(.rsm // {} | .reports // [])[] | {routine:((.report // .name) | if test("/") then . else "anfs/" + . end),
         schedule:(.schedule // null), audience:(.audience // null)} | with_entries(select(.value != null))] +
       (if .cxm != null then [{routine:"anfs/context"} + (if (.cxm.context.schedule // null) != null then {schedule:.cxm.context.schedule} else {} end)] else [] end)) as $new |
      ($have + ($new | map(select(.routine as $r | $have | map(.routine) | index([$r]) | not)))) as $all
      | (.rsm | type == "object") as $r | (.cxm | type == "object") as $c
      # what an entry set that its routine does not take (its steps set them): said, not carried
      | [(.rsm // {} | .reports // [])[] | (.name // .report) as $e | (keys - ["name", "report", "schedule", "audience"]) as $k |
          select(($k | length) > 0) | {entry:$e, keys:$k}] as $left
      | {space:$s, rsm:$r, cxm:$c, routines:$all, not_carried:$left}' <<< "$AR_SPACES")
    n=$((n + 1))
    if anfs_json_on; then printf '%s\n' "$j"; continue; fi
    printf '# %s: its %s become agm.routines:\n' "$sp" "$(jq -r '[(if .rsm then "rsm: block" else empty end), (if .cxm then "cxm: block" else empty end)] | join(" and ")' <<< "$j")"
    jq '{agm: {routines: .routines}}' <<< "$j" | yq -p json -o yaml -P | sed 's/^/  /'
    jq -r '.not_carried[] | "  (not carried, of the entry \(.entry): \(.keys | join(", ")): the routine'"'"'s steps set them; a routine of the space'"'"'s own changes them)"' <<< "$j"
    printf '  then: wsm section set %s agm --value <its agm: with the block above merged in>%s%s\n' "$sp" \
      "$(jq -r --arg s "$sp" 'if .rsm then "; wsm section set \($s) rsm --value null" else "" end' <<< "$j")" \
      "$(jq -r --arg s "$sp" 'if .cxm then "; wsm section set \($s) cxm --value null" else "" end' <<< "$j")"
  done < <(jq -r '.[] | select(.rsm != null or .cxm != null) | .space' <<< "$AR_SPACES")
  (( n )) || anfs_info "no installed space has an rsm: or cxm: block: nothing to move"
}

# --- plumbing -----------------------------------------------------------------------------------

# `agm __routine_skills <space>` (wsm install's): the skills the space's routines' skill: steps run,
# a line each (their schemas join the space's store: beret Decided 7); nothing when it has none.
# wsm hands the space's blocks on stdin as ls --json gives them ([{space, dir, sections}], as
# __mcp_servers takes them: no wsm called back); nothing on stdin: wsm ls's
cmd___routine_skills() {
  local addr in=""
  [[ $# -eq 1 && -n "$1" ]] || cli_usage_err "usage: agm __routine_skills <space>"
  [[ -t 0 ]] || in=$(cat)
  if [[ -n "$in" ]]; then
    AR_SJSON=$(jq -c --arg s "$1" '[.[]? | select(.space == $s or .id == $s)] | first // empty
      | {space, routines:((.sections.agm // {}) | if type == "object" then (.routines // []) else [] end)}' <<< "$in" 2>/dev/null) || AR_SJSON=""
    [[ -n "$AR_SJSON" ]] || return 0
  else
    _ar_space "$1" || return 0
  fi
  while IFS= read -r addr; do
    [[ -n "$addr" ]] || continue
    _ar_find "$addr" || continue
    yq -r '(.steps // [])[] | select(has("skill")) | .skill' "$AR_FILE" 2>/dev/null || true
  done < <(jq -r '.routines[]?.routine // empty' <<< "$AR_SJSON") | awk '!seen[$0]++'
}
