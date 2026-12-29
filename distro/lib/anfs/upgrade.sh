#!/usr/bin/env bash
# anfs: keeping a host up to date (anfs-c1d9b, anfs-x3638): `anfs upgrade`, what is ready and what
# it brings, and the upgrade itself, only when the person says. Core owns it, because a host with
# core alone (ppm for a person's own packages) needs upgrades too; each layer above adds its part
# through core's callbacks (lib/anfs/callbacks.sh), and core names none of them.
#
# Like macOS (the person, 2026-12-23): the host tells the person an update is ready and what it
# brings, downloads it ahead when its settings allow, and installs only when the person says: now
# (anfs upgrade: the rows, then it asks), or in the window tonight (--tonight, once; or every new
# set, with install: tonight). It never installs at once on its own.
#
# THE HOST'S UPDATE SETTINGS: `updates:` in machine.yml (~/.config/anfs/machine.yml, this host's
# file), merged over core's defaults through layers.sh (`anfs updates show`, each value's layer;
# with fleet, the organisation's source is a layer between them: anfs-ewjz8). Every key is
# optional; a value that is not valid is warned about and its default used (the safe one):
#
#   updates:
#     check: daily       how often the timer (anfs/updates) looks: never, hourly, daily, weekly,
#                        or a schedule (lib/anfs/schedule.sh: every <n>m|h|d, daily HH:MM,
#                        weekly <day> HH:MM). Default daily: looking changes nothing installed
#     download: false    fetch what the upgrade needs ahead (brew fetch of anfs's formulas), so
#                        the upgrade itself is quick. Default false: no traffic unasked
#     install: ask       ask: wait for the person; tonight: the tick schedules each new set for
#                        the window itself (once per set; never at once). Default ask
#     window: "03:00"    when a scheduled upgrade runs, local time: HH:MM (two hours from it), or
#                        HH:MM-HH:MM; the host's to set. A window missed (the host asleep) moves
#                        to the next night
#     notify: false      tell the person (anfs notification send) when a new set is ready, when
#                        an upgrade ends and when one is put off; a failed or rolled-back upgrade
#                        is told whatever this says. Default false
#
#   anfs updates set check=weekly download=true   writes them (KEY=: the default again)
#
# THE CHECK (`anfs upgrade -n --fetch`; -n alone: what is known, nothing fetched): what is ready,
# each with what it brings, as rows (THING CHANGE STATUS DETAIL: an update row each), then the
# steps an upgrade runs (a run or skip row each):
#   anfs     the installed anfs against the newest there is: Homebrew's tap (brew update first,
#            when this user owns Homebrew) or, from a checkout, its upstream's VERSION; what
#            it brings is the release's notes (core's docs/releases/<major>-<minor>.md)
#   source   each source behind its upstream (anfs source list --fetch), the commits' subjects
#   package  what `ppm upgrade -n` says waits: packages, and the software they brought
# What is ready is kept ($ANFS_STATE_HOME/upgrade/ready.tsv); a new set is the event
# upgrade.available. With download: true, the formulas are fetched too. -n --json: the rows as
# JSON Lines, then a result (version, available, ready, checked, scheduled, put_off, last, notes).
#
# THE UPGRADE (anfs upgrade, after the rows and the question, -y not; the timer runs the same in
# the window), in this order:
#   before   upgrade.started: the event, then the callback (the layers' before hooks: anfs/agm's
#            pauses dispatch and waits for the running work). A hook that fails is the host busy:
#            the upgrade stops before anything changed, naming it (upgrade.failed, step before);
#            at the window it is put off to the next night instead, counted
#   updater  the rest is handed to the updater (anfs/updater, anfs-zv09d; its copy at the paths
#            register's lib.updater, ~/.local/lib/anfs/updater/anfs-updater, outside every
#            source and never moved by anfs migrate, so no step changes the program that runs
#            them): a plan of the steps below, each `anfs __upgrade_step <step> <run>`, the
#            run's state between them in run.env. It brings every service down first (anfs
#            service down --all --save: agents' sessions saved and stopped; one that will not
#            come down is the host busy, as above), runs the steps, brings back what ran (anfs
#            service up --saved), and after a failure the way back, the services down meanwhile;
#            a reboot in the middle is put back at its next start. anfs upgrade follows its log
#            to the end; the timer's tick hands it over and is done. Without the updater the
#            upgrade and --tonight are refused (69)
#   brew     where this anfs is Homebrew's: brew upgrade of anfs's formulas (anfs-core and the
#            doors on it that are installed; lib/ppm/anfs.sh), the old kegs kept
#            (HOMEBREW_NO_INSTALL_CLEANUP), then the source core is moved to the new release's
#            tag when it follows one. Skipped from a checkout, as ppm does
#   sources  anfs source pull
#   packages ppm upgrade
#   health   anfs, ppm and stm answer --version, and anfs is not older than it was
#   after    upgrade.completed, upgrade.failed or upgrade.rolled-back: the event, then the
#            callback of the same name (the after hooks: anfs/agm's resumes what it paused), with
#            the services up again (the plan's [after])
# On a failure (a step, or the health check) the way back: each source that moved goes back to
# the commit it was at (its ref set back, or `git reset --keep` to it when it is clean: every
# commit it had is still in it), then each package whose version changed is installed again
# (ppm install -r). Homebrew has no way back: a formula upgraded stays, said, and the source core
# stays at its tag with it. What went back and what stayed is said, recorded
# ($ANFS_STATE_HOME/upgrade/last.json) and the event upgrade.rolled-back; what stayed is the next:
# line. A failed or rolled-back upgrade is told to the person, with the run's log.
#
# EVENTS (machine scope, subject the host's short name; data flat strings): upgrade.available
# (ready, anfs, to), upgrade.started (run, by: person or window, ready, from, to),
# upgrade.completed (run, from, to, seconds), upgrade.failed (run, step, error, seconds),
# upgrade.rolled-back (run, rolled, kept).
#
# CALLBACKS (`anfs_callback_invoke anfs <callback> <run id>`): upgrade.started before the steps,
# then the outcome's: upgrade.completed, upgrade.failed or upgrade.rolled-back. A listener
# registers from its install.sh: anfs_callback_register anfs "$_PPM_CURRENT_PACKAGE" "<cmd>" --on
# upgrade.started --on upgrade.completed ... A failing upgrade.started handler stops the upgrade.
#
# THE TIMER is the package anfs/updates (its own, so it is shown and its remove takes it away; in
# the system stack): every _ANFS_UPGRADE_TICK seconds it runs `anfs __upgrade_tick`: a scheduled
# upgrade whose window has come runs; else, when updates.check is due, the check (anfs upgrade -n
# --fetch's: and the download, a new set scheduled with install: tonight), and the person is told
# when what is ready is new. Without it nothing looks and --tonight is refused.
#
# State: $ANFS_STATE_HOME/upgrade/: checked (epoch of the last check), ready.tsv (kind, name,
# from, to, detail), available (the last set an event and a notification said), installs (the
# last set install: tonight scheduled), scheduled (at, until, by, put off: epochs, then a count),
# before.tsv (the run's snapshot), last.json (the last upgrade: completed, failed, rolled-back or
# put-off), lock; while the updater has the run: run.env (its state: declare -p of _ANFS_UP_STATE)
# and plan (the plan handed), both gone at its end.
#
# Functions only, the bash floor. Needs paths.sh, log.sh, cli.sh, sources.sh (anfs sources them);
# loads layers.sh, schedule.sh, repo.sh, version.sh and ppm's anfs.sh when a command needs them.

_ANFS_UPGRADE_TICK=900
# The timer anfs/updates installs (lib/anfs/service.sh's timer spec)
declare -gA _ANFS_UPGRADE_TIMER=(
  [label]=io.anfs.updates [unit]=anfs-updates.service [by]=anfs/updates [every]=$_ANFS_UPGRADE_TICK
  [desc]="anfs's updates: checks per the host's update settings (machine.yml's updates:), runs an upgrade scheduled for its window"
)
_ANFS_UP_KEYS="check download install window notify development"
_ANFS_UP_BOOLS="download notify development"
_ANFS_UP_DEFAULTS=(check '"daily"' download false install '"ask"' window '"03:00"' notify false)
# The updater (anfs/updater): its runner, the copy at the paths register's lib.updater, which anfs
# migrate never moves (anfs-3zpg1). ANFS_UPDATER_BIN set: a test's stub
if [[ -z "${ANFS_UPDATER_BIN:-}" ]]; then
  if anfs_path_reply updater lib; then ANFS_UPDATER_BIN="$REPLY/anfs-updater"
  else anfs_base_dir lib; ANFS_UPDATER_BIN="$REPLY/updater/anfs-updater"
  fi
fi
# What a run handed to the updater keeps between its steps (run.env)
_ANFS_UP_STATE=(UP_RUN UP_BY UP_START UP_HOW UP_HAVE UP_AVAIL UP_BIN UP_FORMULAS UP_R_KIND
  UP_REF_MOVED UP_KEEP_CORE _UP_CORE_SRC UP_FAILED_STEP UP_ERR UP_ROLLED UP_KEPT UP_WAY UP_ROLLED_BACK
  UP_S_BY UP_S_PUT UP_TAG UP_HOLD UP_RTAG UP_RHOLD)
_ANFS_UP_WINDOW_RE='^([01][0-9]|2[0-3]):([0-5][0-9])(-([01][0-9]|2[0-3]):([0-5][0-9]))?$'

