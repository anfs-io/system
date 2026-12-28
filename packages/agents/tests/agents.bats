#!/usr/bin/env bats
# anfs/agents's hooks (install.sh): the agents layer's setup file, read from beside the anfs this
# ppm runs with (a fake prefix's share/anfs/setup.d/agents.yml; core's own in one test), its stacks and packages
# installed when not there, recorded, and removed by pre_remove, last first; a reinstall and an
# implode remove nothing. stm and ppm are stubs in the fake prefix's bin that log and keep their
# records in the temp HOME; nothing real is installed. And the two door packages' brew: entries.
#   bats packages/agents/tests/agents.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

load ../../core/tests/not

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  ANFS_STATE_HOME="$HOME/.local/state/anfs"
  INSTALLED="$HOME/.local/state/anfs/tools/ppm/installed"
  LOG="$T/calls"
  mkdir -p "$HOME" "$INSTALLED" "$ANFS_STATE_HOME/stacks" "$T/prefix/bin" "$T/prefix/share/anfs/setup.d"
  : > "$LOG"
  # the prefix: an agents layer's setup file, as the anfs-agents formula links it (core's own: the last test)
  printf 'stacks: [anfs/system]\npackages: [anfs/host]\n' > "$T/prefix/share/anfs/setup.d/agents.yml"
  _ANFS_DISTRO_BIN="$T/prefix/bin"
  # stm and ppm: log, and keep the records the hook reads (stm's stack record, ppm's tracker);
  # FAIL=<word> fails the call that has it
  cat > "$_ANFS_DISTRO_BIN/stm" <<SH
#!/usr/bin/env bash
echo "stm \$*" >> "$LOG"
[[ -z "\${FAIL:-}" || " \$* " != *" \$FAIL "* ]] || exit 1
f="$ANFS_STATE_HOME/stacks/\$2.yml"
case "\$1" in install) mkdir -p "\${f%/*}" && : > "\$f" ;; remove) rm -f "\$f" ;; esac
SH
  cat > "$_ANFS_DISTRO_BIN/ppm" <<SH
