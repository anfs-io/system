#!/usr/bin/env bash
# anfs: the care of a machine (anfs-c1d9b): `anfs upgrade`, what is ready and what it brings, and
# the upgrade itself, only when the person says. Core owns it, because a machine with core alone
# (ppm for a person's own packages) needs upgrades too; each layer above adds its part through
# core's callbacks (lib/anfs/callbacks.sh), and core names none of them.
#
# Like macOS (the person, 2026-12-23): the machine tells the person an update is ready and what
# it brings, downloads it ahead when the policy allows, and installs only when the person says:
# now (--now), or in the window tonight (--tonight, once). It never installs on its own.
#
# THE POLICY: `updates:` in machine.yml (~/.config/anfs/machine.yml, this machine's file), merged
# over core's defaults through layers.sh (`anfs upgrade --policy` shows each value's layer; with
# fleet, the organisation's source is a layer between them: anfs-ewjz8). Every key is optional;
# a value that is not valid is warned about and its default used (the safe one):
#
#   updates:
#     check: daily       how often the timer (anfs/updates) looks: never, hourly, daily, weekly,
#                        or a schedule (lib/anfs/schedule.sh: every <n>m|h|d, daily HH:MM,
#                        weekly <day> HH:MM). Default daily: looking changes nothing installed
#     download: false    fetch what the upgrade needs ahead (brew fetch of anfs's formulas), so
#                        the upgrade itself is quick. Default false: no traffic unasked
#     window: "03:00"    when --tonight runs it, local time: HH:MM (two hours from it), or
#                        HH:MM-HH:MM. A window missed (the machine asleep) moves to the next night
#     notify: true       tell the person (anfs notification send) when something new is ready, and how a
#                        scheduled upgrade ended. Default true
#
#   anfs upgrade --set check=weekly --set download=true   writes them (an empty value: the default)
#
# THE CHECK (`anfs upgrade`): fetches, then lists what is ready, each with what it brings:
#   anfs     the installed anfs against the newest there is: Homebrew's tap (brew update first,
#            when this user owns Homebrew) or, from a checkout, its upstream's VERSION; what
#            it brings is the release's notes (core's docs/releases/<major>-<minor>.md)
#   source   each source behind its upstream (anfs source list --fetch), the commits' subjects
#   package  what `ppm upgrade -n` says waits: packages, and the software they brought
# What is ready is kept ($ANFS_STATE_HOME/upgrade/ready.tsv); a new set is the event
# upgrade.available. With download: true, the formulas are fetched too.
#
# THE UPGRADE (--now; --tonight runs the same in the window, through the timer), in this order:
#   before   upgrade.started: the event, then the callback (the layers' before hooks: anfs/agm's
#            pauses dispatch and waits for the running work). A hook that fails stops the upgrade
#            before anything changed (upgrade.failed, step before)
#   updater  the rest is handed to the updater (anfs/updater, anfs-zv09d; its copy at the paths
#            register's lib.updater, ~/.local/lib/anfs/updater/anfs-updater, outside every
#            source and never moved by anfs migrate, so no step changes the program that runs
#            them): a plan of the steps below, each `anfs __upgrade_step <step> <run>`, the
#            run's state between them in run.env. It brings every service down first (anfs
#            service down --all --save: agents' sessions saved and stopped), runs the steps, brings back what ran (anfs service up --saved), and after
#            a failure the way back, the services down meanwhile; a reboot in the middle is put
#            back at its next start. --now follows its log to the end; the timer's tick hands it
#            over and is done. Without the updater --now and --tonight are refused (69)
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
# line.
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
# THE TIMER is the package anfs/updates (its own, so it is shown and its remove takes it away):
# every _ANFS_UPGRADE_TICK seconds it runs `anfs __upgrade_tick`: a scheduled upgrade whose window
# has come runs; else, when the policy's check is due, the check (and download), and the person is
# told when what is ready is new. Without it nothing looks and --tonight is refused.
#
# State: $ANFS_STATE_HOME/upgrade/: checked (epoch of the last check), ready.tsv (kind, name,
# from, to, detail), available (the last set an event and a notification said), scheduled (at,
# until, by: epochs), before.tsv (the run's snapshot), last.json (the last upgrade), lock; while
# the updater has the run: run.env (its state: declare -p of _ANFS_UP_STATE) and plan (the plan
# handed), both gone at its end.
#
# Functions only, the bash floor. Needs paths.sh, log.sh, cli.sh, sources.sh (anfs sources them);
# loads layers.sh, schedule.sh, repo.sh, version.sh and ppm's anfs.sh when a command needs them.

