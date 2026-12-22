#!/usr/bin/env bats
# What a test may share with this machine: nothing that belongs to the live install. Two jobs run their
# suites at once on one machine (anfs work, in the anfs-dev source), and a pmm really running
# machines there keeps their sockets in /tmp/pmm-<uid>, which a pmm implode deletes. So no suite
# may name that directory, point a *_HOME at a real home, write under the real ~, or kill by
# pattern.
#
# Checked: every suite's bats files, helpers, stubs and e2e scripts. Not checked: the round trips
# and their harness, whose ~ and /home are a test box's, and anfs-dev's suites (its own repo).
# On Linux the live socket directory is pmm/ under XDG_RUNTIME_DIR (/run/user/<uid>) instead, and
# no suite may name that either. What a grep cannot see, a suite that never sets PMM_SOCK_DIR, pmm
# refuses itself under bats, both defaults (sock_dir_path in lib/pmm/core.sh).
# Run: bats packages/anfs/tests/

load not  # not <command>: anfs/tests/not.bash

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  # the live socket directory, by $(id -u), $UID, a $uid of the test's own, or a number
  SOCK_RE='/tmp/pmm-(\$\(id -u\)|\$\{?[A-Za-z_]*(UID|uid)\}?|[0-9]+)([^0-9A-Za-z_-]|$)'
  # Linux's: pmm/ under $XDG_RUNTIME_DIR, or under /run/user/<uid> spelled out
  RUNTIME_RE='(\$\{?XDG_RUNTIME_DIR(:-[^}]*)?\}?|/run/user/[^/"]+)/pmm([^0-9A-Za-z_-]|$)'
}

