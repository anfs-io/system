#!/usr/bin/env bash
# anfs: the secrets contract, `anfs secret`: the one way every tool reads a secret (sardine
# anfs-ftkl4 Q4, silver anfs-t11yo Q14 and Q16 a). Core says how a secret is asked for and what the
# answer means; which secrets manager answers is a package's (core discovers it, never names it).
#
#   anfs secret get <org>/<name>|<name>            the value on stdout (one final newline), nothing else
#   anfs secret exec <name>... -- <cmd> [arg...]   <cmd> with each secret in its environment
#   anfs secret export <name>... [--organization ORG]
#                                                  the organisation's secrets of these names,
#                                                  NAME=value and a NUL each, for a program
#   anfs secret set <org>/<name>|<name> [--commit] the value from stdin or a hidden prompt, never argv
#   anfs secret setup <org> [--commit]            this host's key and the organisation's store, each when missing
#   anfs secret reader add <org> [host|key] [--name NAME] [--commit]
#   anfs secret reader remove <org> <name|key> [--commit]
#   anfs secret reader list <org>                  who can read an organisation's secrets
#
# THE NAMES: `<org>/<name>` is an organisation's secret (its store, read by the hosts it names);
# a bare `<name>` is the person's own. A name is letters, digits, - and _ (a letter or _ first).
# In exec, each secret's variable is its name upper-cased with - as _
# (rws/github-app-private-key: GITHUB_APP_PRIVATE_KEY), or VAR=<name> names it.
#
# THE COMMAND that answers: ANFS_SECRETS_CMD when set (this machine's override: a command and its
# options, words split, no shell), else the one adapter a package ships at
# ~/.local/lib/anfs.d/<package>/secret (an executable); two and no setting is an error naming
# both. It is run as `<cmd> get|set|reader <args>`, the same words as anfs secret's, `<cmd>
# export <org> <name>...`, and `<cmd> init <org>` (anfs secret setup's: a host's first setup and its
# join to a fleet, anfs-zc92a, anfs-3jn85); exec is core's own, through get, so the timeout bounds the reads and
# never the command.
#
# EXPORT, one call for several names (a command's wrapper, before the command starts): for each
# name the organisation's store holds and this host can read, `NAME=value` and a NUL byte on stdout,
# in the order asked; a name it does not hold is left out. The organisation is --organization, else
# the active space's (scope.sh: ANFS_SPACE's first segment, a space id resolved). 0 when one was
# printed; 1 when none of them is here (the organisation keeps no secrets on this host, holds none
# of them, or this host is not one of its readers), so a caller falls through quietly.
#
# THE EXIT CODES, the adapter's and anfs secret's (a caller says what to do from them alone):
#   0   the value (get), the change (set, reader), one value or more (export)
#   1   not found: no such name in any store this host reads, or this host is not one of its readers
#   64  usage: a bad name, a missing argument
#   69  unavailable: no secrets command, its manager not installed, or the store not on this host
#   77  locked: it needs a person or a key (no key on this host, a manager signed out), or it did
#       not answer within ANFS_SECRETS_TIMEOUT (a manager waiting on a sign-in or an approval)
# Any other exit of the adapter is 69. Its stderr says why, never a value; anfs secret lets it
# through (it is the answer's reason), a tool calling anfs_secret_get never relays it.
#
# NEVER A PROMPT, NEVER A HANG: get and exec close the adapter's stdin and stop it, and everything
# it started, after ANFS_SECRETS_TIMEOUT seconds; set reads a hidden prompt only at a terminal
# (the adapter's), else stdin, under the same timeout. The toolkit API never runs these commands
# (--grant terminal): a value never leaves through it.
#
# Functions only, the bash floor. Needs paths.sh, log.sh and cli.sh, which anfs sources.

: "${ANFS_SECRETS_CMD:=}"
: "${ANFS_SECRETS_TIMEOUT:=20}"

# The name rule: <org>/<name> or <name>, each part letters, digits, - and _, a letter or _ first
_ANFS_SECRET_NAME_RE='^([a-z0-9][a-z0-9_-]*/)?[A-Za-z_][A-Za-z0-9_-]*$'

