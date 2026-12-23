#!/usr/bin/env bats
# anfs/anfs-temp's hooks (install.sh): the anfs layer's setup file, read from beside the anfs this
# ppm runs with (a fake prefix's share/anfs/setup.d/anfs.yml; core's own in one test), its stacks and packages
# installed when not there, recorded, and removed by pre_remove, last first; a reinstall and an
# implode remove nothing. stm and ppm are stubs in the fake prefix's bin that log and keep their
# records in the temp HOME; nothing real is installed. And the two door packages' brew: entries.
#   bats packages/anfs-temp/tests/anfs-temp.bats </dev/null

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

load ../../anfs/tests/not

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  KERNEL="$(cd "$PKG/../.." && pwd)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  ANFS_STATE_HOME="$HOME/.local/state/anfs"
  INSTALLED="$HOME/.local/state/ppm/installed"
  LOG="$T/calls"
  mkdir -p "$HOME" "$INSTALLED" "$ANFS_STATE_HOME/stacks" "$T/prefix/bin" "$T/prefix/share/anfs/setup.d"
  : > "$LOG"
  # the prefix: an anfs layer's setup file, as the anfs formula links it (core's own: the last test)
  printf 'stacks: [anfs/system]\npackages: [anfs/host]\n' > "$T/prefix/share/anfs/setup.d/anfs.yml"
  ANFS_DISTRO_BIN="$T/prefix/bin"
  # stm and ppm: log, and keep the records the hook reads (stm's stack record, ppm's tracker);
  # FAIL=<word> fails the call that has it
  cat > "$ANFS_DISTRO_BIN/stm" <<SH
#!/bin/bash
echo "stm \$*" >> "$LOG"
[[ -z "\${FAIL:-}" || " \$* " != *" \$FAIL "* ]] || exit 1
f="$ANFS_STATE_HOME/stacks/\$2.yml"
case "\$1" in install) mkdir -p "\${f%/*}" && : > "\$f" ;; remove) rm -f "\$f" ;; esac
SH
  cat > "$ANFS_DISTRO_BIN/ppm" <<SH