_ANFS_UPGRADE_TICK=900
# The timer anfs/updates installs (lib/anfs/service.sh's timer spec)
declare -gA _ANFS_UPGRADE_TIMER=(
  [label]=io.anfs.updates [unit]=anfs-updates.service [by]=anfs/updates [every]=$_ANFS_UPGRADE_TICK
  [desc]="anfs's updates: checks per machine.yml's updates:, runs an upgrade scheduled for its window"
)
_ANFS_UP_KEYS="check download window notify"
_ANFS_UP_DEFAULTS=(check '"daily"' download false window '"03:00"' notify true)
# The updater (anfs/updater): its runner, the copy at the paths register's lib.updater, which anfs
# migrate never moves (anfs-3zpg1). ANFS_UPDATER_BIN set: a test's stub
if [[ -z "${ANFS_UPDATER_BIN:-}" ]]; then
  if anfs_path_reply updater lib; then ANFS_UPDATER_BIN="$REPLY/anfs-updater"
  else anfs_base_dir lib; ANFS_UPDATER_BIN="$REPLY/updater/anfs-updater"
  fi
fi
# What a run handed to the updater keeps between its steps (run.env)
_ANFS_UP_STATE=(UP_RUN UP_BY UP_START UP_HOW UP_HAVE UP_AVAIL UP_BIN UP_FORMULAS UP_R_KIND
  UP_REF_MOVED UP_KEEP_CORE _UP_CORE_SRC UP_FAILED_STEP UP_ERR UP_ROLLED UP_KEPT UP_WAY UP_ROLLED_BACK)
_ANFS_UP_WINDOW_RE='^([01][0-9]|2[0-3]):([0-5][0-9])(-([01][0-9]|2[0-3]):([0-5][0-9]))?$'

anfs_upgrade_cli() {
  cli_cmd upgrade "What is ready to upgrade, and the upgrade when you say

What is ready to upgrade on this machine and what each brings, after a
fetch: anfs itself (Homebrew's tap, or a checkout's upstream; the
release's notes), the sources behind their upstream, the packages and
software ppm upgrade would bring. Nothing is installed unless you say:
--now upgrades (before hooks, then the updater, anfs/updater, with every
service down: brew where anfs is Homebrew's, anfs source pull, ppm
upgrade, a health check; on a failure the way back; the services up
again, after hooks), --tonight once in the policy's window (the timer,
anfs/updates, runs it). -n says what --now would do. The policy
is machine.yml's updates: (check, download, window, notify): --policy
shows it with each value's layer, --set writes it" \
    --opt "--now: Upgrade now" \
    --opt "--tonight: Upgrade once, in tonight's window (the timer runs it)" \
    --opt "--cancel: Drop the upgrade --tonight scheduled" \
    --opt "-n --dry-run: Say what --now would do, from what is known: fetch and change nothing" \
    --opt "--policy: The policy, each value with the layer it comes from" \
    --opt "--set KEY=VALUE...: Set a key of the policy in machine.yml (an empty value: the default)" \
    --example "anfs upgrade              # what is ready, and what it brings" \
    --example "anfs upgrade --tonight    # once, in the window" \
    --example "anfs upgrade --set download=true" \
    --result records --changes
}

# --- the policy ---------------------------------------------------------------------------------