anfs_upgrade_cli() {
  cli_cmd upgrade "Upgrade this host: anfs, its sources and packages

What is ready to upgrade on this host and what each brings: anfs itself
(Homebrew's tap, or a checkout's upstream; the release's notes), the
sources behind their upstream, the packages and software ppm upgrade
would bring. -n is what is ready as of the last check, a row each, and
the steps an upgrade runs; --fetch checks first. Without -n it checks,
shows the same rows, asks, then upgrades: the before hooks, then the
updater (anfs/updater), with every service down, runs brew where anfs is
Homebrew's, anfs source pull, ppm upgrade and a health check (on a
failure the way back), the services up again, the after hooks.
--tonight schedules it once, in the window (the timer, anfs/updates,
runs it). The host's settings: anfs updates show" \
    --opt "--fetch: Check first (brew update, git fetch), then the rows" \
    --opt "--tonight: Upgrade once, in tonight's window (the timer runs it)" \
    --opt "--cancel: Drop the upgrade scheduled for the window" \
    --opt "-n --dry-run: What is ready as of the last check, and the steps; change nothing" \
    --opt "-y --yes: Do not ask" \
    --example "anfs upgrade -n --fetch    # what is ready now, and what it brings" \
    --example "anfs upgrade --tonight     # once, in the window" \
    --changes
  cli_group updates "The host's update settings: machine.yml's updates:"
  cli_cmd "updates show" "The host's update settings, each value with its layer

The host's update settings, machine.yml's updates: merged over core's
defaults, each value with the layer it comes from; then the last check,
the upgrade scheduled (and how often a busy host put it off) and the
last upgrade; version is the anfs running, available the release the
last check found newer (empty: none)" \
    --detail "host:Name version available check download? install window notify? development? ref:- leaves_main?:- layers{}:- checked scheduled put_off#:Put_off last last_at:- ready#"
  cli_cmd "updates update" "Set the host's update settings in machine.yml

Each KEY=VALUE is checked first (none is written when one is not valid),
then written into machine.yml's updates:; KEY= takes it off, its default
again. The keys: check (never, hourly, daily, weekly or a schedule),
download (true or false), install (ask, or tonight: a new set is
scheduled for the window, never installed at once), window (HH:MM, two
hours, or HH:MM-HH:MM), notify (true or false), development (true: the
core source follows its default branch, main; false: it stays where it
is until a release's tag is newer, then follows tags). Homebrew's anfs
follows releases: development is not its to set. -n prints the rows and
changes nothing" \
    --arg "assignment...: KEY=VALUE, or KEY= for the default" \
    --opt "-n --dry-run: The rows: each key, its value now and the new one; change nothing" \
    --example "anfs updates set window=02:00-04:00" --example "anfs updates set download=" --changes
}

# --- the settings -------------------------------------------------------------------------------

# The host's update settings into UP_SET[<key>] (check as a schedule.sh schedule in UP_SET[schedule]), each
# value's layer in UP_SET_FROM[<key>]; a value that is not valid is warned about (once) and its
# default used, the warning in UP_SET_BAD[<key>]. 1 when machine.yml cannot be read (defaults used)
anfs_updates_read() {
  declare -gA UP_SET=() UP_SET_FROM=() UP_SET_BAD=()
  local m="{}" k v t rc=0 extra
  declare -F anfs_layers_reset >/dev/null || source "$_ANFS_LIB_DIR/layers.sh"
  declare -F anfs_schedule_valid >/dev/null || source "$_ANFS_LIB_DIR/schedule.sh"
  if [[ -f "$_ANFS_MACHINE_FILE" ]]; then
    if ! m=$(yq -o json -I0 '.updates // {}' "$_ANFS_MACHINE_FILE" 2>/dev/null); then
      _anfs_up_warn_once file "$(anfs_display "$_ANFS_MACHINE_FILE") cannot be read: the update settings' defaults are used"
      m="{}" rc=1
    fi
    t=$(yq -p json -r 'type' <<< "$m" 2>/dev/null) || t=""
    if [[ "$t" != "!!map" ]]; then
      _anfs_up_warn_once map "$(anfs_display "$_ANFS_MACHINE_FILE"): updates: is not a map of $(_anfs_up_keys_said): the defaults are used"
      m="{}"
    fi
    extra=$(yq -p json -r 'keys | .[]' <<< "$m" 2>/dev/null | while IFS= read -r k; do
      [[ " $_ANFS_UP_KEYS " == *" $k "* ]] || printf '%s ' "$k"; done) || extra=""
    [[ -z "$extra" ]] || _anfs_up_warn_once keys "$(anfs_display "$_ANFS_MACHINE_FILE"): updates: has no ${extra% } (its keys: $(_anfs_up_keys_said))"
  fi
  anfs_layers_reset
  anfs_layers_add default --pairs _ANFS_UP_DEFAULTS --at .updates --label "core's default"
  anfs_layers_add machine --json "$m" --file "$_ANFS_MACHINE_FILE" --at .updates --label machine.yml
  anfs_layers_merge || rc=1
  local -A dflt=()
  local i
  for (( i = 0; i < ${#_ANFS_UP_DEFAULTS[@]}; i += 2 )); do
    v="${_ANFS_UP_DEFAULTS[i+1]}"; v="${v#\"}"; dflt[${_ANFS_UP_DEFAULTS[i]}]="${v%\"}"
  done
  for k in $_ANFS_UP_KEYS; do
    v="${dflt[$k]:-}" UP_SET_FROM[$k]=default
    # development: no core default; unset, it is what the core source follows (_anfs_up_dev)
    if [[ "$k" == development ]] && ! anfs_layers_get ".updates.$k"; then UP_SET[$k]="" UP_SET_FROM[$k]=""; continue; fi
    if anfs_layers_get ".updates.$k"; then
      UP_SET_FROM[$k]="${_ANFS_LAYERS_FROM:-default}"
      v="$REPLY"
      [[ "$v" != \"*\" ]] || { v="${v#\"}"; v="${v%\"}"; }
    fi
    if ! _anfs_up_valid "$k" "$v"; then
      UP_SET_BAD[$k]="updates.$k: $v is not $REPLY; the default ($(_anfs_up_said "${dflt[$k]:-what the core source follows}")) is used"
      _anfs_up_warn_once "$k" "$(anfs_display "$_ANFS_MACHINE_FILE") ${UP_SET_BAD[$k]}"
      v="${dflt[$k]}" UP_SET_FROM[$k]=default
    fi
    UP_SET[$k]="$v"
  done
  case "${UP_SET[check]}" in
    never|none) UP_SET[schedule]=none ;;
    hourly) UP_SET[schedule]="every 1h" ;;
    daily) UP_SET[schedule]="every 1d" ;;
    weekly) UP_SET[schedule]="every 7d" ;;
    *) UP_SET[schedule]="${UP_SET[check]}" ;;
  esac
  return "$rc"
}

_anfs_up_keys_said() { local k="${_ANFS_UP_KEYS// /, }"; printf '%s' "${k%, *} and ${k##*, }"; }
_anfs_up_said() { [[ "$1" =~ ^[a-z0-9]+$ ]] && printf '%s' "$1" || printf '"%s"' "$1"; }

# A warning once per process (a tick reads the settings more than once)
declare -gA _ANFS_UP_WARNED=()
_anfs_up_warn_once() {
  [[ -z "${_ANFS_UP_WARNED[$1]:-}" ]] || return 0
  _ANFS_UP_WARNED[$1]=1
  anfs_warn "$2"
}

# True when <value> is one of <key>'s; else 1, what it must be in REPLY
_anfs_up_valid() {
  local k="$1" v="$2"
  REPLY=""
  case "$k" in
    check)
      REPLY="never, hourly, daily, weekly or a schedule ($ANFS_SCHEDULE_HELP)"
      [[ "$v" =~ ^(never|hourly|daily|weekly)$ ]] || { [[ -n "$v" ]] && anfs_schedule_valid "$v"; } ;;
    download|notify|development) REPLY="true or false"; [[ "$v" == true || "$v" == false ]] ;;
    install) REPLY="ask or tonight"; [[ "$v" == ask || "$v" == tonight ]] ;;
    window) REPLY="HH:MM or HH:MM-HH:MM"; [[ "$v" =~ $_ANFS_UP_WINDOW_RE ]] ;;
    *) REPLY="a key of updates: ($(_anfs_up_keys_said))"; return 1 ;;
  esac
}

# A layer's name as the person reads it: core's default, machine.yml
_anfs_up_layer_said() {
  case "$1" in default|"") REPLY="core's default" ;; machine) REPLY=machine.yml ;; *) REPLY="$1" ;; esac
}

# The value of <key> machine.yml has (empty: none), into REPLY
_anfs_up_machine_value() {
  REPLY=""
  [[ -f "$_ANFS_MACHINE_FILE" ]] || return 0
  REPLY=$(K="$1" yq -r '.updates[strenv(K)] // ""' "$_ANFS_MACHINE_FILE" 2>/dev/null) || REPLY=""
}

# anfs updates show: each value with its layer, then the state (the last check, the upgrade
# scheduled and its put-offs, the last upgrade, what is ready as of the last check)
cmd_updates_show() {
  local k v at last="" lat="" n=0
  _anfs_up_paths
  anfs_updates_read || true
  _anfs_up_host
  anfs_field host "$REPLY"
  # the anfs running, and the release the last check found newer (ready.tsv's anfs row)
  anfs_installed_version; anfs_field version "$REPLY"
  v=""
  [[ ! -s "$UP_READY" ]] || v=$(awk -F'\t' '$1 == "anfs" { print $4; exit }' "$UP_READY")
  anfs_field available "$v"
  for k in $_ANFS_UP_KEYS; do
    [[ "$k" != development ]] || continue
    v="${UP_SET[$k]}"
    _anfs_up_layer_said "${UP_SET_FROM[$k]}"
    if [[ -n "${UP_SET_BAD[$k]:-}" ]]; then anfs_field "$k" "$v" "${UP_SET_BAD[$k]}"
    else anfs_field "$k" "$v" "$REPLY"
    fi
    [[ "$k" != development ]] || continue
    anfs_field --label - "layers.$k" "${UP_SET_FROM[$k]}"
  done
  _anfs_up_dev
  anfs_field development "$UP_DEV" "$UP_DEV_SAID"
  anfs_field ref "$UP_DEV_REF"
  anfs_field leaves_main "$UP_DEV_LEAVES"
  anfs_field --label - layers.development "$UP_DEV_FROM"
  if [[ -f "$UP_CHECKED" ]]; then _anfs_up_iso "$(cat "$UP_CHECKED")"; anfs_field checked "$REPLY"; fi
  if _anfs_up_scheduled; then
    _anfs_up_iso "$UP_S_AT"; at="$REPLY"
    _anfs_up_time "$UP_S_AT"
    anfs_field --text "$REPLY" scheduled "$at" "by $UP_S_BY"
  fi
  anfs_field put_off "${UP_S_PUT:-0}"
  if [[ -s "$UP_LAST" ]]; then
    last=$(jq -r '.status // ""' "$UP_LAST" 2>/dev/null) || last=""
    lat=$(jq -r '.at // ""' "$UP_LAST" 2>/dev/null) || lat=""
    anfs_field last "$last" "$lat"
    anfs_field last_at "$lat"
  fi
  [[ ! -s "$UP_READY" ]] || n=$(grep -c . "$UP_READY")
  anfs_field ready "$n"
  anfs_detail
}

