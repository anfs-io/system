#!/usr/bin/env bats
# agm sandbox (anfs-1v8a2, dowel; lib/anfs/tools/agm/job.sh, sh/20-tools/agm.sh): the person's interactive
# shell going into a job turns the job's sandbox on, and leaving puts every variable back. Driven
# through a real interactive zsh (zsh -d -i <script>: no global rc files, the temp HOME's .zshrc
# sourcing agm.sh), and one bash reading its commands at a prompt. Jobs are .job.yml files and
# worktree directories by hand: the sandbox reads nothing else. In a temp HOME with the XDG
# variables inside it; no network, no git.
# Run: timeout 300 /opt/homebrew/bin/bats packages/agm/tests/sandbox.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_AGM_SESSION_NAME
unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)
unset ANFS_JOB_NAME ANFS_JOB_NUMBER ROUNDTRIP_SRC_ROOT _PMM_SOCK_DIR ANFS_PMM_SSH_PORT_BASE ZDOTDIR
unset ANFS_AGM_SANDBOX ANFS_AGM_SANDBOX_CHANGED ANFS_AGM_SANDBOX_DIR $(compgen -v ANFS_SANDBOX_)

setup() {
  command -v zsh >/dev/null || skip "no zsh"
  CORE="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  T=$(cd "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME ANFS_STATE_HOME ANFS_JSON MISE_CONFIG_DIR MISE_DATA_DIR MISE_STATE_DIR MISE_CACHE_DIR
  unset ANFS_AGM_CONFIG_HOME ANFS_AGM_DATA_HOME ANFS_AGM_STATE_HOME ANFS_AGM_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv NO_COLOR=1
  export ANFS_JOB_TMP_DIR="$T/tmp"
  [[ "$HOME" == "$T"/* ]] || return 1
  mkdir -p "$HOME" "$T/sys" "$T/bin" "$T/tmp"
  export ANFS_LIB="$CORE/distro/lib/anfs"
  # a tool's home of its own, exported under the real XDG home: the sandbox moves it too
  export ANFS_WSM_STATE_HOME="$XDG_STATE_HOME/anfs/tools/wsm"
  # nothing of this machine's: bash, yq and zsh linked in, the system's directories, and agm
  # through a logging wrapper (how many times the hook asked it)
  ln -s "$(command -v bash)" "$T/sys/bash"; ln -s "$(command -v yq)" "$T/sys/yq"; ln -s "$(command -v zsh)" "$T/sys/zsh"; ln -s "$(command -v timeout)" "$T/sys/timeout"
  AGM="$CORE/packages/agm/home/.local/bin/agm"
  printf '#!/bin/sh\necho "$*" >> "%s/agm.log"\nexec "%s" "$@"\n' "$T" "$AGM" > "$T/bin/agm"
  chmod +x "$T/bin/agm"
  export PATH="$T/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  # an organisation's jobs (anfs-384f5: organizations/<org>/jobs/<job>, its scratch in the cache's)
  JOBS="$XDG_DATA_HOME/anfs/organizations/anfs/jobs"
  printf 'anfs_complete() { :; }\n_anfs_cd() { :; }\n. "%s"\n' "$CORE/packages/agm/home/.config/sh/20-tools/agm.sh" > "$HOME/.zshrc"
  cp "$HOME/.zshrc" "$HOME/.bashrc"
  mkjob one 1
  mkjob two 2
}

# A job <name> numbered <n>: .job.yml, a kernel worktree with one tool (and a package bin with
# none), its distro/ the checkout's (anfs's own bin and library)
mkjob() {
  local d="$JOBS/$1"
  mkdir -p "$d/kernel/packages/foo/home/.local/bin" "$d/kernel/packages/empty/home/.local/bin"
  printf '#!/bin/sh\necho foo\n' > "$d/kernel/packages/foo/home/.local/bin/foo"
  chmod +x "$d/kernel/packages/foo/home/.local/bin/foo"
  ln -s "$CORE/distro" "$d/kernel/distro"
  printf 'branch: %s\nnumber: %s\ncreated: 2026-12-27\nrepos:\n  - {name: kernel, origin: /nowhere, base: abc, main: main}\n' "$1" "$2" > "$d/.job.yml"
}

# Run stdin's commands in an interactive zsh (its rc sources agm.sh), output and errors in output
zi() {
  cat > "$T/drive.zsh"
  run env ZDOTDIR="$HOME" timeout 30 zsh -d -i "$T/drive.zsh" </dev/null
}

# The environment as a sorted list, the shell's own changing ones out
ENVDUMP='env | grep -Ev "^(PWD|OLDPWD|_|SHLVL)=" | LC_ALL=C sort'
calls() { if [ -f "$T/agm.log" ]; then grep -c "sandbox __env" "$T/agm.log" || true; else echo 0; fi; }

@test "entering a job: its homes in the sandbox, its tools first, its variables, HOME kept" {
  local scratch="$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch" before after
  before=$(cd "$JOBS/one" && find . | sort)
  zi <<EOF
cd "$JOBS/one"
echo "HOME=\$HOME"
echo "XDG=\$XDG_CONFIG_HOME \$XDG_DATA_HOME \$XDG_STATE_HOME \$XDG_CACHE_HOME"
echo "ANFS=\$ANFS_CONFIG_HOME \$ANFS_STATE_HOME"
echo "WSM=\$ANFS_WSM_STATE_HOME"
echo "MISE=\$MISE_DATA_DIR"
echo "PATH=\$PATH"
echo "LIB=\$ANFS_LIB"
echo "JOB=\$ANFS_JOB_NAME \$ANFS_JOB_NUMBER \$TMPDIR"
echo "SANDBOX=\$ANFS_AGM_SANDBOX"
echo "foo=\$(foo)"
EOF
  [ "$status" -eq 0 ]
  [[ "$output" == *"HOME=$HOME"* ]]
  [[ "$output" == *"XDG=$scratch/sandbox/config $scratch/sandbox/data $scratch/sandbox/state $scratch/sandbox/cache"* ]]
  [[ "$output" == *"ANFS=$scratch/sandbox/config/anfs $scratch/sandbox/state/anfs"* ]]
  [[ "$output" == *"WSM=$scratch/sandbox/state/anfs/tools/wsm"* ]]
  [[ "$output" == *"MISE=$XDG_DATA_HOME/mise"* ]]
  [[ "$output" == *"PATH=$JOBS/one/kernel/distro/bin:$JOBS/one/kernel/packages/foo/home/.local/bin:$PATH"* ]]
  [[ "$output" != *"packages/empty"* ]]
  [[ "$output" == *"LIB=$JOBS/one/kernel/distro/lib/anfs"* ]]
  [[ "$output" == *"JOB=one 1 $T/tmp/anfs-job-$(id -u)-1"* ]]
  [[ "$output" == *"SANDBOX=one"* ]]
  [[ "$output" == *"foo=foo"* ]]
  [ -d "$scratch/sandbox/config" ] && [ -d "$scratch/sandbox/data" ] && [ -d "$scratch/sandbox/state" ] && [ -d "$scratch/sandbox/cache" ]
  [ -d "$T/tmp/anfs-job-$(id -u)-1" ]
  # nothing written in the job's directory
  after=$(cd "$JOBS/one" && find . | sort)
  [ "$before" = "$after" ]
}

@test "leaving restores every variable as it was, an unset one unset" {
  zi <<EOF
$ENVDUMP > "$T/before"
cd "$JOBS/one/kernel"
echo "in: \${ANFS_AGM_SANDBOX-unset} \${ANFS_STATE_HOME-unset} \${ROUNDTRIP_SRC_ROOT-unset}"
cd "$T"
echo "out: \${ANFS_AGM_SANDBOX-unset} \${ANFS_STATE_HOME-unset} \${ROUNDTRIP_SRC_ROOT-unset}"
$ENVDUMP > "$T/after"
EOF
  [ "$status" -eq 0 ]
  [[ "$output" == *"in: one $XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox/state/anfs $JOBS/one"* ]]
  [[ "$output" == *"out: unset unset unset"* ]]
  diff "$T/before" "$T/after"
}

@test "nested directories in one job ask once; another job switches; leaving restores the first's before" {
  zi <<EOF
$ENVDUMP > "$T/before"
cd "$JOBS/one"; cd kernel; cd packages/foo; cd "$JOBS/one"
echo "one: \$ANFS_AGM_SANDBOX \$XDG_DATA_HOME"
cd "$JOBS/two/kernel"
echo "two: \$ANFS_AGM_SANDBOX \$XDG_DATA_HOME \$ANFS_JOB_NUMBER"
echo "was: \$ANFS_SANDBOX_WAS_XDG_DATA_HOME"
echo "path: \$PATH"
cd "$HOME"
$ENVDUMP > "$T/after"
EOF
  [ "$status" -eq 0 ]
  [[ "$output" == *"one: one $XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox/data"* ]]
  [[ "$output" == *"two: two $XDG_CACHE_HOME/anfs/organizations/anfs/jobs/two/scratch/sandbox/data 2"* ]]
  [[ "$output" == *"was: s$XDG_DATA_HOME"* ]]
  [[ "$output" == *"path: $JOBS/two/kernel/distro/bin:$JOBS/two/kernel/packages/foo/home/.local/bin:$PATH"* ]]
  [[ "$output" != *"path: "*"/jobs/one/"* ]]
  [ "$(calls)" -eq 2 ]
  diff "$T/before" "$T/after"
}

@test "the job's scratch is the job too" {
  local scratch="$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch"
  mkdir -p "$scratch/sub"
  zi <<EOF
cd "$scratch/sub"
echo "scratch: \${ANFS_AGM_SANDBOX-unset}"
cd "$JOBS/one"
echo "job: \${ANFS_AGM_SANDBOX-unset}"
cd "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs"
echo "above: \${ANFS_AGM_SANDBOX-unset}"
EOF
  [ "$status" -eq 0 ]
  [[ "$output" == *"scratch: one"* ]]
  [[ "$output" == *"job: one"* ]]
  [[ "$output" == *"above: unset"* ]]
  [ "$(calls)" -eq 1 ]
}

@test "an agent working in the job: one line, which session, and the sandbox stays off" {
  # its edit, through agm's lifecycle hook (before-edit): noted in the job
  ANFS_ACTOR=acme:abcd1234 run "$AGM" hook run before-edit -- "$JOBS/one/kernel/README.md"
  [ "$status" -eq 0 ]
  [ -f "$XDG_STATE_HOME/anfs/tools/agm/presence/one/acme_abcd1234" ]
  zi <<EOF
cd "$JOBS/one"; cd kernel; cd packages
echo "on? \${ANFS_AGM_SANDBOX-unset} \${XDG_DATA_HOME}"
cd "$HOME"; cd "$JOBS/one"
cd "$JOBS/two"
echo "two? \${ANFS_AGM_SANDBOX-unset}"
EOF
  [ "$status" -eq 0 ]
  [[ "$output" == *"on? unset $XDG_DATA_HOME"* ]]
  [[ "$output" == *"two? two"* ]]
  [ "$(grep -c 'agm: job one: acme:abcd1234 is working in it (an edit [0-9]*s ago): no sandbox in this shell' <<< "$output")" -eq 2 ]
  [ ! -e "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox" ]
  # show says so, outside the job
  run "$AGM" sandbox show --job one
  [ "$status" -eq 0 ]
  [[ "$output" == *"Status: off (in this shell)"* ]]
  [[ "$output" == *"acme:abcd1234  (edit, "*" ago: ~/.local/share/anfs/organizations/anfs/jobs/one/kernel/README.md)"* ]]
  # older than ANFS_AGM_JOB_AGENT_IDLE: no longer working there, and its note goes
  ANFS_AGM_JOB_AGENT_IDLE=60 _AGM_NOW=$(( EPOCHSECONDS + 61 )) run "$AGM" sandbox __env one
  [ "$status" -eq 0 ]
  [[ "$output" == *"ANFS_AGM_SANDBOX	one"* ]]
  [ ! -e "$XDG_STATE_HOME/anfs/tools/agm/presence/one/acme_abcd1234" ]
}

@test "an agent's stop in the job takes its note away" {
  ANFS_ACTOR=acme:abcd1234 run "$AGM" hook run start --dir "$JOBS/one/kernel"
  [ -f "$XDG_STATE_HOME/anfs/tools/agm/presence/one/acme_abcd1234" ]
  ANFS_ACTOR=acme:abcd1234 run "$AGM" hook run stop --dir "$JOBS/one/kernel"
  [ ! -e "$XDG_STATE_HOME/anfs/tools/agm/presence/one/acme_abcd1234" ]
}

@test "presence ends with the session: its stop, wherever it is, takes its notes in every job; one that died keeps them for the window" {
  local P="$XDG_STATE_HOME/anfs/tools/agm/presence"
  # a session whose directory is the space (not a job) edits in two jobs; another edits in one
  ANFS_ACTOR=acme:abcd1234 "$AGM" hook run before-edit -- "$JOBS/one/kernel/README.md" >/dev/null
  ANFS_ACTOR=acme:abcd1234 "$AGM" hook run before-edit -- "$JOBS/two/kernel/README.md" >/dev/null
  ANFS_ACTOR=acme:dead0000 "$AGM" hook run before-edit -- "$JOBS/one/kernel/README.md" >/dev/null
  [ -f "$P/one/acme_abcd1234" ] && [ -f "$P/two/acme_abcd1234" ] && [ -f "$P/one/acme_dead0000" ]
  mkdir -p "$T/space"
  ANFS_ACTOR=acme:abcd1234 run "$AGM" hook run stop --dir "$T/space"
  [ "$status" -eq 0 ]
  [ ! -e "$P/one/acme_abcd1234" ] && [ ! -e "$P/two" ]
  # the one that died without its stop: still working in one, inside the window, and the sandbox off
  run "$AGM" sandbox __env one
  [ "$status" -eq 75 ] && [[ "$output" == *"acme:dead0000 is working in it"* ]]
  run "$AGM" sandbox __env two
  [ "$status" -eq 0 ] && [[ "$output" == *"ANFS_AGM_SANDBOX	two"* ]]
  # past ANFS_AGM_JOB_AGENT_IDLE it is gone
  _AGM_NOW=$(( EPOCHSECONDS + 1801 )) run "$AGM" sandbox __env one
  [ "$status" -eq 0 ]
  [ ! -e "$P/one" ]
}

@test "never in a shell that is not interactive, nor in an agent's" {
  run env ZDOTDIR="$HOME" timeout 30 zsh -d -c ". \"$HOME/.zshrc\"; cd \"$JOBS/one\"; echo \"\${ANFS_AGM_SANDBOX-unset}\"" </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = unset ]
  run env ANFS_ACTOR=acme-agent ZDOTDIR="$HOME" timeout 30 zsh -d -i -c "cd \"$JOBS/one\"; echo \"\${ANFS_AGM_SANDBOX-unset}\"" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *unset ]]
  [ "$(calls)" -eq 0 ]
}

@test "a shell that starts in a job turns it on at its first prompt" {
  run env ZDOTDIR="$HOME" timeout 30 zsh -d -i -c 'echo "${ANFS_AGM_SANDBOX-unset}"' </dev/null
  [[ "$output" == *unset ]]
  cd "$JOBS/one/kernel"
  printf 'echo "first: ${ANFS_AGM_SANDBOX-unset}"\nexit\n' | env ZDOTDIR="$HOME" timeout 30 zsh -d -i > "$T/out" 2>&1 || true
  grep -q 'first: one' "$T/out"
}

@test "show in a sandboxed shell: every variable changed, NAME BEFORE AFTER; --json; off outside" {
  zi <<EOF
cd "$JOBS/one"
agm sandbox show
agm sandbox show --json > "$T/show.json"
cd "$HOME"
agm sandbox show --job one
EOF
  [ "$status" -eq 0 ]
  local sb="~/.cache/anfs/organizations/anfs/jobs/one/scratch/sandbox"
  [[ "$output" == *"Name: one"* ]]
  [[ "$output" == *"Status: on (in this shell)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"  - XDG_DATA_HOME  ~/.local/share  $sb/data"* ]]
  [[ "$output" == *"  - ANFS_STATE_HOME  (unset)  $sb/state/anfs"* ]]
  [[ "$output" == *"  - ROUNDTRIP_SRC_ROOT  (unset)  ~/.local/share/anfs/organizations/anfs/jobs/one"* ]]
  [[ "$output" == *"  - ANFS_AGM_SANDBOX  (unset)  one"* ]]
  [[ "$output" == *"  - PATH  (added first)  ~/.local/share/anfs/organizations/anfs/jobs/one/kernel/distro/bin:~/.local/share/anfs/organizations/anfs/jobs/one/kernel/packages/foo/home/.local/bin"* ]]
  [[ "$output" == *"Status: off (in this shell)"* ]]
  yq -p json -e '.status == "on" and .made == true' "$T/show.json" >/dev/null
  [ "$(yq -p json -r '.changes[] | select(.name == "XDG_DATA_HOME") | .before' "$T/show.json")" = "$XDG_DATA_HOME" ]
  [ "$(yq -p json -r '.changes[] | select(.name == "XDG_DATA_HOME") | .after' "$T/show.json")" = "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox/data" ]
  [ "$(yq -p json -r '.changes[] | select(.name == "PATH") | .after' "$T/show.json")" = "$JOBS/one/kernel/distro/bin:$JOBS/one/kernel/packages/foo/home/.local/bin" ]
}

@test "show and remove name the job the current directory is in; remove refused while on here" {
  zi <<EOF
cd "$JOBS/one"
agm sandbox remove -y; echo "rc=\$?"
cd "$HOME"
EOF
  [[ "$output" == *"the sandbox of job one is on in this shell"* ]]
  [[ "$output" == *"rc=1"* ]]
  [ -d "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox" ]
  cd "$JOBS/one/kernel"
  run "$AGM" sandbox remove -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"one"*"remove"*"plan"* ]]
  [ -d "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox" ]
  run "$AGM" sandbox remove -y
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch/sandbox" ]
  [ -d "$XDG_CACHE_HOME/anfs/organizations/anfs/jobs/one/scratch" ]
  cd "$HOME"
  run "$AGM" sandbox show
  [ "$status" -eq 64 ]
  [[ "$output" == *"not in a job"* ]]
  # --job names it from anywhere; agm job sandbox is gone (anfs-gptfs Q31)
  run "$AGM" sandbox remove -n --job one
  [ "$status" -eq 0 ]
  run "$AGM" job sandbox show one
  [ "$status" -eq 64 ]
}

@test "bash: PROMPT_COMMAND turns it on and off" {
  printf '%s\n' "cd \"$JOBS/one\"" 'echo "in: ${ANFS_AGM_SANDBOX-unset}"' "cd \"$HOME\"" 'echo "out: ${ANFS_AGM_SANDBOX-unset} ${XDG_DATA_HOME}"' exit |
    env -u PROMPT_COMMAND timeout 30 bash --rcfile "$HOME/.bashrc" -i > "$T/out" 2>&1 || true
  grep -q 'in: one' "$T/out"
  grep -q "out: unset $XDG_DATA_HOME\$" "$T/out"
}
