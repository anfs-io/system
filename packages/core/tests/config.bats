#!/usr/bin/env bats
# lib/anfs/config.sh: the config group every tool with settings declares. <tool> config list shows
# each setting the tool's shipped file names, its value and where it came from (env, local,
# shipped, default); show prints one; update (typed set) and remove (rm) write <tool>.local.env, nothing else; list
# --export is for eval; anfs config list --all is every installed tool's (TOOL says whose).
# Run: bats packages/core/tests/config.bats

load kinds

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$PKGS/../distro/lib/anfs"
  mkdir -p "$BATS_TEST_TMPDIR/home"
  export HOME=$(cd -P "$BATS_TEST_TMPDIR/home" && pwd -P)
  CFG="$HOME/.config"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$CFG/anfs" "$CFG/anfs/tools/fake"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  # the shipped files are linked, as ppm links them
  ln -s "$PKGS/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/pcm/home/.local/bin/pcm" "$HOME/.local/bin/pcm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$PKGS/pcm/home/.local/lib/anfs/tools/pcm" "$HOME/.local/lib/anfs/tools/pcm"

  # A tool of its own on cli.sh with a shipped fake.env
  cat > "$HOME/.local/bin/fake" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$ANFS_LIB/bash.sh"
source "$ANFS_LIB/paths.sh"
source "$ANFS_LIB/log.sh"
source "$ANFS_LIB/cli.sh"
source "$ANFS_LIB/table.sh"
source "$ANFS_LIB/config.sh"
anfs_tool_paths fake
CLI_TOOL=fake CLI_VERSION=1.0.0
cli_cmd show "Print FAKE_X as the tool sees it"
cmd_show() { echo "FAKE_X=\${FAKE_X:-unset}"; }
anfs_config_declare
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$HOME/.local/bin/fake"
  cat > "$CFG/anfs/tools/fake/fake.env" <<'EOF'
# fake settings: shipped. A prose comment, and one that looks like a line:
# NOT_A=setting
# Seconds to wait
#FAKE_X=120
# The path it uses
#FAKE_DIR=~/fake
# On, by the package
FAKE_ON=1
# Empty default
#FAKE_EMPTY=
EOF
}

# Run a tool in a clean environment: only HOME, PATH and what is given as NAME=value first
t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  run env -i HOME="$HOME" PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" \
    TMPDIR="$BATS_TEST_TMPDIR" ANFS_LOG=off "${vars[@]}" "$@"
}

@test "list: one row per declared setting; FROM default, shipped, local, env" {
  printf 'FAKE_DIR=/srv/x\n' > "$CFG/anfs/tools/fake/fake.local.env"
  t FAKE_ON=2 fake config ls
  [ "$status" -eq 0 ]
  expected=$(printf '%s\t%s\t%s\tfake\n' FAKE_X 120 default FAKE_DIR /srv/x local FAKE_ON 2 env FAKE_EMPTY - default)
  [ "$output" = "$expected" ]
  t fake config list
  [ "${lines[2]}" = "$(printf 'FAKE_ON\t1\tshipped\tfake')" ]
  # the list flags
  t fake config list --from=default,local --columns=name
  [ "$output" = $'FAKE_X\nFAKE_DIR\nFAKE_EMPTY' ]
  t fake config list 'FAKE_?N'
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == FAKE_ON* ]]
}

