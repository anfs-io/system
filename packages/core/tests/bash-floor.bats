#!/usr/bin/env bats
# lib/anfs/validate.sh's anfs_validate_bash (anfs-s6ld2): the bash floor's rules a package's,
# container's or tool's validate runs over its files. bash.shebang: a /bin/bash shebang (macOS's
# 3.2) fails, a machine image's guest files are not looked at; bash.bootstrap: a file written for
# the older bash fails unless the bootstrap set (lib/anfs/bootstrap.list) names it. Markdown is
# never looked at. In process, on fixtures in the test's temp dir; and the kernel's own distro/
# and install.sh, against the real list.
# Run: timeout 120 bats packages/core/tests/bash-floor.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  REPO=$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)
  REAL_LIB="$REPO/distro/lib/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  # the list the rules read: lib/anfs/bootstrap.list beside the validate.sh that runs
  LIBD="$T/lib"
  mkdir -p "$LIBD" "$T/pkg/tests" "$T/pkg/images/guest" "$T/pkg/home/.local/bin"
  printf '# a comment\n\nkeep/old.sh\n' > "$LIBD/bootstrap.list"
}

# The rows of anfs_validate_bash <thing> <path>..., one "<rule> <status> <file>:<line>" each
rows() {
  run bash -c '
    set -euo pipefail
    ANFS_US=$'"'"'\x1f'"'"' _ANFS_LIB_DIR="$1"; shift
    source "$0/validate.sh"
    anfs_validate_bash "$@"
    for r in "${_ANFS_V_ROWS[@]}"; do
      IFS=$'"'"'\x1f'"'"' read -r _ th ru st de fi li _ <<< "$r"
      echo "$ru $st ${fi#$T/}${li:+:$li}"
    done' "$REAL_LIB" "$LIBD" "$@"
}

@test "clean files: one ok row each rule" {
  printf '#!/usr/bin/env bash\nmapfile -t a < <(echo x)\n' > "$T/pkg/home/.local/bin/tool"
  T="$T" rows thing "$T/pkg"
  [ "$status" -eq 0 ]
  [ "$output" = "bash.shebang ok 
bash.bootstrap ok " ]
}

@test "a /bin/bash shebang fails, a test's fake written with one too; a guest's files and Markdown are not looked at" {
  printf '#!/bin/bash\necho hi\n' > "$T/pkg/home/.local/bin/tool"
  printf '@test x {\n  printf "#!/bin/bash\\necho fake\\n" > "$BATS_TEST_TMPDIR/f"\n}\n' > "$T/pkg/tests/x.bats"
  printf '#!/bin/bash\n' > "$T/pkg/images/guest/test.sh"
  printf 'Never `#!/bin/bash`.\n' > "$T/pkg/README.md"
  printf '#!/bin/bashful\n' > "$T/pkg/home/.local/bin/other"
  T="$T" rows thing "$T/pkg"
  [ "$status" -eq 0 ]
  [[ "$output" == *"bash.shebang fail pkg/home/.local/bin/tool:1"* ]]
  [[ "$output" == *"bash.shebang fail pkg/tests/x.bats:2"* ]]
  [[ "$output" != *images* && "$output" != *README* && "$output" != *other* ]]
  [[ "$output" == *"bash.bootstrap ok"* ]]
}

@test "written for the older bash outside the bootstrap set fails; the set's files pass; one row a file" {
  mkdir -p "$T/pkg/keep"
  printf '#!/usr/bin/env bash\n# Bash 3.2 and 5: it runs anywhere\n# 3.2-safe too\n' > "$T/pkg/hook"
  printf '@test "under macOS'"'"'s bash 3.2" { :; }\n' > "$T/pkg/tests/old.bats"
  printf '# BOOTSTRAP SET: this runs first\n' > "$T/pkg/keep/old.sh"
  T="$T" rows thing "$T/pkg"
  [ "$status" -eq 0 ]
  [[ "$output" == *"bash.bootstrap fail pkg/hook:2"* ]]
  [[ "$output" != *"pkg/hook:3"* ]]
  [[ "$output" == *"bash.bootstrap fail pkg/tests/old.bats:1"* ]]
  [[ "$output" != *keep/old.sh* ]]
  [[ "$output" == *"bash.shebang ok"* ]]
}

@test "no list: nothing is exempt" {
  rm "$LIBD/bootstrap.list"
  mkdir -p "$T/pkg/keep"
  printf '# BOOTSTRAP SET\n' > "$T/pkg/keep/old.sh"
  T="$T" rows thing "$T/pkg"
  [[ "$output" == *"bash.bootstrap fail pkg/keep/old.sh:1"* ]]
}

@test "the bootstrap set: every file it names exists, says so in its header and parses under /bin/bash" {
  local e n=0 old=/bin/bash
  while IFS= read -r e; do
    [[ -z "$e" || "$e" == "#"* ]] && continue
    [[ -f "$REPO/$e" ]] || { echo "$e: in bootstrap.list, not in the kernel"; return 1; }
    n=$((n + 1))
    [[ "$e" == *.bats ]] && continue
    grep -q 'BOOTSTRAP SET' "$REPO/$e" || { echo "$e: no BOOTSTRAP SET header"; return 1; }
    if [[ -x "$old" ]] && "$old" -c '[ "${BASH_VERSINFO[0]}" -lt 5 ]'; then
      "$old" -n "$REPO/$e" || { echo "$e does not parse under $old"; return 1; }
    fi
  done < "$REAL_LIB/bootstrap.list"
  (( n >= 7 ))
}

@test "install.sh's bootstrap libraries are in the set" {
  local f
  for f in $(sed -n 's/^ANFS_BOOTSTRAP_LIBS="\(.*\)"$/\1/p' "$REPO/install.sh"); do
    grep -qx "distro/lib/anfs/$f" "$REAL_LIB/bootstrap.list" || { echo "lib/anfs/$f"; return 1; }
  done
  # --dev's: the paths register's reader in the set, the register a data file beside it
  for f in $(sed -n 's/^ANFS_DEV_LIBS="\(.*\)"$/\1/p' "$REPO/install.sh"); do
    if [[ "$f" == *.sh ]]; then grep -qx "distro/lib/anfs/$f" "$REAL_LIB/bootstrap.list" || { echo "lib/anfs/$f"; return 1; }
    else [[ -f "$REPO/distro/lib/anfs/$f" ]] || { echo "lib/anfs/$f"; return 1; }
    fi
  done
  for f in $(sed -n 's/^PPM_BOOTSTRAP_LIBS="\(.*\)"$/\1/p' "$REPO/install.sh"); do
    grep -qx "distro/lib/ppm/$f" "$REAL_LIB/bootstrap.list" || { echo "lib/ppm/$f"; return 1; }
  done
}

@test "the kernel holds the floor: no fail in install.sh, distro/ and packages/, against the real list" {
  LIBD="$REAL_LIB"
  rows kernel "$REPO/install.sh" "$REPO/distro" "$REPO/packages"
  echo "$output"
  [ "$status" -eq 0 ]
  ! grep ' fail ' <<< "$output" || { echo "$output" | grep ' fail '; return 1; }
  [[ "$output" == *"bash.shebang ok"* && "$output" == *"bash.bootstrap ok"* ]]
}