# The policy into UP_POL[<key>] (check as a schedule.sh schedule in UP_POL[schedule]), each
# value's layer in UP_POL_FROM[<key>]; a value that is not valid is warned about (once) and its
# default used, the warning in UP_POL_BAD[<key>]. 1 when machine.yml cannot be read (defaults used)
anfs_upgrade_policy() {
  declare -gA UP_POL=() UP_POL_FROM=() UP_POL_BAD=()
  local m="{}" k v t rc=0 extra
  declare -F anfs_layers_reset >/dev/null || source "$_ANFS_LIB_DIR/layers.sh"
  declare -F anfs_schedule_valid >/dev/null || source "$_ANFS_LIB_DIR/schedule.sh"
  if [[ -f "$_ANFS_MACHINE_FILE" ]]; then
    if ! m=$(yq -o json -I0 '.updates // {}' "$_ANFS_MACHINE_FILE" 2>/dev/null); then
      _anfs_up_warn_once file "$(anfs_display "$_ANFS_MACHINE_FILE") cannot be read: the update policy's defaults are used"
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
    v="${dflt[$k]}" UP_POL_FROM[$k]=default
    if anfs_layers_get ".updates.$k"; then
      UP_POL_FROM[$k]="${_ANFS_LAYERS_FROM:-default}"
      v="$REPLY"
      [[ "$v" != \"*\" ]] || { v="${v#\"}"; v="${v%\"}"; }
    fi
    if ! _anfs_up_valid "$k" "$v"; then
      UP_POL_BAD[$k]="updates.$k: $v is not $REPLY; the default ($(_anfs_up_said "${dflt[$k]}")) is used"
      _anfs_up_warn_once "$k" "$(anfs_display "$_ANFS_MACHINE_FILE") ${UP_POL_BAD[$k]}"
      v="${dflt[$k]}" UP_POL_FROM[$k]=default
    fi
    UP_POL[$k]="$v"
  done
  case "${UP_POL[check]}" in
    never|none) UP_POL[schedule]=none ;;
    hourly) UP_POL[schedule]="every 1h" ;;
    daily) UP_POL[schedule]="every 1d" ;;
    weekly) UP_POL[schedule]="every 7d" ;;
    *) UP_POL[schedule]="${UP_POL[check]}" ;;
  esac
  return "$rc"
}

_anfs_up_keys_said() { local k="${_ANFS_UP_KEYS// /, }"; printf '%s' "${k%, *} and ${k##*, }"; }
_anfs_up_said() { [[ "$1" =~ ^[a-z0-9]+$ ]] && printf '%s' "$1" || printf '"%s"' "$1"; }

# A warning once per process (a tick reads the policy more than once)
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
    download|notify) REPLY="true or false"; [[ "$v" == true || "$v" == false ]] ;;
    window) REPLY="HH:MM or HH:MM-HH:MM"; [[ "$v" =~ $_ANFS_UP_WINDOW_RE ]] ;;
    *) REPLY="a key of updates: ($(_anfs_up_keys_said))"; return 1 ;;
  esac
}

# --policy: the merged view as YAML, each value's layer a comment (--json: layers.sh's)
_anfs_up_policy_show() {
  anfs_upgrade_policy || true
  if anfs_json_on; then anfs_layers_json; return 0; fi
  anfs_layers_yaml
  local k
  for k in $_ANFS_UP_KEYS; do [[ -z "${UP_POL_BAD[$k]:-}" ]] || anfs_note "${UP_POL_BAD[$k]}"; done
}