# The command that answers, into ANFS_SECRETS_ARGV (its words); ANFS_SECRETS_WHY and the exit
# (69) when there is none or two. Usage: anfs_secrets_cmd
ANFS_SECRETS_ARGV=() ANFS_SECRETS_WHY=""
anfs_secrets_cmd() {
  local d f
  local -a found=()
  ANFS_SECRETS_ARGV=() ANFS_SECRETS_WHY=""
  if [[ -n "$ANFS_SECRETS_CMD" ]]; then
    read -ra ANFS_SECRETS_ARGV <<< "$ANFS_SECRETS_CMD"
    if ! command -v "${ANFS_SECRETS_ARGV[0]}" >/dev/null 2>&1; then
      ANFS_SECRETS_WHY="ANFS_SECRETS_CMD's ${ANFS_SECRETS_ARGV[0]} is not installed"
      ANFS_SECRETS_ARGV=()
      return 69
    fi
    return 0
  fi
  while IFS= read -r d; do
    f="$d/secret"
    [[ -f "$f" && -x "$f" ]] && found+=("$f")
  done < <(anfs_lib_ext anfs)
  case ${#found[@]} in
    0) ANFS_SECRETS_WHY="no secrets manager on this host: no package ships ~/.local/lib/anfs.d/<package>/secret, and ANFS_SECRETS_CMD is not set"
       return 69 ;;
    1) ANFS_SECRETS_ARGV=("${found[0]}") ;;
    *) local shown="" x
       for x in "${found[@]}"; do shown+="${shown:+, }$(anfs_display "$x")"; done
       ANFS_SECRETS_WHY="two secrets managers answer ($shown): set ANFS_SECRETS_CMD to the one this host uses"
       return 69 ;;
  esac
}

# The exit of an adapter as the contract's: 0 1 64 69 77 as they are; 124 (the timeout) is 77;
# anything else 69. Usage: _anfs_secret_rc <rc>
_anfs_secret_rc() {
  case "$1" in
    0|1|64|69|77) return "$1" ;;
    124) return 77 ;;
    *) return 69 ;;
  esac
}

# Run <cmd...> with stdin from <in> (a file, - for this one's), its stdout this one's, stopped with
# everything it started (its own process group) after <secs>: 124 then. Usage:
# _anfs_secret_timed <secs> <in> <cmd...>
_anfs_secret_timed() {
  local secs="$1" in="$2" p s done rc=0
  shift 2
  [[ "$secs" =~ ^[0-9]+$ ]] || secs=20
  if (( secs == 0 )); then
    if [[ "$in" == - ]]; then "$@"; else "$@" < "$in"; fi
    return
  fi
  # its own process group, so a hang's children go with it (a manager's helper holding stdout)
  set -m
  if [[ "$in" == - ]]; then "$@" & else "$@" < "$in" & fi
  p=$!
  sleep "$secs" </dev/null >/dev/null 2>&1 &
  s=$!
  set +m
  wait -n -p done "$p" "$s" || rc=$?
  if [[ "$done" == "$s" ]]; then
    kill -TERM -- "-$p" 2>/dev/null || kill -TERM "$p" 2>/dev/null || true
    sleep 0.2
    kill -KILL -- "-$p" 2>/dev/null || true
    wait "$p" 2>/dev/null || true
    return 124
  fi
  kill "$s" 2>/dev/null || true
  wait "$s" 2>/dev/null || true
  return "$rc"
}

# The secret <name> into REPLY, through the contract's command, its stderr dropped (a tool's
# caller never relays it); 1 64 69 77 as the contract says, ANFS_SECRETS_WHY a line for the person
# (never the value, never the command's own words). Usage: anfs_secret_get <name>
anfs_secret_get() {
  local name="$1" rc=0 xt=false
  REPLY=""
  [[ "$name" =~ $_ANFS_SECRET_NAME_RE ]] || { ANFS_SECRETS_WHY="'$name' is not a secret's name (<org>/<name> or <name>: letters, digits, - and _)"; return 64; }
  anfs_secrets_cmd || return
  [[ $- != *x* ]] || xt=true
  { set +x; } 2>/dev/null
  REPLY=$(_anfs_secret_timed "$ANFS_SECRETS_TIMEOUT" /dev/null "${ANFS_SECRETS_ARGV[@]}" get "$name" 2>/dev/null) || rc=$?
  REPLY="${REPLY%$'\n'}"
  ! $xt || set -x
  _anfs_secret_rc "$rc" || rc=$?
  (( rc == 0 )) && return 0
  REPLY=""
  case "$rc" in
    1) ANFS_SECRETS_WHY="no secret $name here (anfs secret get $name says why)" ;;
    64) ANFS_SECRETS_WHY="the secrets manager refused $name as a name" ;;
    77) ANFS_SECRETS_WHY="$name is locked: it needs a person or this host's key (anfs secret get $name says why)" ;;
    *) ANFS_SECRETS_WHY="the secrets manager is unavailable (anfs secret get $name says why)" ;;
  esac
  return "$rc"
}