@test "list on a terminal: a long VALUE is cut to the width, not TOOL (anfs tool validate's list-width)" {
  printf 'FAKE_DIR=%s\n' "$(printf 'x%.0s' {1..90})" > "$CFG/anfs/tools/fake/fake.local.env"
  t _ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=80 fake config list
  [ "$status" -eq 0 ]
  local l
  for l in "${lines[@]}"; do (( ${#l} <= 80 )) || { echo "$l"; return 1; }; done
  [[ "${lines[2]}" == FAKE_DIR*"…"*local*fake ]]
}

@test "list: a default's leading ~ is expanded, as the tool gets it; prose comments are not settings" {
  t fake config list
  [[ "$output" != *NOT_A* ]]
  t _ANFS_TABLE=json fake config list
  [[ "$output" == *"{\"name\":\"FAKE_DIR\",\"value\":\"$HOME/fake\",\"from\":\"default\""* ]]
}

@test "list: a name only in the local file is listed, FROM local; an environment-only line is not" {
  printf 'FAKE_STRAY=1\nANFS_FAKE_CONFIG_HOME=/x\n' > "$CFG/anfs/tools/fake/fake.local.env"
  t fake config list
  [[ "$output" == *$'\n'"FAKE_STRAY"$'\t'"1"$'\t'"local"* ]]
  # the loader warns about the line; no row
  [[ "$output" == *"ANFS_FAKE_CONFIG_HOME is read from the environment only"* ]]
  [[ "$output" != *"ANFS_FAKE_CONFIG_HOME"$'\t'* ]]
}

@test "--json: name value from tool file class default; file is null for env, the shipped file for default" {
  printf 'FAKE_DIR=/srv/x\n' > "$CFG/anfs/tools/fake/fake.local.env"
  t FAKE_ON=2 fake config list --json
  [ "$status" -eq 0 ]
  [[ "$output" == '[{"name":"FAKE_X","value":"120","from":"default","tool":"fake","file":"'"$CFG/anfs/tools/fake/fake.env"'","class":"setting","default":"120"},'* ]]
  [[ "$output" == *'{"name":"FAKE_DIR","value":"/srv/x","from":"local","tool":"fake","file":"'"$CFG/anfs/tools/fake/fake.local.env"'","class":"setting",'* ]]
  [[ "$output" == *'{"name":"FAKE_ON","value":"2","from":"env","tool":"fake","file":null,'* ]]
  [[ "$output" == *'{"name":"FAKE_EMPTY","value":null,"from":"default",'* ]]
}

@test "update (typed set): creates fake.local.env with a header, replaces the line in place, and the tool reads it" {
  t fake config set FAKE_X=300
  [ "$status" -eq 0 ]
  [ "$(head -1 "$CFG/anfs/tools/fake/fake.local.env")" = "# fake settings for this machine (fake config update and remove write here; the defaults are in fake.env)" ]
  printf '# mine\nFAKE_DIR=/a\n' >> "$CFG/anfs/tools/fake/fake.local.env"
  t fake config set FAKE_X=400
  [ "$(tail -n +2 "$CFG/anfs/tools/fake/fake.local.env")" = "$(printf 'FAKE_X=400\n# mine\nFAKE_DIR=/a')" ]
  t fake config show FAKE_X
  [ "$output" = 400 ]
  t fake show
  [ "$output" = "FAKE_X=400" ]
  # nothing else in the directory: the temp file is gone, the shipped one untouched
  [ "$(ls -A "$CFG/anfs/tools/fake" | sort | tr '\n' ' ')" = "fake.env fake.local.env " ]
}

@test "update (typed set): a value with a space is quoted and reads back whole; several at once; --json" {
  t fake config set "FAKE_X=a b # c" "FAKE_DIR=~/d"
  [ "$status" -eq 0 ]
  grep -qx "FAKE_X='a b # c'" "$CFG/anfs/tools/fake/fake.local.env"
  grep -qx "FAKE_DIR=~/d" "$CFG/anfs/tools/fake/fake.local.env"
  t fake config show FAKE_X
  [ "$output" = "a b # c" ]
  t fake config show FAKE_DIR
  [ "$output" = "$HOME/d" ]
  t fake config set FAKE_X=1 --json
  [ "$output" = '{"result":{"name":"FAKE_X","value":"1","file":"'"$CFG/anfs/tools/fake/fake.local.env"'"}}' ]
}

@test "update (typed set): through a link to the local file, the file it points to is written" {
  mkdir -p "$HOME/dots"
  printf 'FAKE_X=1\n' > "$HOME/dots/fake.local.env"
  ln -s "$HOME/dots/fake.local.env" "$CFG/anfs/tools/fake/fake.local.env"
  t fake config set FAKE_X=2
  [ "$status" -eq 0 ]
  [ -L "$CFG/anfs/tools/fake/fake.local.env" ]
  [ "$(cat "$HOME/dots/fake.local.env")" = "FAKE_X=2" ]
}

@test "update (typed set): refused, 64, nothing written: undeclared, ANFS_JOB, a *_HOME, a single quote, malformed" {
  t fake config set OTHER_X=1
  [ "$status" -eq 64 ]
  [ "$output" = "fake config: OTHER_X is not a fake setting (fake config list)" ]
  t fake config set ANFS_JOB=x
  [ "$status" -eq 64 ]
  t fake config set ANFS_FAKE_CONFIG_HOME=/x
  [ "$status" -eq 64 ]
  [[ "$output" == *"ANFS_FAKE_CONFIG_HOME is read from the environment only"* ]]
  t fake config set "FAKE_X=it's"
  [ "$status" -eq 64 ]
  t fake config set FAKE_X
  [ "$status" -eq 64 ]
  t fake config set FAKE_X=1 9X=1
  [ "$status" -eq 64 ]
  # a stray local line is listed, never set
  printf 'FAKE_STRAY=1\n' > "$CFG/anfs/tools/fake/fake.local.env"
  t fake config set FAKE_STRAY=2
  [ "$status" -eq 64 ]
  [ "$(cat "$CFG/anfs/tools/fake/fake.local.env")" = "FAKE_STRAY=1" ]
  rm "$CFG/anfs/tools/fake/fake.local.env"
  t fake config set FAKE_X=1 OTHER_X=1
  [ ! -e "$CFG/anfs/tools/fake/fake.local.env" ]
}

@test "set with the name in the environment: written, a warning, and show prints the environment's" {
  t FAKE_X=5 fake config set FAKE_X=300
  [ "$status" -eq 0 ]
  [[ "$output" == *"fake: warning: FAKE_X is set in the environment (5), which wins over fake.local.env"* ]]
  grep -qx FAKE_X=300 "$CFG/anfs/tools/fake/fake.local.env"
  t FAKE_X=5 fake config show FAKE_X
  [ "$output" = 5 ]
}

@test "show: refuses what is not declared; 1 and nothing for an empty default" {
  t fake config show OTHER_X
  [ "$status" -eq 64 ]
  t fake config show FAKE_EMPTY
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  t fake config set FAKE_EMPTY=
  t fake config show FAKE_EMPTY
  [ "$status" -eq 0 ]
}

@test "remove (typed rm): removes the line (and any later one of the name), keeps the others; absent is 0" {
  printf '# mine\nFAKE_X=1\nFAKE_DIR=/a\nexport FAKE_X=2\nFAKE_STRAY=1\n' > "$CFG/anfs/tools/fake/fake.local.env"
  t fake config remove FAKE_X FAKE_STRAY
  [ "$status" -eq 0 ]
  [ "$(cat "$CFG/anfs/tools/fake/fake.local.env")" = "$(printf '# mine\nFAKE_DIR=/a')" ]
  t fake config rm FAKE_X
  [ "$status" -eq 0 ]
  [[ "$output" == *"FAKE_X is not in ~/.config/anfs/tools/fake/fake.local.env"* ]]
  t fake config remove OTHER_X
  [ "$status" -eq 64 ]
  # no local file: nothing is created
  rm "$CFG/anfs/tools/fake/fake.local.env"
  t fake config remove FAKE_X
  [ "$status" -eq 0 ]
  [ ! -e "$CFG/anfs/tools/fake/fake.local.env" ]
}

@test "update -n and remove -n: say what would change, and change nothing (anfs-d955c)" {
  local f="$CFG/anfs/tools/fake/fake.local.env"
  t fake config set FAKE_X=5 -n
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAKE_X"*"would set"*"5"* ]]
  [ ! -e "$f" ]
  t fake config set FAKE_X=7
  local before
  before=$(cat "$f")
  t fake config remove FAKE_X FAKE_DIR --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"FAKE_X"*"would remove"* && "$output" == *"FAKE_DIR"*"would skip"* ]]
  t fake config set FAKE_X=9 -n
  [ "$(cat "$f")" = "$before" ]
}

@test "list --export: eval'd in a clean bash it sets the values; env rows and empty defaults are left out" {
  printf "FAKE_DIR='/a b'\n" > "$CFG/anfs/tools/fake/fake.local.env"
  t FAKE_ON=9 fake config list --export
  [ "$status" -eq 0 ]
  [[ "$output" != *FAKE_ON* && "$output" != *FAKE_EMPTY* ]]
  run env -i /bin/bash -c 'eval "$1"; printf "%s|%s|%s\n" "$FAKE_X" "$FAKE_DIR" "${FAKE_ON-unset}"' _ "$output"
  [ "$output" = "120|/a b|unset" ]
}

@test "completion: show, update and remove complete the declared names, set as NAME=" {
  t fake __complete config show ""
  [ "$output" = "$(printf 'FAKE_X\nFAKE_DIR\nFAKE_ON\nFAKE_EMPTY')" ]
  t fake __complete config set ""
  [ "${lines[0]}" = "FAKE_X=" ]
  t fake __complete config remove FAKE_X ""
  [ "${lines[1]}" = "FAKE_DIR" ]
}

@test "help: the group names the files and the precedence" {
  t fake help config
  # sectioned help wraps the details: the words, wherever the lines break
  [[ "$(tr -s ' \n' '  ' <<< "$output")" == *"Settings in ~/.config/anfs/tools/fake: fake.local.env over fake.env (shipped), the environment over both"* ]]
  [[ "$output" == *"  update, set "* ]]
  [[ "$output" == *"  remove, rm "* ]]
}

# --- anfs and pcm -------------------------------------------------------------------------------

@test "anfs config list: ANFS_* and HOMEBREW_NO_*, nothing of pcm's; ANFS_JOB from the environment only" {
  mkdir -p "$CFG/anfs/tools/pcm"
  ln -s "$PKGS/pcm/home/.config/anfs/tools/pcm/pcm.env" "$CFG/anfs/tools/pcm/pcm.env"
  t anfs config list
  [ "$status" -eq 0 ]
  [[ "$output" == *"ANFS_UPDATE_CACHE_DURATION"$'\t'"86400"$'\t'"shipped"* ]]
  [[ "$output" == *"HOMEBREW_NO_AUTO_UPDATE"$'\t'"1"$'\t'"shipped"* ]]
  [[ "$output" == *"HOMEBREW_NO_ENV_HINTS"* && "$output" != *ANFS_PCM_* && "$output" != *ANFS_JOB* ]]
  # j must be a job (lib/anfs/job.sh: the installed anfs stops on one that is not); it has no
  # copy of anfs, so the installed one runs and says so on stderr
  mkdir -p "$HOME/work/j" && echo 'branch: j' > "$HOME/work/j/.job.yml"
  t ANFS_JOB=j anfs config list
  [[ "$output" == *"ANFS_JOB"$'\t'"j"$'\t'"env"* ]]
  t ANFS_JOB=j anfs config show ANFS_JOB
  [ "${lines[0]}" = "anfs: running job j" ] && [ "${lines[1]}" = j ]
  # a line in anfs.local.env is ignored, with the loader's warning, and gives no row
  printf 'ANFS_JOB=x\n' > "$CFG/anfs/anfs.local.env"
  t anfs config list
  [[ "$output" != *ANFS_JOB$'\t'* ]]
}

@test "anfs config list --all: every tool's, by TOOL; pcm's rows when pcm.env is there, none when not" {
  t anfs config list --all
  [ "$status" -eq 0 ]
  [[ "$output" == "ANFS_"*$'\n'"ANFS_UPDATE_CACHE_DURATION"$'\t'*$'\t'"anfs"$'\n'* && "$output" != *ANFS_PCM_* ]]
  mkdir -p "$CFG/anfs/tools/pcm"
  ln -s "$PKGS/pcm/home/.config/anfs/tools/pcm/pcm.env" "$CFG/anfs/tools/pcm/pcm.env"
  printf 'ANFS_PCM_HEALTH_TIMEOUT=300\n' > "$CFG/anfs/tools/pcm/pcm.local.env"
  t anfs config list --all
  [[ "$output" == *$'\n'"ANFS_PCM_HEALTH_TIMEOUT"$'\t'"setting"$'\t'"300"$'\t'"local"$'\t'"pcm"$'\n'* ]]
  [[ "$output" == *$'\n'"FAKE_X"$'\t'*$'\t'"fake"* ]]
  t anfs config list --all --json
  [[ "$output" == *'{"name":"ANFS_PCM_HEALTH_TIMEOUT","value":"300","from":"local","tool":"pcm","file":'* ]]
  t anfs config list --all --tool=pcm --from=local
  [ "$output" = $'ANFS_PCM_HEALTH_TIMEOUT\tsetting\t300\tlocal\tpcm' ]
  # a tool's files moved by its *_CONFIG_HOME
  mv "$CFG/anfs/tools/fake" "$HOME/elsewhere"
  t ANFS_FAKE_CONFIG_HOME="$HOME/elsewhere" anfs config list --all
  [[ "$output" == *$'\n'"FAKE_X"$'\t'*$'\t'"fake"* ]]
  # --export takes --all too; other tools have no --all
  t anfs config list --all --export
  [[ "$output" == *"export ANFS_PCM_HEALTH_TIMEOUT='300'"* && "$output" == *"export ANFS_UPDATE_CACHE_DURATION='86400'"* ]]
  t fake config list --all
  [ "$status" -eq 64 ]
}

@test "pcm: its own settings; ANFS_PMM_INSTALL is refused; anfs container config list is pcm config list" {
  mkdir -p "$CFG/anfs/tools/pcm"
  ln -s "$PKGS/pcm/home/.config/anfs/tools/pcm/pcm.env" "$CFG/anfs/tools/pcm/pcm.env"
  # containers is pcm's declared kind (anfs-k61py), as ppm's installed pcm gives it
  seed_kinds pcm
  t pcm config set ANFS_PCM_HEALTH_TIMEOUT=300
  [ "$status" -eq 0 ]
  grep -qx ANFS_PCM_HEALTH_TIMEOUT=300 "$CFG/anfs/tools/pcm/pcm.local.env"
  t pcm config set ANFS_PMM_INSTALL=x
  [ "$status" -eq 64 ]
  [ "$output" = "pcm config: ANFS_PMM_INSTALL is not a pcm setting (pcm config list)" ]
  t pcm config list
  [ "$status" -eq 0 ]
  pcm_out="$output"
  [[ "$pcm_out" == "ANFS_PCM_COMPOSE"* && "$pcm_out" == *"ANFS_PCM_HEALTH_TIMEOUT"$'\t'"300"$'\t'"local"* ]]
  t anfs container config list
  [ "$status" -eq 0 ]
  [ "$output" = "$pcm_out" ]
}

# --- Layers (anfs-qw88) ---------------------------------------------------------------------------
# A layer's <tool>.env replaces core's whole when linked (core AGENTS.md "Configuration"), and may
# lack lines core's has. The declared names are every installed layer's, core's included, read from
# the sources: what the linked copy lacks is still a setting; list shows it and says so.

# The checkout of organisation <org>'s package source, relative to the sources: core's is the tool's
# own organisation's (anfs) delegated source core, sources/anfs/kernel (_ANFS_CORE_DIR); any other
# organisation's its default source, sources/<org>/anfs
srcdir() { if [[ "$1" == anfs ]]; then echo anfs/kernel; else echo "$1/anfs"; fi; }

# An organisation's package's shipped file, and its ppm record when <installed> is given.
# Usage: layer <org> <pkg> <tool> <installed:yes|no> (the file's text on stdin)
layer() {
  local rel="anfs/tools/$3"
  [[ "$3" != anfs ]] || rel=anfs
  local d="$HOME/.local/share/anfs/sources/$(srcdir "$1")/packages/$2/home/.config/$rel"
  mkdir -p "$d"
  cat > "$d/$3.env"
  if [[ "$4" == yes ]]; then
    mkdir -p "$HOME/.local/state/anfs/tools/ppm/installed/$1"
    printf 'version: 0.1.0\nfiles:\n  - ".config/%s/%s.env"\n' "$rel" "$3" > "$HOME/.local/state/anfs/tools/ppm/installed/$1/$2.yml"
  fi
}

# Link ~/.config/anfs/tools/<tool>/<tool>.env to <org>'s copy, relative, as ppm links it
link_layer() {
  local rel="anfs/tools/$3" up=../../../..
  [[ "$3" != anfs ]] || { rel=anfs up=../..; }
  rm -f "$CFG/$rel/$3.env"
  ln -s "$up/.local/share/anfs/sources/$(srcdir "$1")/packages/$2/home/.config/$rel/$3.env" "$CFG/$rel/$3.env"
}

xdg() {
  t XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" "$@"
}

@test "layers: a name core declares and the linked layer's copy lacks is a setting: update, show, list" {
  layer anfs fake fake yes <<'EOF2'
#FAKE_X=120
#FAKE_CORE=core-default
FAKE_ACTIVE=7
EOF2
  layer me fake fake yes <<'EOF2'
# the person's copy, older than core's
#FAKE_X=60
EOF2
  layer other fake fake no <<'EOF2'
#FAKE_OTHER=1
EOF2
  link_layer me fake fake
  xdg fake config list
  [ "$status" -eq 0 ]
  # the linked copy's value wins; core's names follow, core's commented one a default, its active one
  # FROM layer (nothing loads it: the linked copy is the one read)
  [[ "$output" == *"$(printf 'FAKE_X\t60\tdefault\tfake')"* ]]
  [[ "$output" == *"$(printf 'FAKE_CORE\tcore-default\tdefault\tfake')"* ]]
  [[ "$output" == *"$(printf 'FAKE_ACTIVE\t7\tlayer\tfake')"* ]]
  # one line says the copy lacks core's names; a source not installed contributes nothing
  [[ "$output" == *"fake.env (me/fake) lacks settings anfs/fake declares: FAKE_CORE FAKE_ACTIVE"* ]]
  [[ "$output" != *FAKE_OTHER* ]]
  xdg fake config show FAKE_CORE
  [ "$status" -eq 0 ] && [ "$output" = core-default ]
  xdg fake config show FAKE_ACTIVE
  [ "$status" -eq 1 ] && [ -z "$output" ]
  xdg fake config set FAKE_CORE=mine
  [ "$status" -eq 0 ]
  grep -qx 'FAKE_CORE=mine' "$CFG/anfs/tools/fake/fake.local.env"
  xdg fake config list --from=local
  [[ "$output" == *"$(printf 'FAKE_CORE\tmine\tlocal\tfake')"* ]]
  xdg fake config set FAKE_OTHER=1
  [ "$status" -eq 64 ]
  # completion offers core's names too
  xdg fake __complete config set ''
  [[ "$output" == *FAKE_CORE=* ]]
  # --export leaves out what nothing loads
  xdg fake config list --export
  [[ "$output" != *FAKE_ACTIVE* ]]
}

@test "layers: anfs config set ANFS_SERVICE_PATH works when the person's anfs.env lacks it" {
  layer anfs core anfs yes < "$PKGS/core/home/.config/anfs/anfs.env"
  layer me core anfs yes <<'EOF2'
ANFS_QUIET_SKIPPED_REPOS=true
EOF2
  link_layer me core anfs
  xdg anfs config set "ANFS_SERVICE_PATH=~/bin"
  [ "$status" -eq 0 ]
  grep -qx 'ANFS_SERVICE_PATH=~/bin' "$CFG/anfs/anfs.local.env"
  xdg anfs config show ANFS_SERVICE_PATH
  [ "$output" = "$HOME/bin" ]
  xdg anfs config list
  [[ "$output" == *"anfs.env (me/core) lacks settings anfs/core declares:"*ANFS_SERVICE_PATH* ]]
}

@test "layers: config validate when the person's anfs.env lacks core's Context: a run's own names and the shell's ANFS_LIB never warn (anfs-363i6)" {
  layer anfs core anfs yes < "$PKGS/core/home/.config/anfs/anfs.env"
  layer me core anfs yes <<'EOF2'
ANFS_QUIET_SKIPPED_REPOS=true
EOF2
  link_layer me core anfs
  # anfs shell init exports anfs.local.env's ANFS_LIB: the same value is no override
  printf 'ANFS_LIB=%s\n' "$LIB" > "$CFG/anfs/anfs.local.env"
  xdg ANFS_LIB="$LIB" ANFS_ACTOR=agent:abcd1234 ANFS_SCOPE_RUN=1 ANFS_TYPOED_NAME=1 anfs config validate --json
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '[.[] | select(.status != "ok") | .thing + " " + .rule] | join(",")' <<< "$output")" = \
    "ANFS_TYPOED_NAME config.declared" ] || { echo "$output"; false; }
  # another library than the file's is an override
  printf 'ANFS_LIB=%s\n' "$HOME/elsewhere" > "$CFG/anfs/anfs.local.env"
  xdg ANFS_LIB="$LIB" anfs config validate --json
  [ "$(jq -r '[.[] | select(.status != "ok") | .thing + " " + .rule] | join(",")' <<< "$output")" = \
    "ANFS_LIB config.env" ] || { echo "$output"; false; }
}