#!/bin/bash
echo "ppm \$*" >> "$LOG"
[[ -z "\${FAIL:-}" || " \$* " != *" \$FAIL "* ]] || exit 1
f="$INSTALLED/\${@: -1}.yml"
case "\$1" in install) mkdir -p "\${f%/*}" && : > "\$f" ;; remove) rm -f "\$f" ;; esac
SH
  chmod +x "$ANFS_DISTRO_BIN"/*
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

@test "the fleet door's machine: the anfs layer's stack, then its package, installed and recorded, said" {
  run post_install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "$(printf '%s\n' 'stm install anfs/system -y' 'ppm install -y anfs/host')" ]
  [ "$(cat "$ANFS_STATE_HOME/anfs-temp")" = "$(printf '%s\n' 'stack anfs/system' 'package anfs/host')" ]
  grep -q "notice: the anfs layer: installed stack anfs/system, package anfs/host (ppm remove anfs/anfs-temp removes them)" "$T/notes"
}

@test "the anfs layer there already (the anfs door, the person's): nothing installed, nothing recorded" {
  mkdir -p "$ANFS_STATE_HOME/stacks/anfs" && : > "$ANFS_STATE_HOME/stacks/anfs/system.yml"
  mkdir -p "$INSTALLED/anfs" && : > "$INSTALLED/anfs/host.yml"
  run post_install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -z "$(calls)" ]
  [ ! -e "$ANFS_STATE_HOME/anfs-temp" ]
  grep -q "the anfs layer was here already" "$T/notes"
}

@test "remove: what it installed goes, last first; what was there before stays" {
  # the package was the person's before: only the stack is anfs-temp's
  mkdir -p "$INSTALLED/anfs" && : > "$INSTALLED/anfs/host.yml"
  post_install
  [ "$(cat "$ANFS_STATE_HOME/anfs-temp")" = "stack anfs/system" ]
  : > "$LOG"
  run pre_remove
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "stm remove anfs/system" ]
  [ -f "$INSTALLED/anfs/host.yml" ]
  [ ! -e "$ANFS_STATE_HOME/anfs-temp" ]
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
  [ "$(cat "$ANFS_STATE_HOME/anfs-temp")" = "$(printf '%s\n' 'stack anfs/system' 'package anfs/host')" ]
}

@test "a reinstall (ppm install -r) removes nothing and keeps the record; ppm's implode removes nothing and drops it" {
  post_install
  : > "$LOG"
  keep_tracker=true run pre_remove
  [ "$status" -eq 0 ] && [ -z "$(calls)" ] && [ -s "$ANFS_STATE_HOME/anfs-temp" ]
  ignore_by=true run pre_remove
  [ "$status" -eq 0 ] && [ -z "$(calls)" ]
  [ ! -e "$ANFS_STATE_HOME/anfs-temp" ]
}

@test "an install that fails part way keeps the record of what it did, for the next try's remove" {
  FAIL=anfs/host run post_install
  [ "$status" -ne 0 ]
  [[ "$output" == *"ppm install anfs/host failed"* ]]
  [ "$(cat "$ANFS_STATE_HOME/anfs-temp")" = "stack anfs/system" ]
  run post_install
  [ "$status" -eq 0 ]
  [ "$(cat "$ANFS_STATE_HOME/anfs-temp")" = "$(printf '%s\n' 'stack anfs/system' 'package anfs/host')" ]
}

@test "no anfs layer's setup file beside this anfs: the install fails, naming the formula" {
  rm -f "$T/prefix/share/anfs/setup.d/anfs.yml"
  run post_install
  [ "$status" -ne 0 ]
  [[ "$output" == *"no anfs layer's setup file"*"brew install anfs-io/tap/anfs"* ]]
  [ -z "$(calls)" ]
}

@test "the two doors' packages: anfs-temp brews the anfs formula (layer anfs), fleet the fleet formula" {
  [ "$(yq -r '.brew | join(" ")' "$PKG/package.yml")" = "anfs-io/tap/anfs" ]
  [ "$(yq -r '.meta.layer' "$PKG/package.yml")" = anfs ]
  [ "$(yq -r '.brew | join(" ")' "$KERNEL/packages/fleet/package.yml")" = "anfs-io/tap/fleet" ]
  [ "$(yq -r '.meta.layer' "$KERNEL/packages/fleet/package.yml")" = fleet ]
  # both are anfs's own formulas, which ppm brews only where anfs is Homebrew's (lib/ppm/anfs.sh)
  source "$KERNEL/distro/lib/ppm/anfs.sh"
  [[ " $PPM_ANFS_FORMULA ${PPM_ANFS_ABOVE[*]} " == *" anfs-io/tap/anfs "* ]]
  [[ " $PPM_ANFS_FORMULA ${PPM_ANFS_ABOVE[*]} " == *" anfs-io/tap/fleet "* ]]
}

@test "core's anfs layer's setup file: the hook installs what it names, stacks first, as anfs setup does" {
  cp "$KERNEL/distro/share/anfs/setup.d/anfs.yml" "$T/prefix/share/anfs/setup.d/anfs.yml"
  local f="$T/prefix/share/anfs/setup.d/anfs.yml" want
  want=$( { yq -r '(.stacks // [])[] | "stm install " + . + " -y"' "$f"; yq -r '(.packages // [])[] | "ppm install -y " + .' "$f"; } )
  [ -n "$want" ]
  run post_install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(calls)" = "$want" ]
}

@test "install_check (ppm install -n): one line per change, nothing changed; what is there is not listed" {
  run install_check
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' "stm install anfs/system (the anfs layer's; ppm remove anfs/anfs-temp removes it)" "ppm install anfs/host (the anfs layer's; ppm remove anfs/anfs-temp removes it)")" ]
  [ -z "$(calls)" ] && [ ! -e "$ANFS_STATE_HOME/anfs-temp" ]
  mkdir -p "$INSTALLED/anfs" && : > "$INSTALLED/anfs/host.yml"
  run install_check
  [ "$output" = "stm install anfs/system (the anfs layer's; ppm remove anfs/anfs-temp removes it)" ]
  # no formula brewed yet (a Homebrew anfs): core's source's file says
  rm -f "$T/prefix/share/anfs/setup.d/anfs.yml"
  ANFS_CORE_DIR="$T/core"
  mkdir -p "$T/core/distro/share/anfs/setup.d"
  printf 'stacks: [anfs/other]\n' > "$T/core/distro/share/anfs/setup.d/anfs.yml"
  run install_check
  [ "$output" = "stm install anfs/other (the anfs layer's; ppm remove anfs/anfs-temp removes it)" ]
}