# A secret's variable in exec: VAR=<name> names it, else its name upper-cased with - as _, into
# REPLY (the variable) and _ANFS_SECRET_N (the name). 64 for a bad one. Usage: _anfs_secret_var <arg>
_anfs_secret_var() {
  local a="$1" var="" name="$1"
  if [[ "$a" == *=* ]]; then var="${a%%=*}" name="${a#*=}"; fi
  [[ "$name" =~ $_ANFS_SECRET_NAME_RE ]] || return 64
  if [[ -z "$var" ]]; then
    var="${name##*/}" var="${var//-/_}" var="${var^^}"
  fi
  [[ "$var" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || return 64
  REPLY="$var" _ANFS_SECRET_N="$name"
}

anfs_secret_cli() {
  cli_group secret "Secrets: read one, run a command with them, set one, who reads them"
  cli_cmd "secret get" "Print a secret's value, for a program: nothing else on stdout

<org>/<name> is an organisation's secret, read with this host's key;
a bare name is your own. The value on stdout, one final newline; why it
failed on stderr. Exits 0, 1 not found (or this host is not one of its
readers), 64 usage, 69 unavailable (no secrets manager, or the store is
not here), 77 locked (no key here, or it waited on a person: stopped
after ANFS_SECRETS_TIMEOUT seconds). Never asks: stdin is closed. The
answer comes from ANFS_SECRETS_CMD, else the one package that ships
~/.local/lib/anfs.d/<package>/secret" \
    --arg "name: <org>/<name>, or a bare name (yours)" --grant terminal --result text \
    --example "anfs secret get rws/github-app-client-id"
  cli_cmd "secret exec" "Run a command with secrets in its environment

Each NAME (<org>/<name> or yours) is read as anfs secret get reads it,
then CMD runs with it in a variable: its name upper-cased, - as _
(rws/github-app-private-key: GITHUB_APP_PRIVATE_KEY), or VAR=NAME. A
secret that cannot be read stops it first, with get's exit code;
then the exit is CMD's. Only the reads are timed, never CMD" \
    --passthrough --arg "name...: Each secret, or VAR=<name>" --arg "[cmd...]: The command, after --" \
    --grant terminal \
    --example "anfs secret exec rws/github-app-private-key -- ./mint-token" \
    --example "anfs secret exec GH_TOKEN=rws/push-token -- gh auth status"
  cli_cmd "secret export" "Print an organisation's secrets of these names, for a program

For each NAME the organisation's store holds and this host can read:
NAME=value and a NUL byte on stdout, in the order asked; a name it does
not hold is left out. One call for several names: what a command's
wrapper asks before the command starts. The organisation is
--organization, else the active space's (ANFS_SPACE's first segment).
Exits 0 (one or more), 1 none of them here (the organisation keeps no
secrets on this host, holds none of them, or this host is not one of its
readers), 64 usage, 69 unavailable, 77 locked. Never asks: stdin is
closed, and it stops after ANFS_SECRETS_TIMEOUT seconds" \
    --arg "name...: Each secret's name in the organisation (GH_TOKEN)" \
    --organization --grant terminal --result text \
    --example "anfs secret export GH_TOKEN PI__ANTHROPIC_API_KEY --organization rws"
  cli_cmd "secret update" "Set a secret: the value from stdin, or a hidden prompt

The value is read from stdin when it is piped, else from a hidden prompt
at a terminal (asked twice): never an argument, never echoed, never
logged. An organisation's secret is encrypted to its readers (anfs
secret reader list), its file in the organisation's source: --commit
commits it there. Exits as get does" \
    --arg "name: <org>/<name>, or a bare name (yours)" \
    --opt "--commit: Commit the organisation's secrets file in its source" \
    --grant terminal \
    --example "printf %s \"\$TOKEN\" | anfs secret set rws/push-token --commit"
  cli_cmd "secret setup" "This host's key and an organisation's secrets file, each when missing

What a host needs once for an organisation's secrets: its own key (the
private half stays on this host), and the organisation's secrets file in
its source, this host its first reader. Either there already: kept.
Run by a machine's first setup and its join to a fleet; --commit commits
the file in the organisation's source" \
    --arg "org" \
    --opt "--commit: Commit the organisation's secrets file in its source" \
    --grant terminal \
    --example "anfs secret setup acme --commit"
  cli_group "secret reader" "Who reads an organisation's secrets: the hosts' keys"
  cli_cmd "secret reader list" "The hosts that can read an organisation's secrets" \
    --arg "org" --table "HOST:host KEY:key CURRENT:current" --grant terminal \
    --example "anfs secret reader ls rws"
  cli_cmd "secret reader add" "Let a host read an organisation's secrets; re-encrypt them