# The files the rule covers, one per line
covered() {
  find "$REPO"/packages/*/tests -type f \( -name '*.bats' -o -name '*.bash' -o -name e2e -o -path '*/stubs/*' \) \
    ! -name isolation.bats | LC_ALL=C sort
}

# grep -nE <pattern> over the covered files; prints the matches
matches() {
  local f
  while IFS= read -r f; do
    grep -nHE -- "$1" "$f" || true
  done < <(covered)
}

@test "the patterns catch what they are for" {
  PROBE="$BATS_TEST_TMPDIR/probe.bash"
  # shellcheck disable=SC2016
  printf '%s\n' 'd=/tmp/pmm-$uid' 'd=/tmp/pmm-${uid}' 'd=/tmp/pmm-$UID' > "$PROBE"
  covered() { echo "$PROBE"; }
  run matches "$SOCK_RE"
  [ "${#lines[@]}" -eq 3 ]
}

@test "the rule covers every suite" {
  run covered
  [[ "$output" == *"/pmm/tests/helper.bash"* && "$output" == *"/pmm/tests/e2e"* && "$output" == *"/wsm/tests/"* ]]
}

@test "no test names the live socket directory, /tmp/pmm-<uid>" {
  run matches "$SOCK_RE"
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "no test names Linux's live socket directory, pmm/ under XDG_RUNTIME_DIR" {
  run matches "$RUNTIME_RE"
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "the runtime pattern catches what it is for, and not a test's own directory" {
  PROBE="$BATS_TEST_TMPDIR/probe.bash"
  # shellcheck disable=SC2016
  printf '%s\n' 'd=$XDG_RUNTIME_DIR/pmm' 'd="${XDG_RUNTIME_DIR}/pmm"' 'd=/run/user/1000/pmm' 'd=/run/user/$(id -u)/pmm/' \
    'd=$T/run/pmm' 'export XDG_RUNTIME_DIR="/run/user/$(id -u)"' 'd=$XDG_RUNTIME_DIR/pmm-bats' > "$PROBE"
  covered() { echo "$PROBE"; }
  run matches "$RUNTIME_RE"
  [ "${#lines[@]}" -eq 4 ] || { echo "$output"; return 1; }
}

@test "no test kills by pattern" {
  run matches '(^|[^A-Za-z_])(pkill|killall)([^A-Za-z_]|$)'
  [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "no test points a *_HOME at a real home, or writes under the real ~" {
  run matches '_HOME="?(~|/Users/|/home/)'
  [ -z "$output" ] || { echo "$output"; return 1; }
  # a literal ~ is the real home whatever HOME the test set (expected output may show one: it is
  # how the tools display a path under the test HOME)
  run matches '(^|[[:space:];|&(])(rm|mkdir|cp|mv|ln|touch|chmod|rmdir)[[:space:]][^#]*[[:space:]]~/|(^|[^-])>>?[[:space:]]*~/'
  [ -z "$output" ] || { echo "$output"; return 1; }
  # nor spells out the home of whoever runs the suite
  local home
  home=$(cd "$HOME" && pwd -P)
  run bash -c 'while IFS= read -r f; do grep -nHF -- "$1/." "$f" || true; done' _ "$home" < <(covered)
  [ -z "$output" ] || { echo "$output"; return 1; }
}

# The variables a run or a session leaves in the environment, which a test must not inherit:
# ANFS_WORK runs a job's copy on live data (lib/anfs/work.sh); under anfsd every run has ANFS_RUN
# (anfs agents redispatch refuses with it), ANFS_AS, ANFS_ACTOR, ANFS_SPACE and ANFS_EVENTS_SPOOL;
# an agent harness leaves its own, under the prefixes ANFS_TEST_UNSET names (its stack package
# exports them)
RUN_VARS="ANFS_WORK ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENTS_SPOOL"

# What <file> unsets (continued lines joined, comments dropped), one name per line (<P>* for
# "${!<P>@}", every variable under the prefix: ANFS_* covers each ANFS_ one; HARNESS* for the
# standard form, every variable under the prefixes ANFS_TEST_UNSET names); with the helpers it
# loads
unsets() {
  local f="$1" l
  [[ -f "$f" ]] || return 0
  sed -e :a -e '/\\$/N; s/\\\n//; ta' "$f" | sed 's/#.*//' | while IFS= read -r l; do
    if [[ "$l" =~ ^[[:space:]]*unset[[:space:]] ]]; then
      # shellcheck disable=SC2016 # the standard form, as written
      if [[ "$l" == *'$(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)'* ]]; then
        echo 'HARNESS*'
        l="${l/'$(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)'/}"
      fi
      for w in ${l#*unset}; do
        [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && echo "$w"
        [[ ! "$w" =~ ^\"\$\{!([A-Za-z_][A-Za-z0-9_]*)@\}\"$ ]] || echo "${BASH_REMATCH[1]}*"
      done
      continue
    fi
    if [[ "$l" =~ ^[[:space:]]*load[[:space:]]+([^[:space:]]+) ]]; then unsets "${f%/*}/${BASH_REMATCH[1]}.bash"; fi
  done
}

# 0 when what a file unsets (<have>, space-separated) covers <var>: by name, or a <P>* under its prefix
covers() {
  local h
  for h in $1; do
    # shellcheck disable=SC2053
    [[ "$h" != "$2" && ( "$h" != *'*' || "$2" != ${h%'*'}* ) ]] || return 0
  done
  return 1
}

@test "the unset reader: continued lines, a loaded helper, a harness's variables, a prefix" {
  D="$BATS_TEST_TMPDIR/d"
  mkdir -p "$D"
  printf '%s\n' 'unset A B \\' '  C  # D' 'load helper' > "$D/x.bats"
  # shellcheck disable=SC2016
  printf '%s\n' '  unset E $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)' > "$D/helper.bash"
  run unsets "$D/x.bats"
  [ "${lines[*]}" = 'A B C HARNESS* E' ] || { echo "$output"; return 1; }
  # shellcheck disable=SC2016
  printf '%s\n' 'unset "${!ANFS_@}" G' > "$D/z.bats"
  run unsets "$D/z.bats"
  [ "${lines[*]}" = 'ANFS_* G' ] || { echo "$output"; return 1; }
  covers "ANFS_* G" ANFS_RUN && covers "ANFS_* G" G && covers "HARNESS*" 'HARNESS*'
  not covers "ANFS_* G" HARNESS_X && not covers "ANFS_RUN" ANFS_WORK
}

@test "a suite that sets HOME unsets ANFS_WORK, a run's variables and a harness's (ANFS_TEST_UNSET), or the helper it loads does" {
  local f v have bad=""
  while IFS= read -r f; do
    [[ "$f" == *.bats || "$f" == *.bash ]] || continue
    grep -v '^[[:space:]]*#' "$f" | grep -qE '(^|[^A-Za-z0-9_])HOME=' || continue
    have=" $(unsets "$f" | tr '\n' ' ') "
    local miss=""
    for v in $RUN_VARS 'HARNESS*'; do covers "$have" "$v" || miss+=" $v"; done
    [[ -z "$miss" ]] || bad+="${f#"$REPO"/}:$miss"$'\n'
  done < <(covered)
  [ -z "$bad" ] || { printf '%s' "$bad"; return 1; }
}

# The suite guard, setup_suite.bash (anfs-ycgo): bats loads it from the first file's directory, so
# every suite's directory has it, a link to anfs's
@test "every suite's directory has the guard, setup_suite.bash, a link to anfs's" {
  local d bad=""
  for d in "$REPO"/packages/*/tests; do
    [[ "$d" == */packages/anfs/tests ]] && continue
    [[ "$(readlink "$d/setup_suite.bash" 2>/dev/null)" == ../../anfs/tests/setup_suite.bash ]] || bad+=" ${d#"$REPO"/}"
  done
  [ -z "$bad" ] || { echo "no guard:$bad"; return 1; }
}

# A probe suite run with the guard, as a host runs it: HOME is a fake real home exporting what a
# shell's rc does; <body> is its one test
guarded() {
  local P="$BATS_TEST_TMPDIR/probe" R="$BATS_TEST_TMPDIR/real"
  mkdir -p "$P" "$R/.local/bin" "$BATS_TEST_TMPDIR/elsewhere"
  ln -s "$REPO/packages/anfs/tests/setup_suite.bash" "$P/setup_suite.bash"
  ln -s ../../tool "$R/.local/bin/ppm"
  printf '@test probe {\n%s\n}\n' "$1" > "$P/probe.bats"
  run env HOME="$R" BIN_DIR="$R/.local/bin" PSM_CONFIG_HOME="$R/.config/psm" ELSEWHERE_HOME="$BATS_TEST_TMPDIR/elsewhere" \
    PPM_FPATH="/opt/x:$R/.local/share/zsh" BATS_LIB_PATH="$R/lib" PATH="$R/.local/bin:$PATH" bats "$P/probe.bats" </dev/null
}

@test "the guard unsets what names the real home, keeps the rest, takes the real ~/.local/bin off PATH" {
  # shellcheck disable=SC2016
  guarded '[ -z "${BIN_DIR+x}${PSM_CONFIG_HOME+x}${PPM_FPATH+x}" ] && [ -n "$ELSEWHERE_HOME" ] && [ -n "$BATS_LIB_PATH" ] && [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "the guard fails the run when the real ~/.local/bin loses an entry, naming it" {
  # shellcheck disable=SC2016
  guarded 'rm "$HOME/.local/bin/ppm"'
  [ "$status" -ne 0 ]
  [[ "$output" == *"lost or changed during this run"*"ppm ../../tool"* ]] || { echo "$output"; return 1; }
}