# --set KEY=VALUE...: each checked first (none written when one is not valid), then written into
# machine.yml's updates: (an empty value takes the key off; an empty updates: goes)
_anfs_up_policy_set() {
  local line k v expr
  local -a ks=() vs=()
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *=* ]] || cli_usage_err "--set takes KEY=VALUE: $line"
    k="${line%%=*}" v="${line#*=}"
    [[ " $_ANFS_UP_KEYS " == *" $k "* ]] || cli_usage_err "--set: updates: has no $k (its keys: $(_anfs_up_keys_said))"
    declare -F anfs_schedule_valid >/dev/null || source "$_ANFS_LIB_DIR/schedule.sh"
    [[ -z "$v" ]] || _anfs_up_valid "$k" "$v" || cli_usage_err "--set $k: $v is not $REPLY"
    ks+=("$k") vs+=("$v")
  done <<< "${CLI_OPT[set]}"
  [[ -f "$_ANFS_MACHINE_FILE" ]] || { mkdir -p -- "${_ANFS_MACHINE_FILE%/*}"; printf 'organizations: {}\n' > "$_ANFS_MACHINE_FILE"; }
  local i
  for i in "${!ks[@]}"; do
    k="${ks[$i]}" v="${vs[$i]}"
    if [[ -z "$v" ]]; then expr='del(.updates[strenv(K)]) | (if (.updates | length) == 0 then del(.updates) else . end)'
    elif [[ "$k" == download || "$k" == notify ]]; then expr='.updates[strenv(K)] = (strenv(V) == "true")'
    else expr='.updates[strenv(K)] = strenv(V)'
    fi
    K="$k" V="$v" _gitsrc_list_edit "$_ANFS_MACHINE_FILE" "$expr" || anfs_die "could not write $(anfs_display "$_ANFS_MACHINE_FILE")"
    if [[ -z "$v" ]]; then anfs_item "$k" reset "the default (machine.yml's updates: has it no more)"
    else anfs_item "$k" set "$v"
    fi
  done
}

# --- state --------------------------------------------------------------------------------------

# No locale in the environment (a launchd agent's or a systemd unit's, env -i): LANG=C, which is
# what an unset one means. Homebrew's bash 5.3 on macOS segfaults, now and then, in a subshell
# whose function unwinds a `local LC_ALL=C` with neither set (anfs_version_cmp in $(...): an
# empty answer)
_anfs_up_locale() { [[ -n "${LANG:-}${LC_ALL:-}" ]] || export LANG=C; }

_anfs_up_paths() {
  _anfs_up_locale
  UP_DIR="$ANFS_STATE_HOME/upgrade"
  UP_READY="$UP_DIR/ready.tsv" UP_CHECKED="$UP_DIR/checked" UP_AVAILABLE="$UP_DIR/available"
  UP_SCHEDULED="$UP_DIR/scheduled" UP_BEFORE="$UP_DIR/before.tsv" UP_LAST="$UP_DIR/last.json"
  UP_LOCK="$UP_DIR/lock" UP_RUN_ENV="$UP_DIR/run.env" UP_PLAN="$UP_DIR/plan"
  _ANFS_UPGRADE_TIMER[log]="$UP_DIR/timer.log"
  _anfs_up_libs
}

_anfs_up_now() { printf -v REPLY '%(%s)T' -1; [[ -z "${_ANFS_UPGRADE_NOW:-}" ]] || REPLY="$_ANFS_UPGRADE_NOW"; }
_anfs_up_host() { REPLY="${HOSTNAME:-$(uname -n 2>/dev/null)}"; REPLY="${REPLY%%.*}"; [[ -n "$REPLY" ]] || REPLY=machine; }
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
  local now="$1" w="${UP_POL[window]}" th tm ts mid sh sm eh em span LC_ALL=C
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

# The scheduled upgrade into UP_S_AT, UP_S_UNTIL, UP_S_BY; 1 when none
_anfs_up_scheduled() {
  UP_S_AT="" UP_S_UNTIL="" UP_S_BY=""
  [[ -f "$UP_SCHEDULED" ]] || return 1
  IFS=$'\t' read -r UP_S_AT UP_S_UNTIL UP_S_BY < "$UP_SCHEDULED" || true
  [[ "$UP_S_AT" =~ ^[0-9]+$ && "$UP_S_UNTIL" =~ ^[0-9]+$ ]]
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
  [[ -n "$UP_HOW" ]] || return 0
  if [[ "$UP_HOW" == checkout ]] && ! $fetch; then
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
  if [[ "$UP_HOW" == checkout ]]; then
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
  if [[ "$UP_HOW" == brew ]]; then detail="brew $UP_FORMULAS: $detail"; else detail="$_PPM_ANFS_SOURCE: $detail"; fi
  [[ ! -f "$UP_DIR/downloaded" || "$(cat "$UP_DIR/downloaded")" != "$UP_AVAIL" ]] || detail+=", downloaded"
  _anfs_up_add anfs anfs "$UP_HAVE" "$UP_AVAIL" "$detail" "$notes"
}