HOST is this host (none given, or its name), or a host's public key
(age1..., the host's anfs secret's key show) with --name. The first reader
makes the organisation's secrets file. Every secret is encrypted again to
the readers, so this host must be one, when there are secrets; --commit
commits the file in the organisation's source" \
    --arg "org" --arg "[host]: This host, its name, or another host's public key" \
    --opt "--name NAME: The reader's name (another host's)" \
    --opt "--commit: Commit the organisation's secrets file in its source" \
    --grant terminal \
    --example "anfs secret reader add rws" \
    --example "anfs secret reader add rws age1qz... --name sapphire --commit"
  cli_cmd "secret reader remove" "Stop a host reading an organisation's secrets; re-encrypt them

Every secret is encrypted again to the readers left; the last reader stays.
What the host read before is not taken back (git keeps the old file):
change those secrets' values too" \
    --arg "org" --arg "reader: Its name, or its public key" \
    --opt "--commit: Commit the organisation's secrets file in its source" \
    --grant terminal \
    --example "anfs secret reader rm rws sapphire --commit"
}

# Run the adapter with <args...> for a person: its stdout and stderr this one's, the timeout, the
# exit the contract's. <in> is where its stdin comes from (- this one's). Usage: _anfs_secret_call <in> <args...>
_anfs_secret_call() {
  local in="$1" rc=0
  shift
  anfs_secrets_cmd || anfs_fail "$?" "$ANFS_SECRETS_WHY"
  _anfs_secret_timed "$ANFS_SECRETS_TIMEOUT" "$in" "${ANFS_SECRETS_ARGV[@]}" "$@" || rc=$?
  (( rc != 124 )) || anfs_fail 77 "the secrets manager did not answer in ${ANFS_SECRETS_TIMEOUT}s (ANFS_SECRETS_TIMEOUT): it may be waiting on a sign-in or an approval"
  _anfs_secret_rc "$rc" || exit "$?"
}

_anfs_secret_name_ok() {
  [[ "$1" =~ $_ANFS_SECRET_NAME_RE ]] ||
    cli_usage_err "'$1' is not a secret's name: <org>/<name> or <name>, letters, digits, - and _ (a letter or _ first)"
}