#!/usr/bin/env bash
echo "ppm \$*" >> "$LOG"
[[ -z "\${FAIL:-}" || " \$* " != *" \$FAIL "* ]] || exit 1
f="$INSTALLED/\${@: -1}.yml"
case "\$1" in install) mkdir -p "\${f%/*}" && : > "\$f" ;; remove) rm -f "\$f" ;; esac
SH
  chmod +x "$_ANFS_DISTRO_BIN"/*
  # ppm's functions the hooks call, as ppm has them
  meta_is_installed() { [[ -f "$INSTALLED/$1/$2.yml" ]]; }
  ppm_fail() { echo "fail: $*" >&2; return 1; }
  user_message() { echo "note: $*" >> "$T/notes"; }
  user_notice() { echo "notice: $*" >> "$T/notes"; }
  anfs_display() { echo "${1/#$HOME/~}"; }
  declare -gA CLI_OPT=()
  source "$PKG/install.sh"
}

calls() { cat "$LOG"; }

@test "the fleet door's machine: the agents layer's stack, then its package, installed and recorded, said" {
  run post_install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "$(printf '%s\n' 'stm install anfs/system -y' 'ppm install -y anfs/host')" ]
  [ "$(cat "$ANFS_STATE_HOME/agents")" = "$(printf '%s\n' 'stack anfs/system' 'package anfs/host')" ]
  grep -q "notice: the agents layer: installed stack anfs/system, package anfs/host (ppm remove anfs/agents removes them)" "$T/notes"
}

@test "the agents layer there already (the agents door, the person's): nothing installed, nothing recorded" {
  mkdir -p "$ANFS_STATE_HOME/stacks/anfs" && : > "$ANFS_STATE_HOME/stacks/anfs/system.yml"
  mkdir -p "$INSTALLED/anfs" && : > "$INSTALLED/anfs/host.yml"
  run post_install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -z "$(calls)" ]
  [ ! -e "$ANFS_STATE_HOME/agents" ]
  grep -q "the agents layer was here already" "$T/notes"
}

@test "remove: what it installed goes, last first; what was there before stays" {
  # the package was the person's before: only the stack is anfs/agents's
  mkdir -p "$INSTALLED/anfs" && : > "$INSTALLED/anfs/host.yml"
  post_install
  [ "$(cat "$ANFS_STATE_HOME/agents")" = "stack anfs/system" ]
  : > "$LOG"
  run pre_remove
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "stm remove anfs/system" ]
  [ -f "$INSTALLED/anfs/host.yml" ]
  [ ! -e "$ANFS_STATE_HOME/agents" ]
  # both its own: the package first, then the stack; -y passed on when the remove has it
  rm -f "$INSTALLED/anfs/host.yml"
  post_install
  : > "$LOG"
  CLI_OPT[yes]=true
  run pre_remove
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "$(printf '%s\n' 'ppm remove -y anfs/host' 'stm remove anfs/system -y')" ]
}

@test "remove: one that fails stops the removal (pre_remove 1), the record kept, said" {
  post_install
  : > "$LOG"
  FAIL=anfs/host run pre_remove
  [ "$status" -eq 1 ]
  [[ "$output" == *"what it installed is not all removed"* ]]
  [ "$(cat "$ANFS_STATE_HOME/agents")" = "$(printf '%s\n' 'stack anfs/system' 'package anfs/host')" ]
}

@test "a reinstall (ppm install -r) removes nothing and keeps the record; ppm's implode removes nothing and drops it" {
  post_install
  : > "$LOG"
  keep_tracker=true run pre_remove
  [ "$status" -eq 0 ] && [ -z "$(calls)" ] && [ -s "$ANFS_STATE_HOME/agents" ]
  ignore_by=true run pre_remove
  [ "$status" -eq 0 ] && [ -z "$(calls)" ]
  [ ! -e "$ANFS_STATE_HOME/agents" ]
}

@test "an install that fails part way keeps the record of what it did, for the next try's remove" {
  FAIL=anfs/host run post_install
  [ "$status" -ne 0 ]
  [[ "$output" == *"ppm install anfs/host failed"* ]]
  [ "$(cat "$ANFS_STATE_HOME/agents")" = "stack anfs/system" ]
  run post_install
  [ "$status" -eq 0 ]
  [ "$(cat "$ANFS_STATE_HOME/agents")" = "$(printf '%s\n' 'stack anfs/system' 'package anfs/host')" ]
}

@test "no agents layer's setup file beside this anfs: the install fails, naming the formula" {
  rm -f "$T/prefix/share/anfs/setup.d/agents.yml"
  run post_install
  [ "$status" -ne 0 ]
  [[ "$output" == *"no agents layer's setup file"*"brew install anfs-io/tap/anfs-agents"* ]]
  [ -z "$(calls)" ]
}

@test "the doors' packages: agents brews the anfs-agents formula (layer agents), fleet the anfs-fleet formula" {
  [ "$(yq -r '.brew | join(" ")' "$PKG/package.yml")" = "anfs-io/tap/anfs-agents" ]
  [ "$(yq -r '.meta.layer' "$PKG/package.yml")" = agents ]
  [ "$(yq -r '.brew | join(" ")' "$KERNEL/packages/fleet/package.yml")" = "anfs-io/tap/anfs-fleet" ]
  [ "$(yq -r '.meta.layer' "$KERNEL/packages/fleet/package.yml")" = fleet ]
  # both are anfs's own formulas, which ppm brews only where anfs is Homebrew's (lib/ppm/anfs.sh)
  source "$KERNEL/distro/lib/ppm/anfs.sh"
  [[ " $PPM_ANFS_FORMULA ${PPM_ANFS_ABOVE[*]} " == *" anfs-io/tap/anfs-agents "* ]]
  [[ " $PPM_ANFS_FORMULA ${PPM_ANFS_ABOVE[*]} " == *" anfs-io/tap/anfs-fleet "* ]]
  # the names before anfs-mku3m stay in kernel as stubs that name these (lib/ppm/rename.sh)
  [ "$(yq -r '.meta.renamed' "$KERNEL/packages/anfs-temp/package.yml")" = agents ]
  [ "$(yq -r '.depends | join(" ")' "$KERNEL/packages/anfs-temp/package.yml")" = agents ]
  [ "$(yq -r '.meta.renamed' "$KERNEL/packages/anfs/package.yml")" = core ]
}

@test "the record by its name before anfs-mku3m (anfs-temp) is the one read, moved once" {
  printf 'stack anfs/system\n' > "$ANFS_STATE_HOME/anfs-temp"
  mkdir -p "$ANFS_STATE_HOME/stacks/anfs" && : > "$ANFS_STATE_HOME/stacks/anfs/system.yml"
  run pre_remove
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "stm remove anfs/system" ]
  [ ! -e "$ANFS_STATE_HOME/anfs-temp" ] && [ ! -e "$ANFS_STATE_HOME/agents" ]
}

@test "core's agents layer's setup file: the hook installs what it names, stacks first, as anfs setup does" {
  cp "$KERNEL/distro/share/anfs/setup.d/agents.yml" "$T/prefix/share/anfs/setup.d/agents.yml"
  local f="$T/prefix/share/anfs/setup.d/agents.yml" want
  # each door's setup names its own door package (anfs-0ha10): either order ends the same
  [[ " $(yq -r '.packages | join(" ")' "$f") " == *" anfs/agents "* ]]
  [[ " $(yq -r '.packages | join(" ")' "$KERNEL/distro/share/anfs/setup.d/fleet.yml") " == *" anfs/fleet "* ]]
  # this package is never its own hook's to install
  want=$( { yq -r '(.stacks // [])[] | "stm install " + . + " -y"' "$f"; yq -r '(.packages // [])[] | select(. != "anfs/agents") | "ppm install -y " + .' "$f"; } )
  [ -n "$want" ]
  run post_install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "$want" ]
  not grep -q 'anfs/agents' "$ANFS_STATE_HOME/agents"
}

@test "install_check (ppm install -n): one line per change, nothing changed; what is there is not listed" {
  run install_check
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' "stm install anfs/system (the agents layer's; ppm remove anfs/agents removes it)" "ppm install anfs/host (the agents layer's; ppm remove anfs/agents removes it)")" ]
  [ -z "$(calls)" ] && [ ! -e "$ANFS_STATE_HOME/agents" ]
  mkdir -p "$INSTALLED/anfs" && : > "$INSTALLED/anfs/host.yml"
  run install_check
  [ "$output" = "stm install anfs/system (the agents layer's; ppm remove anfs/agents removes it)" ]
  # no formula brewed yet (a Homebrew anfs): core's source's file says
  rm -f "$T/prefix/share/anfs/setup.d/agents.yml"
  _ANFS_CORE_DIR="$T/core"
  mkdir -p "$T/core/distro/share/anfs/setup.d"
  printf 'stacks: [anfs/other]\n' > "$T/core/distro/share/anfs/setup.d/agents.yml"
  run install_check
  [ "$output" = "stm install anfs/other (the agents layer's; ppm remove anfs/agents removes it)" ]
}