# anfs updates set KEY=VALUE...: each checked first (none written when one is not valid), then
# written into machine.yml's updates: (KEY= takes the key off; an empty updates: goes). A row each:
# the value now and the new one; next: the command that puts them back
cmd_updates_update() {
  local line k v expr old i
  local -a ks=() vs=() undo=()
  (( $# )) || cli_usage_err "name a KEY=VALUE (its keys: $(_anfs_up_keys_said))"
  declare -F anfs_schedule_valid >/dev/null || source "$_ANFS_LIB_DIR/schedule.sh"
  for line in "$@"; do
    [[ "$line" == *=* ]] || cli_usage_err "KEY=VALUE, not $line"
    k="${line%%=*}" v="${line#*=}"
    [[ " $_ANFS_UP_KEYS " == *" $k "* ]] || cli_usage_err "updates: has no $k (its keys: $(_anfs_up_keys_said))"
    [[ -z "$v" ]] || _anfs_up_valid "$k" "$v" || cli_usage_err "$k: $v is not $REPLY"
    ks+=("$k") vs+=("$v")
  done
  _anfs_up_paths
  anfs_updates_read || true
  _anfs_up_dev
  local -a ds=() kk=() vv=()
  local devref=""
  for i in "${!ks[@]}"; do
    k="${ks[$i]}" v="${vs[$i]}"
    # Homebrew's anfs follows releases (its formula): development is not its to set
    if [[ "$k" == development && "$UP_DEV_FROM" == brew ]]; then continue; fi
    _anfs_up_machine_value "$k"; old="$REPLY"
    undo+=("$k=$old")
    if [[ "$k" == development ]]; then
      ds+=("$UP_DEV → ${v:-what $UP_DEV_SRC follows}${v:+}")
      # true: the core source follows its default branch from the next pull
      [[ "$v" != true || -z "$UP_DEV_REF" || -z "$UP_DEV_SRC" ]] || devref="$UP_DEV_SRC"
    elif [[ -z "$v" ]]; then _anfs_up_default "$k"; ds+=("${UP_SET[$k]} → $REPLY (the default: machine.yml has it no more)")
    else ds+=("${UP_SET[$k]} → $v")
    fi
    kk+=("$k") vv+=("$v")
  done
  ks=("${kk[@]}") vs=("${vv[@]}")
  anfs_item_width "${ks[@]}" ${devref:+"$devref"} development
  if [[ "$UP_DEV_FROM" == brew && " ${kk[*]} " != *" development "* && "$*" == *development=* ]]; then
    anfs_change development skip done "anfs is Homebrew's: its formula follows releases; nothing changed"
  fi
  (( ${#ks[@]} )) || { anfs_changes_end "Nothing to do"; return 0; }
  if anfs_dry_run; then
    for i in "${!ks[@]}"; do anfs_change "${ks[$i]}" update plan "${ds[$i]}"; done
    [[ -z "$devref" ]] || anfs_change "$devref" update plan "ref $UP_DEV_REF → its default branch (the next anfs source pull checks it out)" kind=source
    anfs_changes_plan "Would set ${#ks[@]} of the host's update settings in $(anfs_display "$_ANFS_MACHINE_FILE")"
  fi
  [[ -f "$_ANFS_MACHINE_FILE" ]] || { mkdir -p -- "${_ANFS_MACHINE_FILE%/*}"; printf 'organizations: {}\n' > "$_ANFS_MACHINE_FILE"; }
  for i in "${!ks[@]}"; do
    k="${ks[$i]}" v="${vs[$i]}"
    if [[ -z "$v" ]]; then expr='del(.updates[strenv(K)]) | (if (.updates | length) == 0 then del(.updates) else . end)'
    elif [[ " $_ANFS_UP_BOOLS " == *" $k "* ]]; then expr='.updates[strenv(K)] = (strenv(V) == "true")'
    else expr='.updates[strenv(K)] = strenv(V)'
    fi
    if K="$k" V="$v" _gitsrc_list_edit "$_ANFS_MACHINE_FILE" "$expr"; then anfs_change "$k" update done "${ds[$i]}"
    else anfs_change "$k" update failed "could not write $(anfs_display "$_ANFS_MACHINE_FILE")"
    fi
  done
  if [[ -n "$devref" ]]; then
    if anfs_run "anfs source update" -- "$_ANFS_DISTRO_BIN/anfs" source update "$devref" ref= </dev/null; then
      anfs_change "$devref" update done "ref $UP_DEV_REF → its default branch (the next anfs source pull checks it out)" kind=source
    else
      anfs_change "$devref" update failed "its ref is still $UP_DEV_REF: anfs source update $devref ref=" kind=source
    fi
  fi
  anfs_changes_end "Set ${#ks[@]} of the host's update settings in $(anfs_display "$_ANFS_MACHINE_FILE")" "anfs updates set ${undo[*]}"
}

# Whether the host runs the development branch: UP_DEV (true or false), UP_DEV_FROM (machine:
# updates.development; ref: what the core source follows, the key unset; brew: Homebrew's anfs,
# which follows releases), UP_DEV_SAID (the text's note), UP_DEV_SRC (the core source), UP_DEV_REF
# (its ref: empty for its default branch), UP_DEV_LEAVES (true: off, still on main, so it leaves
# main at the next release)
_anfs_up_dev() {
  _anfs_up_libs
  [[ -n "${UP_HOW+x}" ]] || { ppm_anfs_how; UP_HOW="$_PPM_ANFS_HOW"; }
  UP_DEV=false UP_DEV_FROM=ref UP_DEV_SAID="" UP_DEV_SRC="" UP_DEV_REF="" UP_DEV_LEAVES=false
  if [[ "$UP_HOW" == brew ]]; then
    UP_DEV_FROM=brew UP_DEV_SAID="anfs is Homebrew's: its formula follows releases"
    return 0
  fi
  if [[ "$UP_HOW" == checkout ]]; then UP_DEV_SRC="$_PPM_ANFS_SOURCE"; else _ppm_anfs_core_source; UP_DEV_SRC="$REPLY"; fi
  [[ -z "$UP_DEV_SRC" ]] || { gitsrc_ref "$UP_DEV_SRC"; UP_DEV_REF="$REPLY"; }
  if [[ -n "${UP_SET[development]:-}" ]]; then
    UP_DEV="${UP_SET[development]}" UP_DEV_FROM=machine UP_DEV_SAID=machine.yml
  elif [[ "$UP_DEV_REF" != v[0-9]* ]]; then
    UP_DEV=true
  fi
  if [[ "$UP_DEV" == false && "$UP_DEV_REF" != v[0-9]* && -n "$UP_DEV_SRC" ]]; then
    UP_DEV_LEAVES=true UP_DEV_SAID+="${UP_DEV_SAID:+; }leaves ${UP_DEV_REF:-main} at the next release"
  fi
  [[ "$UP_DEV_FROM" != ref || -z "$UP_DEV_SRC" ]] || UP_DEV_SAID="$UP_DEV_SRC follows ${UP_DEV_REF:-its default branch}"
}

# The newest release's tag of the core checkout at <dir> (v<X.Y.Z>, no pre-release), into REPLY;
# empty when none. Usage: _anfs_up_release_tag <dir>
_anfs_up_release_tag() {
  local t v best=""
  while IFS= read -r t; do
    v="${t#v}"
    [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || continue
    [[ -z "$best" || "$(anfs_version_cmp "$v" "$best")" == 1 ]] && best="$v"
  done < <(git -C "$1" tag -l 'v[0-9]*' 2>/dev/null)
  REPLY="${best:+v$best}"
}

# <key>'s default, into REPLY
_anfs_up_default() {
  local i v
  REPLY=""
  for (( i = 0; i < ${#_ANFS_UP_DEFAULTS[@]}; i += 2 )); do
    [[ "${_ANFS_UP_DEFAULTS[i]}" == "$1" ]] || continue
    v="${_ANFS_UP_DEFAULTS[i+1]}"; v="${v#\"}"; REPLY="${v%\"}"
  done
}

# --- state --------------------------------------------------------------------------------------

_anfs_up_paths() {
  UP_DIR="$ANFS_STATE_HOME/upgrade"
  UP_READY="$UP_DIR/ready.tsv" UP_CHECKED="$UP_DIR/checked" UP_AVAILABLE="$UP_DIR/available"
  UP_SCHEDULED="$UP_DIR/scheduled" UP_BEFORE="$UP_DIR/before.tsv" UP_LAST="$UP_DIR/last.json"
  UP_LOCK="$UP_DIR/lock" UP_RUN_ENV="$UP_DIR/run.env" UP_PLAN="$UP_DIR/plan"
  _ANFS_UPGRADE_TIMER[log]="$UP_DIR/timer.log"
  _anfs_up_libs
}

_anfs_up_now() { printf -v REPLY '%(%s)T' -1; [[ -z "${_ANFS_UPGRADE_NOW:-}" ]] || REPLY="$_ANFS_UPGRADE_NOW"; }
_anfs_up_host() { REPLY="${HOSTNAME:-$(uname -n 2>/dev/null)}"; REPLY="${REPLY%%.*}"; [[ -n "$REPLY" ]] || REPLY=host; }
_anfs_up_time() { local LC_ALL=C; printf -v REPLY '%(%a %H:%M)T' "$1"; }
_anfs_up_iso() { local LC_ALL=C; TZ=UTC printf -v REPLY '%(%Y-%m-%dT%H:%M:%SZ)T' "$1"; }

_anfs_up_event() {
  declare -F anfs_event_log >/dev/null || return 0
  local type="$1"
  shift
  _anfs_up_host
  anfs_event_log --machine "$type" "$REPLY" "$@" || true
}

# The next window after <now>: UP_W_AT (its start) and UP_W_UNTIL (its end), epochs, local time
_anfs_up_window() {
  local now="$1" w="${UP_SET[window]}" th tm ts mid sh sm eh em span LC_ALL=C
  [[ "$w" =~ $_ANFS_UP_WINDOW_RE ]] || return 1
  sh=$((10#${BASH_REMATCH[1]})) sm=$((10#${BASH_REMATCH[2]}))
  if [[ -n "${BASH_REMATCH[3]}" ]]; then
    eh=$((10#${BASH_REMATCH[4]})) em=$((10#${BASH_REMATCH[5]}))
    span=$(( (eh * 60 + em - sh * 60 - sm) * 60 ))
    (( span > 0 )) || span=$(( span + 86400 ))
  else
    span=7200
  fi
  printf -v th '%(%H)T' "$now"; printf -v tm '%(%M)T' "$now"; printf -v ts '%(%S)T' "$now"
  mid=$(( now - 10#$th * 3600 - 10#$tm * 60 - 10#$ts ))
  UP_W_AT=$(( mid + sh * 3600 + sm * 60 ))
  (( UP_W_AT > now )) || UP_W_AT=$(( UP_W_AT + 86400 ))
  UP_W_UNTIL=$(( UP_W_AT + span ))
}

# The scheduled upgrade into UP_S_AT, UP_S_UNTIL, UP_S_BY and UP_S_PUT (how many nights a busy
# host put it off); 1 when none
_anfs_up_scheduled() {
  UP_S_AT="" UP_S_UNTIL="" UP_S_BY="" UP_S_PUT=0
  [[ -f "$UP_SCHEDULED" ]] || return 1
  IFS=$'\t' read -r UP_S_AT UP_S_UNTIL UP_S_BY UP_S_PUT < "$UP_SCHEDULED" || true
  [[ "$UP_S_PUT" =~ ^[0-9]+$ ]] || UP_S_PUT=0
  [[ "$UP_S_AT" =~ ^[0-9]+$ && "$UP_S_UNTIL" =~ ^[0-9]+$ ]]
}

# The upgrade scheduled for the next window after <now>, by <by>, put off <n> times so far
# Usage: _anfs_up_schedule <now> <by> [n]
_anfs_up_schedule() {
  _anfs_up_window "$1"
  mkdir -p -- "$UP_DIR"
  printf '%s\t%s\t%s\t%s\n' "$UP_W_AT" "$UP_W_UNTIL" "$2" "${3:-0}" > "$UP_SCHEDULED"
}

# Whether the timer is installed (anfs/updates): its unit file in this HOME
_anfs_up_timer_on() {
  declare -F anfs_timer_file >/dev/null || source "$_ANFS_LIB_DIR/service.sh"
  anfs_timer_file _ANFS_UPGRADE_TIMER
  [[ -f "$REPLY" ]]
}

# Whether the updater is installed and its service on (anfs/updater: anfs-updater service status)
_anfs_up_updater_on() {
  [[ -x "$ANFS_UPDATER_BIN" ]] && "$ANFS_UPDATER_BIN" service status </dev/null >/dev/null 2>&1
}

# Whether a run is with the updater (run.env there): its id in REPLY
_anfs_up_handed() {
  REPLY=""
  [[ -f "$UP_RUN_ENV" ]] || return 1
  REPLY=$(sed -n 's/^declare -g[a-zA-Z]* UP_RUN="\(.*\)"$/\1/p' "$UP_RUN_ENV" | head -n 1)
  [[ -n "$REPLY" ]] || REPLY="?"
}

# The run's state into run.env, as globals for a later step (declare -p, made global)
_anfs_up_state_save() {
  declare -p "${_ANFS_UP_STATE[@]}" 2>/dev/null | sed -e 's/^declare -- /declare -g /' -e 's/^declare -\([a-zA-Z]*\) /declare -g\1 /' \
    > "$UP_RUN_ENV.tmp" && mv -f -- "$UP_RUN_ENV.tmp" "$UP_RUN_ENV"
}

# --- the check ----------------------------------------------------------------------------------

# What is ready, into UP_R_KIND, UP_R_NAME, UP_R_FROM, UP_R_TO, UP_R_DETAIL and UP_R_BRINGS (its
# lines, newline-separated); UP_HOW (brew, checkout, or empty), UP_HAVE and UP_AVAIL (anfs's
# versions), UP_BIN (where anfs's own commands are), UP_FORMULAS. <fetch>: true fetches first
# (brew update, git fetch); false reads what is known (-n). Usage: _anfs_up_check <fetch>
_anfs_up_check() {
  local fetch="$1" out line
  UP_R_KIND=() UP_R_NAME=() UP_R_FROM=() UP_R_TO=() UP_R_DETAIL=() UP_R_BRINGS=()
  UP_WHY=""
  _anfs_up_libs
  ppm_anfs_how
  UP_HOW="$_PPM_ANFS_HOW" UP_BIN="$_ANFS_DISTRO_BIN" UP_FORMULAS=""
  anfs_installed_version; UP_HAVE="$REPLY" UP_AVAIL=""
  if [[ "$UP_HOW" == brew ]]; then
    _ppm_anfs_formulas; UP_FORMULAS="$REPLY"
    [[ ! -x "$PPM_ANFS_BREW/opt/$PPM_ANFS_KEG/bin/anfs" ]] || UP_BIN="$PPM_ANFS_BREW/opt/$PPM_ANFS_KEG/bin"
    if $fetch; then
      if _anfs_up_brew_owner; then
        anfs_run "brew update" -- brew update </dev/null || anfs_warn "brew update failed: the tap's formula is as Homebrew last saw it"
      else
        anfs_note "Homebrew is $UP_WHY: the tap's formula as it last saw it"
      fi
    fi
  fi
  _anfs_up_anfs "$fetch"
  _anfs_up_released "$fetch"
  _anfs_up_sources "$fetch"
  _anfs_up_packages
}

_anfs_up_libs() {
  declare -F anfs_record_lock >/dev/null || source "$_ANFS_LIB_DIR/record.sh"
  declare -F anfs_repo_fetch >/dev/null || source "$_ANFS_LIB_DIR/repo.sh"
  declare -F anfs_version_cmp >/dev/null || source "$_ANFS_LIB_DIR/version.sh"
  declare -F anfs_schedule_valid >/dev/null || source "$_ANFS_LIB_DIR/schedule.sh"
  declare -F ppm_anfs_how >/dev/null || source "${_ANFS_LIB_DIR%/anfs}/ppm/anfs.sh"
}

# True when this user owns the Homebrew at PPM_ANFS_BREW (or its owner is not known); else 1,
# "owned by <owner>" in UP_WHY
_anfs_up_brew_owner() {
  local owner dir="$PPM_ANFS_BREW/Homebrew"
  [[ -d "$dir" ]] || dir="$PPM_ANFS_BREW"
  owner=$(stat -f %Su "$dir" 2>/dev/null || stat -c %U "$dir" 2>/dev/null) || owner=""
  UP_WHY="owned by $owner"
  [[ -z "$owner" || "$owner" == "$(id -un)" ]]
}

_anfs_up_add() {
  UP_R_KIND+=("$1") UP_R_NAME+=("$2") UP_R_FROM+=("$3") UP_R_TO+=("$4") UP_R_DETAIL+=("$5") UP_R_BRINGS+=("${6:-}")
}

# anfs itself: the newest there is (ppm's anfs.sh: the tap as brew knows it, or the checkout's
# upstream after a fetch), and the release's notes
_anfs_up_anfs() {
  local fetch="$1" up out notes="" rev="" dir="" detail n
  UP_TAG="" UP_HOLD=""
  [[ -n "$UP_HOW" ]] || return 0
  _anfs_up_dev
  if [[ "$UP_HOW" == checkout && "$UP_DEV" == false ]]; then
    # off the development branch: releases only, the newest tag (after a fetch of the tags); until
    # one is newer than what runs, the core source stays where it is (held: not pulled)
    ! $fetch || anfs_run "git fetch --tags" -- git -C "$PPM_ANFS_ROOT" fetch -q --tags </dev/null ||
      anfs_warn "$_PPM_ANFS_SOURCE: git fetch --tags failed: its tags as last fetched"
    _anfs_up_release_tag "$PPM_ANFS_ROOT"
    if [[ -n "$REPLY" && -n "$UP_HAVE" && "$(anfs_version_cmp "${REPLY#v}" "$UP_HAVE")" == 1 ]]; then
      UP_TAG="$REPLY" UP_AVAIL="${REPLY#v}"
    else
      [[ "$UP_DEV_REF" == v[0-9]* ]] || UP_HOLD="$_PPM_ANFS_SOURCE"
      return 0
    fi
  elif [[ "$UP_HOW" == checkout ]] && ! $fetch; then
    # what is known: the upstream as the last fetch left it (ppm_anfs_available fetches)
    gitsrc_ref "$_PPM_ANFS_SOURCE"
    [[ -z "$REPLY" ]] || return 0
    up=$(git -C "$PPM_ANFS_ROOT" rev-parse -q --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) || up=""
    [[ -n "$up" ]] || up=origin/main
    out=$(git -C "$PPM_ANFS_ROOT" show "$up:distro/lib/anfs/VERSION" 2>/dev/null) || return 0
    UP_AVAIL="${out%%$'\n'*}"
  elif ppm_anfs_available; then
    UP_AVAIL="$REPLY"
  else
    anfs_debug "upgrade: anfs: $PPM_ANFS_WHY"
    return 0
  fi
  [[ -n "$UP_AVAIL" && -n "$UP_HAVE" && "$(anfs_version_cmp "$UP_AVAIL" "$UP_HAVE")" == 1 ]] || return 0
  # the notes: core's docs/releases/<major>-<minor>.md at the upstream (checkout) or the new tag
  n="${UP_AVAIL%%-*}"; n="${n%.*}"; n="${n//./-}"
  if [[ -n "$UP_TAG" ]]; then
    dir="$PPM_ANFS_ROOT" rev="$UP_TAG"
  elif [[ "$UP_HOW" == checkout ]]; then
    dir="$PPM_ANFS_ROOT"
    rev=$(git -C "$dir" rev-parse -q --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) || rev=origin/main
  else
    _ppm_anfs_core_source
    if [[ -n "$REPLY" ]]; then gitsrc_dir_reply "$REPLY"; dir="$REPLY"; rev="v$UP_AVAIL"; fi
  fi
  [[ -z "$dir" ]] || notes=$(git -C "$dir" show "$rev:docs/releases/$n.md" 2>/dev/null | grep '^- ' | sed 's/^- //') || notes=""
  if [[ -n "$notes" ]]; then
    detail="$(grep -c '' <<< "$notes") changes (docs/releases/$n.md)"
  else
    detail="its notes: docs/releases/$n.md"
  fi
  if [[ "$UP_HOW" == brew ]]; then detail="brew $UP_FORMULAS: $detail"
  elif [[ -n "$UP_TAG" ]]; then
    detail="$_PPM_ANFS_SOURCE at $UP_TAG: $detail"
    [[ "$UP_DEV_REF" == v[0-9]* ]] || detail+=", leaves ${UP_DEV_REF:-main}"
  else detail="$_PPM_ANFS_SOURCE: $detail"
  fi
  [[ ! -f "$UP_DIR/downloaded" || "$(cat "$UP_DIR/downloaded")" != "$UP_AVAIL" ]] || detail+=", downloaded"
  _anfs_up_add anfs anfs "$UP_HAVE" "$UP_AVAIL" "$detail" "$notes"
}

# Off the development branch, the other sources of anfs's own organisation (the core source's:
# its extensions, its own) follow its releases as the core source does (anfs-lje1i): each held at
# its newest release tag (v<X.Y.Z>, after a fetch of the tags; a ref of its own at a newer tag
# kept), moved to a newer one when there is one, never pulled at its default branch. The other
# organisations' sources follow their branch. Into UP_RTAG (<source> → the tag it moves to: a
# ready row each, the sources step sets its ref and checks it out) and UP_RHOLD (held where they
# are: not pulled). Usage: _anfs_up_released <fetch>
_anfs_up_released() {
  local fetch="$1" core json id path ref want head subj
  declare -gA UP_RTAG=()
  UP_RHOLD=()
  [[ -n "$UP_HOW" && "${UP_DEV:-}" == false ]] || return 0
  core="${_PPM_ANFS_SOURCE:-}"
  [[ -n "$core" ]] || { _ppm_anfs_core_source; core="$REPLY"; }
  [[ "$core" == */* ]] || return 0
  json=$("$_ANFS_DISTRO_BIN/anfs" source list --json </dev/null 2>/dev/null) || { anfs_warn "anfs source list failed: ${core%%/*}'s sources are not checked"; return 0; }
  while IFS=$'\t' read -r id path ref; do
    [[ "$id" == "${core%%/*}"/* && "$id" != "$core" ]] || continue
    head=$(git -C "$path" rev-parse -q --verify HEAD 2>/dev/null) || continue
    ! $fetch || anfs_run "git fetch --tags" -- git -C "$path" fetch -q --tags </dev/null ||
      anfs_warn "$id: git fetch --tags failed: its tags as last fetched"
    _anfs_up_release_tag "$path"; want="$REPLY"
    if [[ "$ref" == v[0-9]* ]] && { [[ -z "$want" ]] || [[ "$(anfs_version_cmp "${want#v}" "${ref#v}")" != 1 ]]; }; then want="$ref"; fi
    if [[ -z "$want" ]] || { [[ "$ref" == "$want" ]] && [[ "$(git -C "$path" rev-parse -q --verify "$want^{commit}" 2>/dev/null)" == "$head" ]]; }; then
      UP_RHOLD+=("$id")
      continue
    fi
    UP_RTAG[$id]="$want"
    subj=$(git -C "$path" log --format=%s "HEAD..$want" 2>/dev/null) || subj=""
    _anfs_up_add source "$id" "${ref:-$(git -C "$path" symbolic-ref -q --short HEAD 2>/dev/null || echo HEAD)}" "$want" "the release: development is false" "$subj"
  done < <(jq -r '.[] | [.source, .path, (.ref // "")] | @tsv' <<< "$json" 2>/dev/null)
}

# The sources behind their upstream (anfs source list [--fetch]): the commits' subjects
_anfs_up_sources() {
  local fetch="$1" json id behind path ref subj
  local -a args=(source list --json)
  ! $fetch || args+=(--fetch)
  json=$("$_ANFS_DISTRO_BIN/anfs" "${args[@]}" </dev/null 2>/dev/null) || { anfs_warn "anfs source list failed: the sources are not checked"; return 0; }
  while IFS=$'\t' read -r id behind path ref; do
    [[ -n "$id" && "$behind" =~ ^[0-9]+$ ]] && (( behind > 0 )) || continue
    # off the development branch the core source moves by release only: the anfs row's
    [[ "$id" != "$UP_HOLD" && ( -z "$UP_TAG" || "$id" != "$_PPM_ANFS_SOURCE" ) ]] || continue
    # and the organisation's other sources by its releases (_anfs_up_released)
    [[ -z "${UP_RTAG[$id]:-}" && " ${UP_RHOLD[*]:-} " != *" $id "* ]] || continue
    subj=$(git -C "$path" log --format=%s 'HEAD..@{upstream}' 2>/dev/null) || subj=""
    _anfs_up_add source "$id" "" "$behind commit$( ((behind == 1)) || echo s)" "${ref:+follows $ref}" "$subj"
  done < <(jq -r '.[] | [.source, (.behind // 0 | tostring), .path, (.ref // "")] | @tsv' <<< "$json" 2>/dev/null)
}

# What ppm upgrade would bring (ppm upgrade -n --json): its packages, and their software
_anfs_up_packages() {
  local json name from to kind pk
  json=$("$UP_BIN/ppm" upgrade -n --json </dev/null 2>/dev/null) || json=""
  [[ "$json" == \{* ]] || { anfs_warn "ppm upgrade -n gave no plan: the packages are not checked"; return 0; }
  while IFS=$'\t' read -r name from to; do
    [[ -n "$name" ]] && _anfs_up_add package "$name" "$from" "$to" ""
  done < <(jq -r '.packages[]? | [.package, (.version // ""), (.latest // "")] | @tsv' <<< "$json" 2>/dev/null)
  while IFS=$'\t' read -r name kind from to pk; do
    [[ -n "$name" ]] && _anfs_up_add "$kind" "$name" "$from" "$to" "$kind${pk:+, $pk}"
  done < <(jq -r '.software[]? | select(.status == "outdated") | [.software, .kind, (.version // ""), (.latest // ""), ((.packages // []) | join(" "))] | @tsv' <<< "$json" 2>/dev/null)
}

# What is ready, one line each (kind, name, from, to, detail), sorted: what the event and the
# notification compare
_anfs_up_ready_text() {
  local i
  for i in "${!UP_R_KIND[@]}"; do
    printf '%s\t%s\t%s\t%s\t%s\n' "${UP_R_KIND[$i]}" "${UP_R_NAME[$i]}" "${UP_R_FROM[$i]}" "${UP_R_TO[$i]}" "${UP_R_DETAIL[$i]}"
  done | LC_ALL=C sort
}

# After a check that fetched: the state kept, and a set not said before is upgrade.available
# (and told the person when <tell> and updates.notify say so). Usage: _anfs_up_record <tell>
_anfs_up_record() {
  local tell="$1" text sig said="" now n=${#UP_R_KIND[@]}
  mkdir -p -- "$UP_DIR"
  _anfs_up_now; now="$REPLY"
  printf '%s\n' "$now" > "$UP_CHECKED"
  text=$(_anfs_up_ready_text)
  anfs_write_atomic "$UP_READY" "$text${text:+$'\n'}" || printf '%s\n' "$text" > "$UP_READY"
  (( n > 0 )) || { rm -f -- "$UP_AVAILABLE"; return 0; }
  sig=$(cut -f1,2,4 <<< "$text")
  [[ ! -f "$UP_AVAILABLE" ]] || said=$(cat "$UP_AVAILABLE")
  [[ "$sig" != "$said" ]] || return 0
  printf '%s\n' "$sig" > "$UP_AVAILABLE"
  _anfs_up_event upgrade.available ready="$n" anfs="$UP_HAVE" to="${UP_AVAIL:-$UP_HAVE}"
  $tell && [[ "${UP_SET[notify]}" == true ]] || return 0
  _anfs_up_summary
  if _anfs_up_scheduled; then
    local s="$REPLY"
    _anfs_up_time "$UP_S_AT"
    _anfs_up_notify "Updates ready" "$s: installs in the window, $REPLY (anfs upgrade --cancel)"
  else
    _anfs_up_notify "Updates ready" "$REPLY: anfs upgrade, or anfs upgrade --tonight"
  fi
}

# Off the development branch, a release newer than what runs (the tick's): the core source's ref
# set to its tag, so the next pull (the upgrade's, when the person says) checks it out; what runs
# is not changed
_anfs_up_follow_tag() {
  [[ -n "${UP_TAG:-}" && "$UP_HOW" == checkout && -n "${_PPM_ANFS_SOURCE:-}" ]] || return 0
  gitsrc_ref "$_PPM_ANFS_SOURCE"
  [[ "$REPLY" != "$UP_TAG" ]] || return 0
  if "$_ANFS_DISTRO_BIN/anfs" source update "$_PPM_ANFS_SOURCE" "ref=$UP_TAG" </dev/null >/dev/null 2>&1; then
    _anfs_log upgrade "development: false: $_PPM_ANFS_SOURCE follows $UP_TAG (was ${REPLY:-its default branch}); the upgrade checks it out"
  else
    _anfs_log upgrade "development: false: could not set $_PPM_ANFS_SOURCE's ref to $UP_TAG"
  fi
}

# install: tonight (the tick's): a set not scheduled before is scheduled for the window, by
# updates.install; never installed at once. Once per set (UP_DIR/installs: the set it scheduled),
# so a set whose upgrade failed is not tried again each night. Usage: _anfs_up_auto <now>
_anfs_up_auto() {
  local sig done=""
  [[ "${UP_SET[install]}" == tonight ]] && (( ${#UP_R_KIND[@]} > 0 )) || return 0
  _anfs_up_scheduled && return 0
  sig=$(_anfs_up_ready_text | cut -f1,2,4)
  [[ ! -f "$UP_DIR/installs" ]] || done=$(cat "$UP_DIR/installs")
  [[ "$sig" != "$done" ]] || return 0
  if ! _anfs_up_updater_on; then
    _anfs_log upgrade "install: tonight, and no updater to run it (anfs/updater): nothing scheduled"
    return 0
  fi
  _anfs_up_schedule "$1" updates.install
  printf '%s\n' "$sig" > "$UP_DIR/installs"
  _anfs_up_time "$UP_W_AT"
  _anfs_log upgrade "install: tonight: the upgrade scheduled for the window, $REPLY"
}

# What is ready in a few words, into REPLY: "anfs 0.52.0, 2 sources, 3 packages"
_anfs_up_summary() {
  local i src=0 pkg=0 sw=0 out=""
  for i in "${!UP_R_KIND[@]}"; do
    case "${UP_R_KIND[$i]}" in
      anfs) out="anfs ${UP_R_TO[$i]}" ;;
      source) src=$((src + 1)) ;;
      package) pkg=$((pkg + 1)) ;;
      *) sw=$((sw + 1)) ;;
    esac
  done
  (( src == 0 )) || out+="${out:+, }$src source$( ((src == 1)) || echo s)"
  (( pkg == 0 )) || out+="${out:+, }$pkg package$( ((pkg == 1)) || echo s)"
  (( sw == 0 )) || out+="${out:+, }$sw software"
  REPLY="${out:-nothing}"
}

_anfs_up_notify() {
  "$_ANFS_DISTRO_BIN/anfs" notification send --group anfs-upgrade --from "anfs upgrade" "$1" "$2" </dev/null >/dev/null 2>&1 ||
    anfs_debug "upgrade: anfs notification send failed"
}

# download: true: what the upgrade needs, fetched ahead (brew fetch of anfs's formulas)
_anfs_up_download() {
  local i
  [[ "${UP_SET[download]}" == true && "$UP_HOW" == brew ]] || return 0
  for i in "${!UP_R_KIND[@]}"; do
    [[ "${UP_R_KIND[$i]}" == anfs ]] || continue
    local -a fs
    read -r -a fs <<< "$UP_FORMULAS"
    if anfs_run "brew fetch" -- brew fetch "${fs[@]}" </dev/null; then
      printf '%s\n' "$UP_AVAIL" > "$UP_DIR/downloaded"
      UP_R_DETAIL[$i]+=", downloaded"
    else
      anfs_warn "brew fetch $UP_FORMULAS failed: the upgrade downloads it"
    fi
  done
}

# --- the upgrade --------------------------------------------------------------------------------

# The run's snapshot (before.tsv): each source's commit and ref, each package's version, anfs's
_anfs_up_snapshot() {
  local json id path ref head
  {
    printf 'anfs\t%s\t%s\t%s\n' "${UP_HOW:--}" "$UP_HAVE" "$UP_FORMULAS"
    json=$("$UP_BIN/anfs" source list --json </dev/null 2>/dev/null) || json="[]"
    while IFS=$'\t' read -r id path ref; do
      [[ -n "$id" ]] || continue
      head=$(git -C "$path" rev-parse -q --verify HEAD 2>/dev/null) || continue
      printf 'source\t%s\t%s\t%s\t%s\n' "$id" "$path" "$head" "$ref"
    done < <(jq -r '.[] | [.source, .path, (.ref // "")] | @tsv' <<< "$json" 2>/dev/null)
    json=$("$UP_BIN/ppm" list --json </dev/null 2>/dev/null) || json="[]"
    jq -r '.[]? | select(.version != null) | ["package", .package, .version] | @tsv' <<< "$json" 2>/dev/null || true
  } > "$UP_BEFORE"
}

# The rows of what is ready and the steps an upgrade runs (the plan; under -n, nothing changes).
# A thing ready is an update row (kind: anfs, source, package, or the software's manager); a
# step a run row (kind step). The updater not on: its row is refused (a run would be)
_anfs_up_rows() {
  local h i any=false
  local -a names=(before updater brew sources packages health after)
  for i in "${!UP_R_KIND[@]}"; do names+=("${UP_R_NAME[$i]}"); done
  anfs_item_width "${names[@]}"
  for i in "${!UP_R_KIND[@]}"; do
    [[ "${UP_R_KIND[$i]}" != anfs ]] || any=true
    _anfs_up_row_detail "$i"
    anfs_change "${UP_R_NAME[$i]}" update plan "$REPLY" kind="${UP_R_KIND[$i]}"
  done
  h=$(anfs_callback_list anfs 2>/dev/null | awk -F'\t' '$5 == "" || (","$5",") ~ /,upgrade\.started,/ { print $2 ": " $4 }' | paste -sd ';' - | sed 's/;/; /g')
  anfs_change before run plan "upgrade.started: ${h:-no hooks}" kind=step
  if _anfs_up_updater_on; then
    anfs_change updater run plan "the steps below, every service down meanwhile (anfs service down --all --save; up --saved after)" kind=step
  else
    anfs_change updater run refused "nothing would run the steps: ppm install anfs/updater" kind=step
  fi
  if [[ "$UP_HOW" != brew ]]; then
    anfs_change brew skip plan "anfs runs from ${_PPM_ANFS_SOURCE:-a checkout}'s checkout, not Homebrew's" kind=step
  elif $any; then
    anfs_change brew run plan "brew upgrade $UP_FORMULAS, then the source core at v$UP_AVAIL" kind=step
  else
    anfs_change brew skip plan "anfs is current" kind=step
  fi
  anfs_change sources run plan "anfs source pull" kind=step
  anfs_change packages run plan "ppm upgrade" kind=step
  anfs_change health run plan "anfs, ppm and stm --version" kind=step
  h=$(anfs_callback_list anfs 2>/dev/null | awk -F'\t' '$5 == "" || (","$5",") ~ /,upgrade\.(completed|failed|rolled-back),/ { print $2 ": " $4 }' | paste -sd ';' - | sed 's/;/; /g')
  anfs_change after run plan "upgrade.completed (or .failed, .rolled-back): ${h:-no hooks}" kind=step
  _anfs_up_brings
}

# A ready row's detail, into REPLY: from → to, and what it is
_anfs_up_row_detail() {
  local i="$1"
  REPLY="${UP_R_FROM[$i]:+${UP_R_FROM[$i]} → }${UP_R_TO[$i]}"
  if [[ "${UP_R_KIND[$i]}" == package ]]; then REPLY+=" (package)"
  elif [[ -n "${UP_R_DETAIL[$i]}" ]]; then REPLY+=" (${UP_R_DETAIL[$i]})"
  fi
}

# What each thing ready brings, after the rows (the text's: its first lines; the JSON has anfs's
# notes in the result)
_anfs_up_brings() {
  local i b n nb=5
  anfs_json_on && return 0
  for i in "${!UP_R_KIND[@]}"; do
    [[ -n "${UP_R_BRINGS[$i]}" ]] || continue
    anfs_info ""
    anfs_info "${UP_R_NAME[$i]} brings:"
    n=0
    while IFS= read -r b; do
      [[ -n "$b" ]] || continue
      n=$((n + 1))
      (( n <= nb )) || continue
      anfs_info "  - $b"
    done <<< "${UP_R_BRINGS[$i]}"
    (( n <= nb )) || anfs_info "  … and $((n - nb)) more"
  done
}

# The state a ui reads with the rows (-n --json's result): the version, what is available, the
# last check, the upgrade scheduled and its put-offs, the last upgrade, anfs's notes
_anfs_up_result() {
  anfs_json_on || return 0
  local c="" sa="" su="" ls="" la="" lstep="" lerr="" notes="" i
  [[ ! -f "$UP_CHECKED" ]] || { _anfs_up_iso "$(cat "$UP_CHECKED")"; c="$REPLY"; }
  if _anfs_up_scheduled; then _anfs_up_iso "$UP_S_AT"; sa="$REPLY"; _anfs_up_iso "$UP_S_UNTIL"; su="$REPLY"; fi
  if [[ -s "$UP_LAST" ]]; then
    IFS=$'\t' read -r ls la lstep lerr < <(jq -r '[.status // "", .at // "", .step // "", .error // ""] | @tsv' "$UP_LAST" 2>/dev/null) || true
  fi
  for i in "${!UP_R_KIND[@]}"; do [[ "${UP_R_KIND[$i]}" != anfs ]] || notes="${UP_R_BRINGS[$i]}"; done
  anfs_result version "$UP_HAVE" available "$UP_AVAIL" ready# "${#UP_R_KIND[@]}" checked "$c" \
    scheduled "$sa" scheduled_until "$su" put_off# "${UP_S_PUT:-0}" \
    last "$ls" last_at "$la" last_step "$lstep" last_error "$lerr" notes[] "$notes"
}

# The upgrade, now, of what the check found (_anfs_up_check, then _anfs_up_record). <by>: person
# (anfs upgrade) or window (the timer). 0 handed to the updater (or nothing to do), 1 failed
_anfs_up_run() {
  local by="$1" start=$SECONDS run now
  _anfs_up_now; now="$REPLY"
  printf -v run 'u-%(%Y%m%dT%H%M%S)T' "$now"
  UP_RUN="$run" UP_BY="$by" UP_FAILED_STEP="" UP_ERR=""
  declare -gA UP_REF_MOVED=()
  UP_KEEP_CORE="" _UP_CORE_SRC="" UP_ROLLED=() UP_KEPT=() UP_WAY=()
  if (( ${#UP_R_KIND[@]} == 0 )); then
    rm -f -- "$UP_SCHEDULED"
    anfs_info "Nothing to upgrade: this host is up to date"
    return 0
  fi
  _anfs_up_summary
  anfs_info "Upgrading: $REPLY ($run)"
  _anfs_up_snapshot
  _anfs_up_event upgrade.started run="$run" by="$by" ready="${#UP_R_KIND[@]}" from="$UP_HAVE" to="${UP_AVAIL:-$UP_HAVE}"
  local _ANFS_RUN_DEFER=true
  anfs_item_width before updater brew sources packages health after
  _ANFS_CALLBACK_FAILED=0
  anfs_callback_invoke anfs upgrade.started "$run"
  if (( _ANFS_CALLBACK_FAILED > 0 )); then
    UP_ERR="the host is busy: $(_anfs_up_join "${_ANFS_CALLBACK_FAILED_NAMES[@]}") did not let it go on (said above; anfs logs anfs)"
    anfs_change before run failed "$UP_ERR: nothing was changed" kind=step
    _anfs_up_failed before "$UP_ERR" "$((SECONDS - start))"
    [[ "$UP_BY" != window ]] || return 0
    return 1
  fi
  anfs_change before run done "upgrade.started" kind=step
  _anfs_up_handover "$start"
}

# The steps handed to the updater: the run's state (run.env) and its plan, submitted. 0 handed
# (its run's id in UP_UPDATER_RUN), 1 refused (nothing was changed: upgrade.failed, step updater)
_anfs_up_handover() {
  local start="$1" a s out
  UP_ROLLED_BACK="" UP_UPDATER_RUN=""
  _anfs_up_now; UP_START="$REPLY"
  printf -v a '%q' "$UP_BIN/anfs"
  {
    printf '# anfs upgrade %s (by %s): written by anfs upgrade (lib/anfs/upgrade.sh), run by anfs-updater\n' "$UP_RUN" "$UP_BY"
    printf '[apply]\n'
    for s in brew sources packages health; do printf '%s __upgrade_step %s %s\n' "$a" "$s" "$UP_RUN"; done
    printf '\n[rollback]\n%s __upgrade_step rollback %s\n' "$a" "$UP_RUN"
    printf '\n[after]\n%s __upgrade_step after %s\n' "$a" "$UP_RUN"
  } > "$UP_PLAN"
  _anfs_up_state_save
  if ! out=$("$ANFS_UPDATER_BIN" submit "$UP_PLAN" </dev/null 2>&1); then
    UP_ERR="the updater did not take the plan: ${out##*$'\n'}"
    rm -f -- "$UP_RUN_ENV" "$UP_PLAN"
    anfs_change updater run failed "$UP_ERR" kind=step
    _anfs_up_failed updater "$UP_ERR" "$((SECONDS - start))"
    return 1
  fi
  # never saved again here: the run may have ended already (its after step removes run.env)
  UP_UPDATER_RUN="${out##*$'\n'}"
  anfs_change updater run done "handed: run $UP_UPDATER_RUN (anfs-updater follow $UP_UPDATER_RUN; anfs-updater status)" kind=step
}

# How the run handed to the updater ended (its [after], the services up again): completed, or
# failed (its way back done by the plan's rollback step); then run.env and the plan go
_anfs_up_after() {
  local failed="${UP_FAILED_STEP:-${ANFS_UPDATER_FAILED:-}}" secs to
  _anfs_up_now; secs=$(( REPLY - ${UP_START:-$REPLY} ))
  if [[ -n "$failed" ]]; then
    case "$failed" in
      down*) UP_ROLLED_BACK=nothing
        [[ -n "$UP_ERR" ]] || UP_ERR="the host is busy: the services did not come down (anfs service down --all --save: a package's save refused or failed, its log says which)" ;;
      record*) UP_ROLLED_BACK=nothing ;;
    esac
    _anfs_up_failed "${failed%% *}" "${UP_ERR:-the updater stopped at $failed (anfs-updater status)}" "$secs"
    rm -f -- "$UP_RUN_ENV" "$UP_PLAN"
    return 0
  fi
  anfs_installed_version "${UP_BIN%/bin}"
  to="${REPLY:-$UP_HAVE}"
  rm -f -- "$UP_SCHEDULED" "$UP_DIR/downloaded" "$UP_AVAILABLE"
  : > "$UP_READY"
  _anfs_up_last completed "" "" "" ""
  _anfs_up_event upgrade.completed run="$UP_RUN" from="$UP_HAVE" to="$to" seconds="$secs"
  anfs_callback_invoke anfs upgrade.completed "$UP_RUN"
  anfs_item after ran "upgrade.completed"
  anfs_summary "Upgraded: anfs ${to}"
  _anfs_up_log_path
  [[ "${UP_SET[notify]}" != true ]] || _anfs_up_notify "Updates installed" "anfs $to: the upgrade is done (its log: $REPLY)"
  rm -f -- "$UP_RUN_ENV" "$UP_PLAN"
}

_anfs_up_step_brew() {
  local i any=false keg new src ref
  for i in "${!UP_R_KIND[@]}"; do [[ "${UP_R_KIND[$i]}" != anfs ]] || any=true; done
  if [[ "$UP_HOW" != brew ]]; then
    anfs_item brew skipped "anfs runs from ${_PPM_ANFS_SOURCE:-a checkout}'s checkout, not Homebrew's"
    return 0
  fi
  $any || { anfs_item brew skipped "anfs is current"; return 0; }
  _anfs_up_brew_owner || { UP_ERR="Homebrew is $UP_WHY; ask them to run: brew upgrade $UP_FORMULAS"; anfs_item brew failed "$UP_ERR"; return 1; }
  local -a fs
  read -r -a fs <<< "$UP_FORMULAS"
  for i in "${fs[@]}"; do [[ "$i" != */*/* ]] || brew trust "${i%/*}" >/dev/null 2>&1 || true; done
  if ! anfs_run "brew upgrade" -- env HOMEBREW_NO_INSTALL_CLEANUP=1 brew upgrade "${fs[@]}" </dev/null; then
    UP_ERR="brew upgrade $UP_FORMULAS failed"
    anfs_item brew failed "$UP_ERR"
    return 1
  fi
  keg="$PPM_ANFS_BREW/opt/$PPM_ANFS_KEG"
  UP_BIN="$keg/bin"
  anfs_installed_version "$keg"; new="$REPLY"
  anfs_item brew upgraded "$UP_FORMULAS: ${UP_HAVE} → ${new:-?}"
  [[ -n "$new" && "$new" != "$UP_HAVE" ]] && UP_KEEP_CORE=1
  _ppm_anfs_core_source; src="$REPLY" _UP_CORE_SRC="$REPLY"
  [[ -n "$src" && -n "$new" ]] || return 0
  gitsrc_ref "$src"; ref="$REPLY"
  [[ -n "$ref" && "$ref" != "v$new" ]] || return 0
  if anfs_run "anfs source update" -- "$UP_BIN/anfs" source update "$src" "ref=v$new" </dev/null; then
    UP_REF_MOVED[$src]="$ref"
    anfs_item "$src" moved "$ref → v$new (the installed anfs's tag)"
  else
    UP_ERR="$src still follows $ref: anfs source update $src ref=v$new"
    anfs_item "$src" failed "$UP_ERR"
    return 1
  fi
}

_anfs_up_step_sources() {
  local kind id path head ref now n=0 br
  local -a pull=()
  # off the development branch: the core source to the release's tag (its ref, put back on a
  # failure), or, with none newer, held where it is: the other sources pulled
  if [[ -n "${UP_TAG:-}" && -n "${_PPM_ANFS_SOURCE:-}" ]]; then
    gitsrc_ref "$_PPM_ANFS_SOURCE"; ref="$REPLY"
    if [[ "$ref" != "$UP_TAG" ]]; then
      br=$(git -C "$PPM_ANFS_ROOT" symbolic-ref -q --short HEAD 2>/dev/null) || br=""
      if anfs_run "anfs source update" -- "$UP_BIN/anfs" source update "$_PPM_ANFS_SOURCE" "ref=$UP_TAG" </dev/null; then
        UP_REF_MOVED[$_PPM_ANFS_SOURCE]="${ref:-@branch:$br}"
        anfs_item "$_PPM_ANFS_SOURCE" moved "${ref:-${br:-its default branch}} → $UP_TAG (the release)"
      else
        UP_ERR="$_PPM_ANFS_SOURCE still follows ${ref:-its default branch}: anfs source update $_PPM_ANFS_SOURCE ref=$UP_TAG"
        anfs_item "$_PPM_ANFS_SOURCE" failed "$UP_ERR"
        return 1
      fi
    fi
  fi
  # the organisation's other sources to their release's tag (_anfs_up_released), as the core
  # source: the ref set (put back on a failure), checked out by the pull
  for id in ${UP_RTAG[@]+"${!UP_RTAG[@]}"}; do
    gitsrc_ref "$id"; ref="$REPLY"
    [[ "$ref" != "${UP_RTAG[$id]}" ]] || continue
    path=$(awk -F'\t' -v i="$id" '$1 == "source" && $2 == i { print $3 }' "$UP_BEFORE")
    br=$(git -C "${path:-/nonexistent}" symbolic-ref -q --short HEAD 2>/dev/null) || br=""
    if anfs_run "anfs source update" -- "$UP_BIN/anfs" source update "$id" "ref=${UP_RTAG[$id]}" </dev/null; then
      UP_REF_MOVED[$id]="${ref:-@branch:$br}"
      anfs_item "$id" moved "${ref:-${br:-its default branch}} → ${UP_RTAG[$id]} (the release)"
    else
      UP_ERR="$id still follows ${ref:-its default branch}: anfs source update $id ref=${UP_RTAG[$id]}"
      anfs_item "$id" failed "$UP_ERR"
      return 1
    fi
  done
  # held off the development branch (the core source with no newer release, the organisation's
  # others at theirs): not pulled, the rest are
  local -a held=(${UP_HOLD:+"$UP_HOLD"} ${UP_RHOLD[@]+"${UP_RHOLD[@]}"})
  if (( ${#held[@]} )); then
    while IFS=$'\t' read -r kind id path head ref; do
      [[ "$kind" == source && " ${held[*]} " != *" $id "* ]] && pull+=("$id")
    done < "$UP_BEFORE"
    for id in "${held[@]}"; do anfs_item "$id" held "off the development branch: it stays until a release is newer"; done
    (( ${#pull[@]} )) || { anfs_item sources current "no other source"; return 0; }
  fi
  if ! anfs_run "anfs source pull" -- "$UP_BIN/anfs" source pull ${pull[@]+"${pull[@]}"} </dev/null; then
    UP_ERR="anfs source pull failed"
    anfs_item sources failed "$UP_ERR"
    return 1
  fi
  while IFS=$'\t' read -r kind id path head ref; do
    [[ "$kind" == source ]] || continue
    now=$(git -C "$path" rev-parse -q --verify HEAD 2>/dev/null) || continue
    [[ "$now" != "$head" ]] || continue
    n=$((n + 1))
    anfs_item "$id" updated "${head:0:8} → ${now:0:8} ($(git -C "$path" rev-list --count "$head..$now" 2>/dev/null || echo "?") commits)"
  done < "$UP_BEFORE"
  (( n )) || anfs_item sources current "no source moved"
}

_anfs_up_step_packages() {
  if ! anfs_run "ppm upgrade" -- "$UP_BIN/ppm" upgrade </dev/null; then
    UP_ERR="ppm upgrade failed"
    anfs_item packages failed "$UP_ERR"
    return 1
  fi
  anfs_item packages upgraded "ppm upgrade"
}

_anfs_up_step_health() {
  local c v
  for c in anfs ppm stm; do
    if [[ ! -x "$UP_BIN/$c" ]] || ! anfs_run "$c --version" -- "$UP_BIN/$c" --version </dev/null; then
      UP_ERR="$c does not run after the upgrade ($UP_BIN/$c --version)"
      anfs_item health failed "$UP_ERR"
      return 1
    fi
  done
  anfs_installed_version "${UP_BIN%/bin}"; v="$REPLY"
  if [[ -n "$UP_HAVE" && -n "$v" && "$(anfs_version_cmp "$v" "$UP_HAVE")" == -1 ]]; then
    UP_ERR="anfs is $v after the upgrade, older than $UP_HAVE"
    anfs_item health failed "$UP_ERR"
    return 1
  fi
  anfs_item health ok "anfs ${v:-?}, ppm and stm run"
}

# A step failed: upgrade.failed, the way back (nothing to undo before the first step or the
# hand-over; done already when the updater's rollback ran it: UP_ROLLED_BACK), recorded, the
# after hooks. Usage: _anfs_up_failed <step> <error> <seconds>
_anfs_up_failed() {
  local step="$1" err="$2" secs="$3" outcome=upgrade.failed log
  _anfs_up_event upgrade.failed run="$UP_RUN" step="$step" error="$err" seconds="$secs"
  if [[ "$step" != before && "$step" != updater && -z "${UP_ROLLED_BACK:-}" ]]; then
    UP_ROLLED=() UP_KEPT=() UP_WAY=()
    _anfs_up_rollback
  fi
  if (( ${#UP_ROLLED[@]} )); then
    outcome=upgrade.rolled-back
    _anfs_up_event upgrade.rolled-back run="$UP_RUN" rolled="$(_anfs_up_join "${UP_ROLLED[@]}")" \
      kept="$(_anfs_up_join "${UP_KEPT[@]}")"
  fi
  # a busy host at the window (nothing changed): put off to the next night, counted
  if [[ "$UP_BY" == window && "$outcome" == upgrade.failed && ( "$step" == before || "$step" == down ) ]]; then
    _anfs_up_put_off "$step" "$err"
    return 0
  fi
  _anfs_up_last "${outcome#upgrade.}" "$step" "$err"
  anfs_callback_invoke anfs "$outcome" "$UP_RUN"
  anfs_item after ran "$outcome"
  anfs_summary "The upgrade failed at $step: $err"
  # a failure tells the person whatever notify says
  _anfs_up_log_path; log="$REPLY"
  if [[ "$outcome" == upgrade.rolled-back ]]; then
    _anfs_up_notify "Upgrade rolled back" "at $step: $err; put back: $(_anfs_up_join "${UP_ROLLED[@]}") (its log: $log)"
  else
    _anfs_up_notify "Upgrade failed" "at $step: $err (its log: $log)"
  fi
  local w
  (( ${#UP_WAY[@]} == 0 )) || for w in "${UP_WAY[@]}"; do anfs_next "$w"; done
}

# The upgrade at the window found the host busy (a before hook, or the services' drain): nothing
# changed; it is put off to the next window, counted in scheduled (the ui says why after three),
# and the after hooks are told (what they paused goes on). Usage: _anfs_up_put_off <step> <error>
_anfs_up_put_off() {
  local step="$1" err="$2" n
  n=$(( ${UP_S_PUT:-0} + 1 ))
  _anfs_up_now
  _anfs_up_schedule "$REPLY" "${UP_S_BY:-window}" "$n"
  _anfs_up_time "$UP_W_AT"
  _anfs_up_last put-off "$step" "$err"
  anfs_callback_invoke anfs upgrade.failed "$UP_RUN"
  anfs_item after ran "upgrade.failed (put off)"
  anfs_summary "The upgrade is put off to $REPLY ($n time$( ((n == 1)) || echo s)): $err"
  _anfs_log upgrade "put off to $REPLY ($n): $err"
  [[ "${UP_SET[notify]}" != true ]] || _anfs_up_notify "Upgrade put off" "$err; it tries again $REPLY (put off $n time$( ((n == 1)) || echo s))"
}

# The run's log, into REPLY (~ form): the updater's for a run it had (ANFS_UPDATER_RUN, in its
# [after]), else anfs's own (anfs logs anfs)
_anfs_up_log_path() {
  if [[ -n "${ANFS_UPDATER_RUN:-}" ]]; then REPLY="${XDG_STATE_HOME:-$HOME/.local/state}/anfs-updater/runs/$ANFS_UPDATER_RUN.log"
  else REPLY="${ANFS_STATE_HOME:-${XDG_STATE_HOME:-$HOME/.local/state}/anfs}/anfs.log"
  fi
  REPLY=$(anfs_display "$REPLY")
}

_anfs_up_join() { local IFS=,; printf '%s' "$*"; }

# The way back: each source that moved back to its commit, then each package whose version
# changed installed again; Homebrew's formulas (and the source core with them) stay. UP_ROLLED,
# UP_KEPT (what), UP_WAY (the commands for what stayed)
_anfs_up_rollback() {
  local kind id path head ref now f name ver json
  local -a pkgs=()
  local -A before_v=()
  while IFS=$'\t' read -r kind id path head ref; do
    case "$kind" in
      package) before_v[$id]="$path" ;;
      source)
        now=$(git -C "$path" rev-parse -q --verify HEAD 2>/dev/null) || continue
        [[ "$now" != "$head" || -n "${UP_REF_MOVED[$id]:-}" ]] || continue
        if [[ "$id" == "${_UP_CORE_SRC:-}" && -n "$UP_KEEP_CORE" ]]; then
          UP_KEPT+=("$id")
          anfs_item "$id" kept "at the installed anfs's tag (Homebrew's anfs stays)"
        elif [[ "${UP_REF_MOVED[$id]:-}" == @branch:* ]]; then
          # it was on its default branch: the ref off, the branch checked out again at its commit
          local b="${UP_REF_MOVED[$id]#@branch:}"
          if anfs_run "anfs source update" -- "$UP_BIN/anfs" source update "$id" ref= </dev/null &&
             { [[ -z "$b" ]] || git -C "$path" checkout -q "$b" >/dev/null 2>&1; } &&
             git -C "$path" reset -q --keep "$head" >/dev/null 2>&1; then
            UP_ROLLED+=("$id"); anfs_item "$id" "rolled back" "follows ${b:-its default branch} again, at ${head:0:8}"
          else
            UP_KEPT+=("$id"); UP_WAY+=("anfs source update $id ref= && git -C $(anfs_display "$path") checkout ${b:-main}")
            anfs_item "$id" kept "could not put its default branch back"
          fi
        elif [[ -n "${UP_REF_MOVED[$id]:-}" ]]; then
          if anfs_run "anfs source update" -- "$UP_BIN/anfs" source update "$id" "ref=${UP_REF_MOVED[$id]}" </dev/null &&
             anfs_run "anfs source pull" -- "$UP_BIN/anfs" source pull "$id" </dev/null; then
            UP_ROLLED+=("$id"); anfs_item "$id" "rolled back" "follows ${UP_REF_MOVED[$id]} again"
          else
            UP_KEPT+=("$id"); UP_WAY+=("anfs source update $id ref=${UP_REF_MOVED[$id]} && anfs source pull $id")
            anfs_item "$id" kept "could not set its ref back to ${UP_REF_MOVED[$id]}"
          fi
        elif [[ -z "$(git -C "$path" status --porcelain --untracked-files=no 2>/dev/null)" ]] &&
             git -C "$path" reset -q --keep "$head" >/dev/null 2>&1; then
          UP_ROLLED+=("$id"); anfs_item "$id" "rolled back" "${now:0:8} → ${head:0:8}"
        else
          UP_KEPT+=("$id"); UP_WAY+=("git -C $(anfs_display "$path") reset --keep ${head:0:12}")
          anfs_item "$id" kept "it has changes of its own: back by hand"
        fi ;;
    esac
  done < "$UP_BEFORE"
  # the packages whose version moved, from the sources as they are again
  json=$("$UP_BIN/ppm" list --json </dev/null 2>/dev/null) || json="[]"
  while IFS=$'\t' read -r name ver; do
    [[ -n "$name" && -n "${before_v[$name]:-}" && "${before_v[$name]}" != "$ver" ]] && pkgs+=("$name")
  done < <(jq -r '.[]? | select(.version != null) | [.package, .version] | @tsv' <<< "$json" 2>/dev/null)
  if (( ${#pkgs[@]} )); then
    if anfs_run "ppm install -r" -- "$UP_BIN/ppm" install -r "${pkgs[@]}" </dev/null; then
      for name in "${pkgs[@]}"; do UP_ROLLED+=("$name"); anfs_item "$name" "rolled back" "${before_v[$name]}"; done
    else
      for name in "${pkgs[@]}"; do UP_KEPT+=("$name"); done
      UP_WAY+=("ppm install -r ${pkgs[*]}")
      anfs_item packages kept "ppm install -r ${pkgs[*]} failed"
    fi
  fi
  if [[ -n "$UP_KEEP_CORE" ]]; then
    for f in $UP_FORMULAS; do UP_KEPT+=("$f"); done
    anfs_item brew kept "Homebrew has no way back: $UP_FORMULAS stay (the old kegs are kept: brew cleanup was not run)"
  fi
}

# last.json: the last upgrade. Usage: _anfs_up_last <status> <step> <error>
_anfs_up_last() {
  local at
  _anfs_up_now; _anfs_up_iso "$REPLY"; at="$REPLY"
  local IFS=$'\n'
  jq -nc --arg run "$UP_RUN" --arg status "$1" --arg at "$at" --arg by "$UP_BY" --arg step "${2:-}" \
    --arg error "${3:-}" --arg from "$UP_HAVE" \
    --arg rolled "${UP_ROLLED[*]:-}" --arg kept "${UP_KEPT[*]:-}" --arg way "${UP_WAY[*]:-}" \
    '{run: $run, status: $status, at: $at, by: $by, from: $from,
      step: (if $step == "" then null else $step end), error: (if $error == "" then null else $error end),
      rolled: ($rolled | split("\n") | map(select(. != ""))), kept: ($kept | split("\n") | map(select(. != ""))),
      way_back: ($way | split("\n") | map(select(. != "")))}' > "$UP_LAST.tmp" && mv -f -- "$UP_LAST.tmp" "$UP_LAST"
}

# --- the commands -------------------------------------------------------------------------------

# The check that fetches (brew update, git fetch), the download when allowed, the state kept; <tell>:
# the person told of a new set (the tick's). What anfs upgrade -n --fetch and the tick run
_anfs_up_fetch() {
  _anfs_up_check true
  _anfs_up_download
  _anfs_up_record "$1"
}

cmd_upgrade() {
  local tonight=${CLI_OPT[tonight]:-false} cancel=${CLI_OPT[cancel]:-false} fetch=${CLI_OPT[fetch]:-false}
  local rc=0 summary
  if $tonight && $cancel; then cli_usage_err "--tonight or --cancel: one at a time"; fi
  if anfs_dry_run && { $tonight || $cancel; }; then cli_usage_err "-n goes alone, or with --fetch"; fi
  if $fetch && { $tonight || $cancel; }; then cli_usage_err "--fetch goes alone, or with -n"; fi
  _anfs_up_paths
  anfs_updates_read || true
  if $cancel; then
    if _anfs_up_scheduled; then
      _anfs_up_time "$UP_S_AT"
      rm -f -- "$UP_SCHEDULED"
      anfs_change upgrade remove done "the one scheduled for the window, $REPLY"
      anfs_changes_end "Dropped the upgrade scheduled" "anfs upgrade --tonight"
    else
      anfs_change upgrade skip done "none is scheduled"
      anfs_changes_end "Nothing to do"
    fi
    return 0
  fi
  mkdir -p -- "$UP_DIR"
  if ! anfs_dry_run; then
    ! _anfs_up_handed || anfs_fail_next 75 "anfs-updater status" "an upgrade is with the updater (run $REPLY): it ends first"
    _anfs_up_updater_on || anfs_fail_next 69 "ppm install anfs/updater" "nothing would run it: the updater (anfs/updater) is not installed"
  fi
  if $tonight; then
    _anfs_up_timer_on || anfs_fail_next 69 "ppm install anfs/updates" "nothing would run it: the timer (anfs/updates) is not installed"
    _anfs_up_now
    _anfs_up_schedule "$REPLY" "${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
    _anfs_up_time "$UP_W_AT"
    anfs_change upgrade create done "scheduled: $REPLY, once (the window ${UP_SET[window]})"
    anfs_changes_end "Scheduled the upgrade for the window, $REPLY" "anfs upgrade --cancel"
    return 0
  fi
  # -n: what is known (--fetch: checked first); else checked, as the upgrade needs
  if anfs_dry_run && ! $fetch; then _anfs_up_check false
  else
    anfs_record_lock "$UP_LOCK" 1 || anfs_fail 75 "an upgrade is running (${_ANFS_LOCK_WHY:-its lock: $(anfs_display "$UP_LOCK")})"
    _anfs_up_fetch false
    anfs_record_unlock "$UP_LOCK"
  fi
  _anfs_up_scheduled || true
  if (( ${#UP_R_KIND[@]} == 0 )); then
    _anfs_up_result
    if [[ -f "$UP_CHECKED" ]]; then _anfs_up_time "$(cat "$UP_CHECKED")"; summary="Nothing to upgrade: this host is up to date (checked $REPLY)"
    else summary="Nothing to upgrade: this host is up to date"
    fi
    anfs_changes_end "$summary" "$(anfs_dry_run && echo "anfs upgrade -n --fetch")"
    return 0
  fi
  _anfs_up_rows
  _anfs_up_result
  _anfs_up_summary; summary="$REPLY"
  if anfs_dry_run; then
    _anfs_up_now; _anfs_up_window "$REPLY"; _anfs_up_time "$UP_W_AT"
    anfs_changes_end "Would upgrade: $summary" "anfs upgrade   # or anfs upgrade --tonight: in the window, $REPLY"
    return
  fi
  anfs_changes_plan "Would upgrade: $summary" "the upgrade: $summary, every service down meanwhile" "Upgrade now?"
  anfs_record_lock "$UP_LOCK" 1 || anfs_fail 75 "an upgrade is running (${_ANFS_LOCK_WHY:-its lock: $(anfs_display "$UP_LOCK")})"
  UP_UPDATER_RUN=""
  _anfs_up_run person || rc=$?
  anfs_record_unlock "$UP_LOCK"
  # the run with the updater: its log to its end, its exit (under --json: its id, to follow)
  if [[ -n "$UP_UPDATER_RUN" ]]; then
    if anfs_json_on; then anfs_result run "$UP_RUN" updater_run "$UP_UPDATER_RUN"
    else "$ANFS_UPDATER_BIN" follow "$UP_UPDATER_RUN" </dev/null || rc=$?
    fi
  fi
  return "$rc"
}

# A step of a run handed to the updater (its plan's lines): brew, sources, packages, health (0
# done, 1 failed: the updater stops there), rollback (the way back), after (how it ended: the
# events, last.json, the after hooks). The run's state from run.env, kept again after the step.
# Usage: anfs __upgrade_step <step> <run>
cmd___upgrade_step() {
  local step="${1:-}" run="${2:-}" rc=0
  [[ -n "$step" && -n "$run" ]] || cli_usage_err "usage: anfs __upgrade_step <step> <run>"
  _anfs_up_paths
  anfs_updates_read || true
  [[ -f "$UP_RUN_ENV" ]] || anfs_fail 69 "no upgrade is with the updater ($(anfs_display "$UP_RUN_ENV") is not there)"
  declare -gA UP_REF_MOVED=() UP_RTAG=()
  # shellcheck source=/dev/null # the run's own state, written by _anfs_up_state_save
  source "$UP_RUN_ENV"
  [[ "$UP_RUN" == "$run" ]] || anfs_fail 65 "the upgrade with the updater is $UP_RUN, not $run"
  ppm_anfs_how
  anfs_item_width before brew sources packages health after
  case "$step" in
    brew|sources|packages|health)
      "_anfs_up_step_$step" || { rc=1; UP_FAILED_STEP="$step"; } ;;
    rollback)
      [[ -n "$UP_FAILED_STEP" ]] || UP_FAILED_STEP="${ANFS_UPDATER_FAILED:-updater}"
      UP_ROLLED=() UP_KEPT=() UP_WAY=()
      _anfs_up_rollback
      UP_ROLLED_BACK=yes ;;
    after) _anfs_up_after; return 0 ;;
    *) cli_usage_err "no step $step (brew, sources, packages, health, rollback, after)" ;;
  esac
  _anfs_up_state_save
  return "$rc"
}

# The timer's (anfs/updates): a scheduled upgrade whose window has come runs (a window missed
# moves to the next night); else, when updates.check is due, the check, the download, and
# the person told of what is new. An upgrade running: nothing
cmd___upgrade_tick() {
  local now last=0 rc=0
  _anfs_up_paths
  anfs_updates_read || true
  mkdir -p -- "$UP_DIR"
  anfs_record_lock "$UP_LOCK" 1 || { anfs_debug "upgrade tick: an upgrade is running"; return 0; }
  if _anfs_up_handed; then
    anfs_debug "upgrade tick: upgrade $REPLY is with the updater"
    anfs_record_unlock "$UP_LOCK"
    return 0
  fi
  _anfs_up_now; now="$REPLY"
  if _anfs_up_scheduled && (( now >= UP_S_AT )); then
    if (( now < UP_S_UNTIL )) && ! _anfs_up_updater_on; then
      _anfs_log upgrade "the window has come, and no updater to run it (anfs/updater): the upgrade scheduled dropped"
      rm -f -- "$UP_SCHEDULED"
      [[ "${UP_SET[notify]}" != true ]] || _anfs_up_notify "Upgrade not run" "nothing ran it: ppm install anfs/updater, then anfs upgrade --tonight"
      anfs_record_unlock "$UP_LOCK"
      return 0
    fi
    if (( now < UP_S_UNTIL )); then
      _anfs_log upgrade "the window has come: upgrading (scheduled by $UP_S_BY)"
      _anfs_up_fetch false
      rm -f -- "$UP_SCHEDULED"
      _anfs_up_run window || rc=$?
      anfs_record_unlock "$UP_LOCK"
      return "$rc"
    fi
    _anfs_up_schedule "$now" "$UP_S_BY" "$UP_S_PUT"
    _anfs_up_time "$UP_W_AT"
    _anfs_log upgrade "the window was missed (the host asleep?): moved to $REPLY"
  fi
  [[ ! -f "$UP_CHECKED" ]] || last=$(cat "$UP_CHECKED" 2>/dev/null) || last=0
  [[ "$last" =~ ^[0-9]+$ ]] || last=0
  # the check: anfs upgrade -n --fetch's; with install: tonight a new set scheduled first, so
  # the person is told when it installs
  if anfs_schedule_due "${UP_SET[schedule]}" "$now" "$last"; then
    _anfs_up_check true
    _anfs_up_download
    _anfs_up_follow_tag
    _anfs_up_auto "$now"
    _anfs_up_record true
  fi
  anfs_record_unlock "$UP_LOCK"
}