_anfs_secret_org_ok() {
  [[ "$1" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || cli_usage_err "'$1' is not an organisation's name"
}

cmd_secret_get() {
  _anfs_secret_name_ok "$1"
  _anfs_secret_call /dev/null get "$1"
}

cmd_secret_exec() {
  local a dd=false rc=0 xt=false
  local -a names=() cmd=()
  while (( $# )); do
    case "$1" in
      --) shift; dd=true cmd=("$@"); break ;;
      -?*) cli_usage_err "unknown option '$1': anfs secret exec NAME... -- CMD..." ;;
      *) names+=("$1"); shift ;;
    esac
  done
  $dd && (( ${#cmd[@]} )) || cli_usage_err "a command after --: anfs secret exec NAME... -- CMD..."
  (( ${#names[@]} )) || cli_usage_err "a secret to give it: anfs secret exec NAME... -- CMD..."
  local -A vars=()
  local -a order=()
  for a in "${names[@]}"; do
    _anfs_secret_var "$a" || cli_usage_err "'$a' is not a secret's name, or VAR=<name> with VAR a variable's name"
    [[ -z "${vars[$REPLY]+x}" ]] || cli_usage_err "two secrets for $REPLY"
    vars[$REPLY]="$_ANFS_SECRET_N"
    order+=("$REPLY")
  done
  anfs_secrets_cmd || anfs_fail "$?" "$ANFS_SECRETS_WHY"
  [[ $- != *x* ]] || xt=true
  { set +x; } 2>/dev/null
  local var val
  for var in "${order[@]}"; do
    rc=0
    val=$(_anfs_secret_timed "$ANFS_SECRETS_TIMEOUT" /dev/null "${ANFS_SECRETS_ARGV[@]}" get "${vars[$var]}") || rc=$?
    if (( rc != 0 )); then
      val=""
      (( rc != 124 )) || anfs_warn "${vars[$var]}: the secrets manager did not answer in ${ANFS_SECRETS_TIMEOUT}s (ANFS_SECRETS_TIMEOUT)"
      _anfs_secret_rc "$rc" || rc=$?
      anfs_fail "$rc" "${vars[$var]} could not be read (exit $rc): ${cmd[0]} not run"
    fi
    export "$var=${val%$'\n'}"
  done
  val=""
  ! $xt || set -x
  exec "${cmd[@]}"
}

# export: the adapter's records (NAME=value NUL) pass through as they are, never held here
cmd_secret_export() {
  local n org rc=0
  for n in "$@"; do
    [[ "$n" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]] ||
      cli_usage_err "'$n' is not a secret's name in an organisation: letters, digits, - and _ (a letter or _ first)"
  done
  declare -F anfs_active_org >/dev/null || source "${_ANFS_LIB_DIR:-${BASH_SOURCE[0]%/*}}/scope.sh"
  anfs_active_org --quiet || rc=$?
  case "$rc" in
    0) org="$REPLY" ;;
    1) cli_usage_err "which organisation? --organization ORG, ANFS_SPACE, or run it in a space" ;;
    *) cli_usage_err "${_ANFS_ACTIVE_WHY:-no organisation}" ;;
  esac
  _anfs_secret_org_ok "$org"
  _anfs_secret_call /dev/null export "$org" "$@"
}

# set: the value is the adapter's to read (stdin piped, or its hidden prompt at a terminal)
cmd_secret_update() {
  _anfs_secret_name_ok "$1"
  local -a a=(set "$1")
  ! ${CLI_OPT[commit]:-false} || a+=(--commit)
  if [[ -t 0 ]]; then
    # a person types it: no timeout on their typing
    local ANFS_SECRETS_TIMEOUT=0
  fi
  _anfs_secret_call - "${a[@]}"
}

cmd_secret_setup() {
  _anfs_secret_org_ok "$1"
  local -a a=(init "$1")
  ! ${CLI_OPT[commit]:-false} || a+=(--commit)
  _anfs_secret_call /dev/null "${a[@]}"
}

cmd_secret_reader_list() {
  _anfs_secret_org_ok "$1"
  local -a a=(reader list "$1")
  ! anfs_json_on || a+=(--json)
  _anfs_secret_call /dev/null "${a[@]}"
}

cmd_secret_reader_add() {
  _anfs_secret_org_ok "$1"
  local -a a=(reader add "$1")
  [[ -z "${2:-}" ]] || a+=("$2")
  [[ -z "${CLI_OPT[name]:-}" ]] || a+=(--name "${CLI_OPT[name]}")
  ! ${CLI_OPT[commit]:-false} || a+=(--commit)
  _anfs_secret_call /dev/null "${a[@]}"
}

cmd_secret_reader_remove() {
  _anfs_secret_org_ok "$1"
  local -a a=(reader remove "$1" "$2")
  ! ${CLI_OPT[commit]:-false} || a+=(--commit)
  _anfs_secret_call /dev/null "${a[@]}"
}