@test "layers: a linked copy that lacks nothing says nothing" {
  layer anfs fake fake yes <<'EOF2'
#FAKE_X=120
EOF2
  layer me fake fake yes <<'EOF2'
#FAKE_X=60
#FAKE_MINE=1
EOF2
  link_layer me fake fake
  xdg fake config list
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'FAKE_X\t60\tdefault\tfake\nFAKE_MINE\t1\tdefault\tfake')" ]
}

@test "a list's settings (anfs-0dy7o): set takes one, its keys checked; show reads it; list shows it when set; rm takes it out" {
  sed -e 's/^cli_cmd show .*/cli_cmd "thing list" "The things" --table "NAME:name STATUS:status"/' \
    -e 's/^cmd_show() .*/cmd_thing_list() { { anfs_row b up; anfs_row a down; } | anfs_table; }/' \
    -e 's/^CLI_TOOL=fake /cli_group thing "Things"; CLI_TOOL=fake /' "$HOME/.local/bin/fake" > "$HOME/.local/bin/fake2"
  mv "$HOME/.local/bin/fake2" "$HOME/.local/bin/fake"; chmod +x "$HOME/.local/bin/fake"
  t fake thing ls
  [ "$status" -eq 0 ] && [ "$output" = $'b\tup\na\tdown' ]
  # not set: no value, not listed
  t fake config show ANFS_FAKE_THING_LIST_SORT
  [ "$status" -eq 1 ] && [ -z "$output" ]
  t fake config list --columns=name
  [[ "$output" != *THING_LIST* ]]
  # a key the list does not have: refused, naming the keys
  t fake config set ANFS_FAKE_THING_LIST_SORT=nme
  [ "$status" -eq 64 ] && [[ "$output" == *"ANFS_FAKE_THING_LIST_SORT: no key 'nme' (fake thing list's: name status)"* ]]
  [ ! -e "$CFG/anfs/tools/fake/fake.local.env" ]
  # a list's setting of no list: no setting
  t fake config set ANFS_FAKE_OTHER_LIST_SORT=name
  [ "$status" -eq 64 ] && [[ "$output" == *"is not a fake setting"* ]]
  t fake config set ANFS_FAKE_THING_LIST_SORT=-name ANFS_FAKE_THING_LIST_COLUMNS=status
  [ "$status" -eq 0 ]
  [ "$(grep THING "$CFG/anfs/tools/fake/fake.local.env")" = $'ANFS_FAKE_THING_LIST_SORT=-name\nANFS_FAKE_THING_LIST_COLUMNS=status' ]
  t fake thing ls --columns=name
  [ "$output" = $'b\na' ]
  t fake config show ANFS_FAKE_THING_LIST_SORT
  [ "$output" = -name ]
  t fake config list --name='*THING*'
  [ "$output" = "$(printf '%s\t%s\t%s\tfake\n' ANFS_FAKE_THING_LIST_SORT -name local ANFS_FAKE_THING_LIST_COLUMNS status local)" ]
  # the environment's, listed FROM env, and no config.declared warning (a local one neither)
  t ANFS_FAKE_THING_LIST_SORT=name fake config list --name='*SORT'
  [ "$output" = "$(printf '%s\t%s\t%s\tfake' ANFS_FAKE_THING_LIST_SORT name env)" ]
  t fake config validate --json
  [ "$(jq -r '[.[] | select(.rule == "config.declared")] | length' <<< "$output")" = 0 ] || { echo "$output"; false; }
  t fake config rm ANFS_FAKE_THING_LIST_SORT ANFS_FAKE_THING_LIST_COLUMNS
  [ "$status" -eq 0 ]
  t fake thing ls
  [ "$output" = $'b\tup\na\tdown' ]
}