# The sources behind their upstream (anfs source list [--fetch]): the commits' subjects
_anfs_up_sources() {
  local fetch="$1" json id behind path ref subj
  local -a args=(source list --json)
  ! $fetch || args+=(--fetch)
  json=$("$_ANFS_DISTRO_BIN/anfs" "${args[@]}" </dev/null 2>/dev/null) || { anfs_warn "anfs source list failed: the sources are not checked"; return 0; }
  while IFS=$'\t' read -r id behind path ref; do
    [[ -n "$id" && "$behind" =~ ^[0-9]+$ ]] && (( behind > 0 )) || continue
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
# (and told the person when <tell> and the policy's notify say so). Usage: _anfs_up_record <tell>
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
  $tell && [[ "${UP_POL[notify]}" == true ]] || return 0
  _anfs_up_summary
  _anfs_up_notify "Updates ready" "$REPLY: anfs upgrade --now, or --tonight"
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
  [[ "${UP_POL[download]}" == true && "$UP_HOW" == brew ]] || return 0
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

# The check's output: one line per thing ready and what it brings (the first lines), then the
# schedule, the last upgrade and what to run; --json one object
_anfs_up_show() {
  local i b n line nb=5 sched="" last="" pol
  _anfs_up_scheduled && sched=1
  if anfs_json_on; then
    local items="[]"
    for i in "${!UP_R_KIND[@]}"; do
      items=$(jq -c --arg k "${UP_R_KIND[$i]}" --arg n "${UP_R_NAME[$i]}" --arg f "${UP_R_FROM[$i]}" \
        --arg t "${UP_R_TO[$i]}" --arg d "${UP_R_DETAIL[$i]}" --arg b "${UP_R_BRINGS[$i]}" \
        '. + [{kind: $k, name: $n, from: $f, to: $t, detail: $d, brings: ($b | split("\n") | map(select(. != "")))}]' <<< "$items")
    done
    local s=null c=null l=null
    if [[ -n "$sched" ]]; then _anfs_up_iso "$UP_S_AT"; s="{\"at\":\"$REPLY\""; _anfs_up_iso "$UP_S_UNTIL"; s+=",\"until\":\"$REPLY\"}"; fi
    if [[ -f "$UP_CHECKED" ]]; then _anfs_up_iso "$(cat "$UP_CHECKED")"; c="\"$REPLY\""; fi
    [[ ! -s "$UP_LAST" ]] || l=$(jq -c . "$UP_LAST" 2>/dev/null) || l=null
    pol=$(jq -nc --arg c "${UP_POL[check]}" --arg w "${UP_POL[window]}" \
      --argjson d "${UP_POL[download]}" --argjson n "${UP_POL[notify]}" '{check: $c, download: $d, window: $w, notify: $n}')
    printf '{"ready":%s,"checked":%s,"scheduled":%s,"last":%s,"policy":%s}\n' "$items" "$c" "$s" "${l:-null}" "$pol"
    return 0
  fi
  if (( ${#UP_R_KIND[@]} == 0 )); then
    anfs_info "Nothing to upgrade: this machine is up to date"
  else
    anfs_item_width "${UP_R_NAME[@]}"
    for i in "${!UP_R_KIND[@]}"; do
      line="${UP_R_FROM[$i]:+${UP_R_FROM[$i]} → }${UP_R_TO[$i]}"
      [[ -z "${UP_R_DETAIL[$i]}" || "${UP_R_KIND[$i]}" == package ]] || line+=" (${UP_R_DETAIL[$i]})"
      [[ "${UP_R_KIND[$i]}" != package ]] || line+=" (package)"
      anfs_item "${UP_R_NAME[$i]}" ready "$line"
      n=0
      while IFS= read -r b; do
        [[ -n "$b" ]] || continue
        n=$((n + 1))
        (( n <= nb )) || continue
        printf '%*s- %s\n' "$ANFS_ITEM_INDENT" "" "$b"
      done <<< "${UP_R_BRINGS[$i]}"
      (( n <= nb )) || printf '%*s… and %s more\n' "$ANFS_ITEM_INDENT" "" "$((n - nb))"
    done
  fi
  if [[ -n "$sched" ]]; then _anfs_up_time "$UP_S_AT"; anfs_info "Scheduled: the upgrade runs in the window, $REPLY (anfs upgrade --cancel)"; fi
  if [[ -s "$UP_LAST" ]] && last=$(jq -r '"\(.status) \(.at)" + (if .step then " at \(.step): \(.error)" else "" end)' "$UP_LAST" 2>/dev/null); then
    anfs_info "Last upgrade: $last"
  fi
  (( ${#UP_R_KIND[@]} )) || return 0
  [[ -n "$sched" ]] && return 0
  _anfs_up_now; _anfs_up_window "$REPLY"; _anfs_up_time "$UP_W_AT"
  anfs_next "anfs upgrade --now   # or --tonight: in the window, $REPLY"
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

# -n: what --now would do, from what is known (no fetch), and the hooks that would run
_anfs_up_plan() {
  local f h line n=${#UP_R_KIND[@]}
  if (( n == 0 )); then anfs_info "Nothing to upgrade: this machine is up to date, as last fetched (anfs upgrade fetches)"; return 0; fi
  _anfs_up_summary
  anfs_info "The upgrade (-n: nothing is changed): $REPLY"
  anfs_item_width before updater packages sources health after
  h=$(anfs_callback_list anfs 2>/dev/null | awk -F'\t' '$5 == "" || (","$5",") ~ /,upgrade\.started,/ { print $2 ": " $4 }' | paste -sd ';' - | sed 's/;/; /g')
  anfs_item before "would run" "upgrade.started: ${h:-no hooks}"
  if _anfs_up_updater_on; then
    anfs_item updater "would run" "the steps below, every service down meanwhile (anfs service down --all --save; up --saved after)"
  else
    anfs_item updater missing "nothing would run the steps: ppm install anfs/updater"
  fi
  if [[ "$UP_HOW" == brew ]]; then
    local any=false i
    for i in "${!UP_R_KIND[@]}"; do [[ "${UP_R_KIND[$i]}" != anfs ]] || any=true; done
    if $any; then anfs_item brew "would run" "brew upgrade $UP_FORMULAS, then the source core at v$UP_AVAIL"
    else anfs_item brew skipped "anfs is current"
    fi
  else
    anfs_item brew skipped "anfs runs from ${_PPM_ANFS_SOURCE:-a checkout}'s checkout, not Homebrew's"
  fi
  anfs_item sources "would run" "anfs source pull"
  anfs_item packages "would run" "ppm upgrade"
  anfs_item health "would run" "anfs, ppm and stm --version"
  h=$(anfs_callback_list anfs 2>/dev/null | awk -F'\t' '$5 == "" || (","$5",") ~ /,upgrade\.(completed|failed|rolled-back),/ { print $2 ": " $4 }' | paste -sd ';' - | sed 's/;/; /g')
  anfs_item after "would run" "upgrade.completed (or .failed, .rolled-back): ${h:-no hooks}"
  anfs_note "on a failure: the sources and packages back as they were; Homebrew's formulas stay (it has no way back)"
}

# The upgrade, now. <by>: person (--now) or window (the timer). 0 completed, 1 failed
_anfs_up_run() {
  local by="$1" i start=$SECONDS run now
  _anfs_up_now; now="$REPLY"
  printf -v run 'u-%(%Y%m%dT%H%M%S)T' "$now"
  UP_RUN="$run" UP_BY="$by" UP_FAILED_STEP="" UP_ERR=""
  declare -gA UP_REF_MOVED=()
  UP_KEEP_CORE="" _UP_CORE_SRC="" UP_ROLLED=() UP_KEPT=() UP_WAY=()
  _anfs_up_check true
  _anfs_up_record false
  if (( ${#UP_R_KIND[@]} == 0 )); then
    rm -f -- "$UP_SCHEDULED"
    anfs_info "Nothing to upgrade: this machine is up to date"
    return 0
  fi
  _anfs_up_summary
  anfs_info "Upgrading: $REPLY ($run)"
  _anfs_up_snapshot
  _anfs_up_event upgrade.started run="$run" by="$by" ready="${#UP_R_KIND[@]}" from="$UP_HAVE" to="${UP_AVAIL:-$UP_HAVE}"
  local _ANFS_RUN_DEFER=true
  anfs_item_width before brew sources packages health after
  _ANFS_CALLBACK_FAILED=0
  anfs_callback_invoke anfs upgrade.started "$run"
  if (( _ANFS_CALLBACK_FAILED > 0 )); then
    anfs_item before failed "a before hook failed (anfs logs anfs): nothing was changed"
    _anfs_up_failed before "a before hook failed" "$((SECONDS - start))"
    return 1
  fi
  anfs_item before ran "upgrade.started"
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
    anfs_item updater failed "$UP_ERR"
    _anfs_up_failed updater "$UP_ERR" "$((SECONDS - start))"
    return 1
  fi
  # never saved again here: the run may have ended already (its after step removes run.env)
  UP_UPDATER_RUN="${out##*$'\n'}"
  anfs_item updater "handed" "run $UP_UPDATER_RUN (anfs-updater follow $UP_UPDATER_RUN; anfs-updater status)"
}

# How the run handed to the updater ended (its [after], the services up again): completed, or
# failed (its way back done by the plan's rollback step); then run.env and the plan go
_anfs_up_after() {
  local failed="${UP_FAILED_STEP:-${ANFS_UPDATER_FAILED:-}}" secs to
  _anfs_up_now; secs=$(( REPLY - ${UP_START:-$REPLY} ))
  if [[ -n "$failed" ]]; then
    case "$failed" in down*|record*) UP_ROLLED_BACK=nothing ;; esac
    _anfs_up_failed "$failed" "${UP_ERR:-the updater stopped at $failed (anfs-updater status)}" "$secs"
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
  [[ "$UP_BY" != window || "${UP_POL[notify]}" != true ]] || _anfs_up_notify "Updates installed" "anfs $to: the upgrade in the window completed"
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
  local kind id path head ref now n=0
  if ! anfs_run "anfs source pull" -- "$UP_BIN/anfs" source pull </dev/null; then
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
  local step="$1" err="$2" secs="$3" outcome=upgrade.failed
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
  _anfs_up_last "${outcome#upgrade.}" "$step" "$err"
  anfs_callback_invoke anfs "$outcome" "$UP_RUN"
  anfs_item after ran "$outcome"
  anfs_summary "The upgrade failed at $step: $err"
  [[ "$UP_BY" != window || "${UP_POL[notify]}" != true ]] || _anfs_up_notify "Upgrade failed" "at $step: $err (anfs upgrade)"
  local w
  (( ${#UP_WAY[@]} == 0 )) || for w in "${UP_WAY[@]}"; do anfs_next "$w"; done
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

cmd_upgrade() {
  local now=${CLI_OPT[now]:-false} tonight=${CLI_OPT[tonight]:-false} cancel=${CLI_OPT[cancel]:-false}
  local dry=${CLI_OPT[dry-run]:-false} policy=${CLI_OPT[policy]:-false} set="${CLI_OPT[set]:-}" n=0 rc=0 f
  for f in now tonight cancel policy; do ! ${CLI_OPT[$f]:-false} || n=$((n + 1)); done
  [[ -z "$set" ]] || n=$((n + 1))
  (( n <= 1 )) || cli_usage_err "--now, --tonight, --cancel, --policy and --set go one at a time"
  if $dry && { $tonight || $cancel || $policy || [[ -n "$set" ]]; }; then cli_usage_err "-n goes with --now, or alone"; fi
  _anfs_up_paths
  if [[ -n "$set" ]]; then _anfs_up_policy_set; return; fi
  # --json of what is known (the policy, the check, -n alone) is one object: what is said on the
  # way, warnings and notes, goes to stderr as text, not into it (JSON Lines are --now's)
  local json="${ANFS_JSON:-}"
  if [[ -n "$json" ]] && { $policy || ! { $now || $tonight || $cancel; }; }; then ANFS_JSON=""; fi
  if $policy; then anfs_upgrade_policy || true; ANFS_JSON="$json"; _anfs_up_policy_show; return; fi
  anfs_upgrade_policy || true
  if $cancel; then
    if _anfs_up_scheduled; then rm -f -- "$UP_SCHEDULED"; anfs_item upgrade canceled "the one scheduled for the window"
    else anfs_item upgrade "not scheduled"
    fi
    return 0
  fi
  if $dry; then
    _anfs_up_check false
    ANFS_JSON="$json"
    if anfs_json_on && ! $now; then _anfs_up_show; return 0; fi
    _anfs_up_plan
    return 0
  fi
  mkdir -p -- "$UP_DIR"
  if $now || $tonight; then
    ! _anfs_up_handed || anfs_fail_next 75 "anfs-updater status" "an upgrade is with the updater (run $REPLY): it ends first"
    _anfs_up_updater_on || anfs_fail_next 69 "ppm install anfs/updater" "nothing would run it: the updater (anfs/updater) is not installed"
  fi
  if $tonight; then
    _anfs_up_timer_on || anfs_fail_next 69 "ppm install anfs/updates" "nothing would run it: the timer (anfs/updates) is not installed"
    _anfs_up_now; _anfs_up_window "$REPLY"
    local by="${ANFS_ACTOR:-shell:${USER:-$(id -un)}}"
    printf '%s\t%s\t%s\n' "$UP_W_AT" "$UP_W_UNTIL" "$by" > "$UP_SCHEDULED"
    _anfs_up_time "$UP_W_AT"
    anfs_item upgrade scheduled "$REPLY, once (the window ${UP_POL[window]}; anfs upgrade --cancel)"
    return 0
  fi
  anfs_record_lock "$UP_LOCK" 1 || anfs_fail 75 "an upgrade is running (${_ANFS_LOCK_WHY:-its lock: $(anfs_display "$UP_LOCK")})"
  UP_UPDATER_RUN=""
  if $now; then
    _anfs_up_run person || rc=$?
  else
    _anfs_up_check true
    _anfs_up_download
    _anfs_up_record false
    ANFS_JSON="$json"
    _anfs_up_show
  fi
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
  anfs_upgrade_policy || true
  [[ -f "$UP_RUN_ENV" ]] || anfs_fail 69 "no upgrade is with the updater ($(anfs_display "$UP_RUN_ENV") is not there)"
  declare -gA UP_REF_MOVED=()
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
# moves to the next night); else, when the policy's check is due, the check, the download, and
# the person told of what is new. An upgrade running: nothing
cmd___upgrade_tick() {
  local now last=0 rc=0
  _anfs_up_paths
  anfs_upgrade_policy || true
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
      [[ "${UP_POL[notify]}" != true ]] || _anfs_up_notify "Upgrade not run" "nothing ran it: ppm install anfs/updater, then anfs upgrade --tonight"
      anfs_record_unlock "$UP_LOCK"
      return 0
    fi
    if (( now < UP_S_UNTIL )); then
      _anfs_log upgrade "the window has come: upgrading (scheduled by $UP_S_BY)"
      _anfs_up_run window || rc=$?
      rm -f -- "$UP_SCHEDULED"
      anfs_record_unlock "$UP_LOCK"
      return "$rc"
    fi
    _anfs_up_window "$now"
    printf '%s\t%s\t%s\n' "$UP_W_AT" "$UP_W_UNTIL" "$UP_S_BY" > "$UP_SCHEDULED"
    _anfs_up_time "$UP_W_AT"
    _anfs_log upgrade "the window was missed (the machine asleep?): moved to $REPLY"
  fi
  [[ ! -f "$UP_CHECKED" ]] || last=$(cat "$UP_CHECKED" 2>/dev/null) || last=0
  [[ "$last" =~ ^[0-9]+$ ]] || last=0
  if anfs_schedule_due "${UP_POL[schedule]}" "$now" "$last"; then
    _anfs_up_check true
    _anfs_up_download
    _anfs_up_record true
  fi
  anfs_record_unlock "$UP_LOCK"
}
