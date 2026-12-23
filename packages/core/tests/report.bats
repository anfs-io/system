#!/usr/bin/env bats
# lib/anfs/report.sh: anfs bug. A report is built (title, sections, the diagnostics it gathers),
# created where ANFS_REPORT_TO says (a file: appended with an id; github: duplicates searched, then
# gh issue create after a yes), checked (report check), and followed to its fix (close, status,
# wait). gh, podman and npx are stubs that log their arguments; the sources are local repos whose
# origin is only a URL (nothing is fetched).
# Run: bats packages/core/tests/report.bats

load not

bats_require_minimum_version 1.5.0
unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$PKGS/../distro/lib/anfs"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  CFG="$HOME/.config"
  SRC="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$CFG/anfs" "$SRC" "$T/bin"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$PKGS/../distro/bin/anfs" "$HOME/.local/bin/anfs"
  ln -s "$PKGS/core/home/.config/anfs/anfs.env" "$CFG/anfs/anfs.env"
  # anfs bus (anfs/anfsd's), a stub: status --json's anfsd pid and nats role from $T/bus (bus_up,
  # bus_role); none: anfsd down, alone
  mkdir -p "$T/bus"
  cat > "$HOME/.local/bin/anfs-bus" <<STUB
#!/bin/sh
pid=\$(cat "$T/bus/pid" 2>/dev/null) role=\$(cat "$T/bus/role" 2>/dev/null)
printf '[{"service":"nats","status":"ok","detail":"stub","pid":null,"role":"%s"},{"service":"anfsd","status":"ok","detail":"stub","pid":%s,"role":null}]\\n' "\${role:-alone}" "\${pid:-null}"
STUB
  chmod +x "$HOME/.local/bin/anfs-bus"
  # two sources of the organisation anfs, anfs/kernel and anfs/extensions: local repos at
  # sources/anfs/<label>, one commit each, origins that name GitHub repos (acme/core, acme/stack)
  printf 'organizations:\n  anfs:\n    origin: anfs-io\n    resolve: auto\n    sources:\n      kernel: {origin: system}\n      extensions: {origin: stack}\n' > "$CFG/anfs/machine.yml"
  for s in kernel extensions; do
    git init -q -b main "$SRC/anfs/$s"
    git -C "$SRC/anfs/$s" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "$s: first"
  done
  git -C "$SRC/anfs/kernel" remote add origin git@github.com:acme/core.git
  git -C "$SRC/anfs/extensions" remote add origin https://github.com/acme/stack
  # installed packages (ppm's trackers) and an agent package for the skill check
  mkdir -p "$HOME/.local/state/ppm/installed/anfs"
  printf 'version: 1.2.3\nfiles: []\n' > "$HOME/.local/state/ppm/installed/anfs/pcm.yml"
  printf 'version: "0.4.0"\n' > "$HOME/.local/state/ppm/installed/anfs/widget.yml"
  printf 'version: 2.0.0\n' > "$HOME/.local/state/ppm/installed/anfs/claude-code.yml"
  # each installed package in the source that holds it (pcm, claude-code in anfs/kernel; widget in
  # anfs/extensions), and gizmo, in anfs/extensions, not installed
  mkdir -p "$SRC/anfs/kernel/packages/claude-code" "$SRC/anfs/kernel/packages/pcm" \
    "$SRC/anfs/extensions/packages/widget" "$SRC/anfs/extensions/packages/gizmo"
  printf 'meta:\n  agent: claude-code\n' > "$SRC/anfs/kernel/packages/claude-code/package.yml"
  touch "$SRC/anfs/kernel/packages/pcm/package.yml" "$SRC/anfs/extensions/packages/widget/package.yml" \
    "$SRC/anfs/extensions/packages/gizmo/package.yml"
  for s in kernel extensions; do
    git -C "$SRC/anfs/$s" add -A
    git -C "$SRC/anfs/$s" -c user.name=t -c user.email=t@t commit -q -m "$s: packages"
  done

  # gh: logs each call; answers from files the test writes
  cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_DIR/gh.log"
case "$1 $2" in
  "issue list")
    # report list asks for createdAt (its rows, as --jq would leave them); new, the duplicates
    if [[ "$*" == *createdAt* ]]; then [[ ! -f "$STUB_DIR/gh-list" ]] || cat "$STUB_DIR/gh-list"
    else [[ ! -f "$STUB_DIR/gh-dups" ]] || cat "$STUB_DIR/gh-dups"
    fi ;;
  "issue create")
    while [[ $# -gt 0 ]]; do [[ "$1" != --body-file ]] || cp "$2" "$STUB_DIR/gh-body"; shift; done
    echo "https://github.com/acme/core/issues/42" ;;
  "issue view")   [[ -f "$STUB_DIR/gh-view" ]] || { echo "no such issue" >&2; exit 1; }; cat "$STUB_DIR/gh-view" ;;
  "auth status")  [[ ! -f "$STUB_DIR/gh-auth-fail" ]] || { echo "You are not logged into any GitHub hosts." >&2; exit 1; } ;;
esac
exit 0
STUB
  printf '#!/usr/bin/env bash\necho "podman version 9.9.9"\n' > "$T/bin/podman"
  # npx: the skills CLI's list
  cat > "$T/bin/npx" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_DIR/npx.log"
if [[ -f "$STUB_DIR/skills.json" ]]; then cat "$STUB_DIR/skills.json"; else echo '[]'; fi
STUB
  chmod +x "$T/bin/"*
  SYSPATH="$(dirname "$(command -v yq)"):$(dirname "$(command -v bash)"):/usr/bin:/bin"
  DAY=$(date +%Y%m%d)
}

# anfs in a clean environment: HOME, PATH, the stubs' dir, and NAME=value given first. No events
# (ANFS_EVENT_LOG=off) unless a test gives ANFS_EVENT_LOG=on
t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  run --separate-stderr env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYSPATH" STUB_DIR="$T" \
    TMPDIR="$T" ANFS_LOG=off ANFS_EVENT_LOG=off ${vars[@]+"${vars[@]}"} anfs "$@"
}

to_file() { printf 'ANFS_REPORT_TO=~/notes/bugs.md\n' > "$CFG/anfs/anfs.local.env"; }

# --- the interface --------------------------------------------------------------------------

@test "anfs bug alone is the group's help; options with no sub-command go to new" {
  t bug
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: anfs bug <COMMAND>"*"new"*"diag"*"wait"* ]]
  [[ "$output" == *"Flags with no command go to bug new."* ]]
  to_file
  t bug --title "x breaks" --actual "it broke" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would be r-$DAY-1, recorded in ~/.local/state/anfs/reports/machine and shown in ~/notes/bugs.md"* ]]
}

@test "new: a title and something to say are required (64)" {
  t bug new --actual x
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"--title is required"* ]]
  t bug new --title x
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"say what happened"* ]]
}

@test "completion: report's sub-commands, and new's options after report -" {
  t __complete bug ""
  [[ "$output" == *"new"* && "$output" == *"check"* && "$output" == *"wait"* ]]
  t __complete bug -
  [[ "$output" == *"--title"* && "$output" == *"--body-file"* ]]
  t __complete bug new --package ""
  [[ "$output" == *"anfs/pcm"* && "$output" == *"anfs/widget"* ]]
}

# --- diag -----------------------------------------------------------------------------------

@test "diag: versions, platform, each source's commit and state, each package's version" {
  echo dirt > "$SRC/anfs/extensions/dirty"
  t bug diag
  [ "$status" -eq 0 ]
  [[ "$output" == "### Diagnostics"* ]]
  [[ "$output" == *"- anfs: "[0-9]* ]]
  [[ "$output" == *"- platform: "* ]]
  [[ "$output" == *"- bash: 5"* ]]
  [[ "$output" == *"- git: "[0-9]* ]]
  [[ "$output" == *"- podman: 9.9.9"* ]]
  [[ "$output" == *"| anfs/kernel | $(git -C "$SRC/anfs/kernel" rev-parse --short HEAD) | no upstream |"* ]]
  [[ "$output" == *"| anfs/extensions | $(git -C "$SRC/anfs/extensions" rev-parse --short HEAD) | dirty, no upstream |"* ]]
  [[ "$output" == *"| anfs/pcm | 1.2.3 |"* ]]
  [[ "$output" == *"| anfs/widget | 0.4.0 |"* ]]
  [[ "$output" != *"Recent failures"* ]]
}

@test "diag: the log's recent failures, a failed run's command with its end; none when off" {
  mkdir -p "$HOME/.local/state/anfs"
  cat > "$HOME/.local/state/anfs/anfs.log" <<'EOF'
2026-10-22T08:00:00-0400 ppm[11] start: 11-1 install ok-thing
2026-10-22T08:00:01-0400 ppm[11] end: 11-1 0
2026-10-22T08:01:00-0400 pcm[12] start: 12-2 up broken
2026-10-22T08:01:01-0400 pcm[12] error: compose failed
2026-10-22T08:01:02-0400 pcm[12] end: 12-2 1
2026-10-22T08:02:00-0400 wsm[13] warn: just a warning
EOF
  t ANFS_LOG= bug diag
  [ "$status" -eq 0 ]
  [[ "$output" == *"Recent failures in the log"* ]]
  [[ "$output" == *"pcm[12] error: compose failed"* ]]
  [[ "$output" == *"pcm[12] start: 12-2 up broken"*"pcm[12] end: 12-2 1"* ]]
  [[ "$output" != *"ok-thing"* && "$output" != *"just a warning"* ]]
  t bug diag
  [[ "$output" != *"Recent failures"* ]]
}

@test "diag --json is one object, its result" {
  t --json bug diag
  [ "$status" -eq 0 ]
  [[ "$output" == '{"result":{"diagnostics":"### Diagnostics\n\n- anfs: '* ]]
}

# --- new: a file ----------------------------------------------------------------------------

@test "new, a file: appended as a dated section with an id and Status: open; earlier text kept" {
  to_file
  mkdir -p "$HOME/notes"
  printf '# Bugs\n\nkeep me' > "$HOME/notes/bugs.md"   # no trailing newline
  t bug new --package pcm --title "pcm up hangs" --expected "it starts" --actual "it hangs" --steps "pcm up x"
  [ "$status" -eq 0 ]
  [ "$output" = "r-$DAY-1: created in ~/notes/bugs.md" ]
  t bug --title "second" --actual "again"
  [ "$output" = "r-$DAY-2: created in ~/notes/bugs.md" ]
  f="$HOME/notes/bugs.md"
  [ "$(head -3 "$f")" = "$(printf '# Bugs\n\nkeep me')" ]
  grep -qx "## r-$DAY-1 pcm up hangs" "$f"
  grep -qx "## r-$DAY-2 second" "$f"
  [ "$(grep -c '^Status: open$' "$f")" -eq 2 ]
  grep -qx 'Package: `anfs/pcm`' "$f"
  grep -qx '### What was expected' "$f"
  grep -qx '### Steps to reproduce' "$f"
  grep -qx '### Diagnostics' "$f"
  [ ! -f "$T/gh.log" ]
}

@test "new, a file: the directory is made; --json has id, to, file; a relative path is refused" {
  to_file
  t --json bug new --title "t" --actual "a"
  [ "$status" -eq 0 ]
  [[ "$output" == "{\"id\":\"r-$DAY-1\",\"to\":\"file\",\"repo\":null,\"file\":\"$HOME/notes/bugs.md\",\"url\":null,"* ]]
  [[ "$output" == *'"created":true,"duplicates":[],"report":"### What happened\n\na\n\n### Diagnostics'* ]]
  [ -f "$HOME/notes/bugs.md" ]
  t ANFS_REPORT_TO=notes/bugs.md bug new --title "t" --actual "a"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"ANFS_REPORT_TO is 'notes/bugs.md': github or an absolute path"* ]]
}

@test "new --body-file: a file, or - for stdin, placed first" {
  to_file
  printf 'free text\n' > "$T/body"
  t bug new --title "b" --body-file "$T/body"
  [ "$status" -eq 0 ]
  grep -qx 'free text' "$HOME/notes/bugs.md"
  run --separate-stderr bash -c 'printf "from stdin\n" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$1" STUB_DIR="$2" ANFS_LOG=off anfs bug new --title c --body-file -' _ "$T/bin:$HOME/.local/bin:$SYSPATH" "$T"
  [ "$status" -eq 0 ]
  grep -qx 'from stdin' "$HOME/notes/bugs.md"
}

@test "new -n: the report and where it would go; nothing appended, no gh call" {
  to_file
  t bug new --title "d" --actual "a" -n
  [ "$status" -eq 0 ]
  [[ "$output" == "### What happened"* ]]
  [[ "$output" == *"would be r-$DAY-1, recorded in ~/.local/state/anfs/reports/machine and shown in ~/notes/bugs.md" ]]
  [ ! -e "$HOME/notes/bugs.md" ]
  t bug new --title "d" --actual "a" --dry-run
  [[ "$output" == *"would be r-$DAY-1, recorded in ~/.local/state/anfs/reports/machine and shown in ~/notes/bugs.md" ]]
  t ANFS_REPORT_TO=github bug new --title "d" --actual "a" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would go to: github acme/core (an issue"* ]]
  [ ! -f "$T/gh.log" ]
}

# --- new: github ----------------------------------------------------------------------------

@test "new, github, no duplicate: searched on the owner's repo, created with the body; the id printed" {
  t bug new --title "pcm up hangs" --actual "it hangs" -y
  [ "$status" -eq 0 ]
  [ "$output" = "acme/core#42: https://github.com/acme/core/issues/42" ]
  grep -q '^issue list --repo acme/core --state all --search pcm up hangs in:title' "$T/gh.log"
  grep -q '^issue create --repo acme/core --title pcm up hangs --body-file ' "$T/gh.log"
  grep -qx '### What happened' "$T/gh-body"
  grep -qx '### Diagnostics' "$T/gh-body"
}

@test "new, github, a duplicate: shown first; no terminal and no -y is 77 and nothing created" {
  printf '7\tOPEN\tpcm up hangs on start\thttps://github.com/acme/core/issues/7\n' > "$T/gh-dups"
  t bug new --title "pcm up hangs" --actual "it hangs" </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"possible duplicates on acme/core:"*"#7 OPEN pcm up hangs on start https://github.com/acme/core/issues/7"* ]]
  [[ "$stderr" == *"pass -y"* ]]
  not grep -q '^issue create' "$T/gh.log"
  t bug new --title "pcm up hangs" --actual "it hangs" -y
  [ "$status" -eq 0 ]
  grep -q '^issue create' "$T/gh.log"
}

@test "new, github --json: id, to, repo, url, duplicates as an array" {
  printf '7\tOPEN\tsame\thttps://github.com/acme/core/issues/7\n' > "$T/gh-dups"
  t --json bug new --title "x" --actual "y" -y
  [ "$status" -eq 0 ]
  [[ "$output" == '{"id":"acme/core#42","to":"github","repo":"acme/core","file":null,"url":"https://github.com/acme/core/issues/42","title":"x","created":true,"duplicates":[{"number":"7","state":"OPEN","title":"same","url":"https://github.com/acme/core/issues/7"}],"report":'* ]]
  [[ "$stderr" == *"possible duplicates"* ]]
}

@test "new --package: source/name and an installed name go to their source; an unknown one is 1" {
  # <org>/<name>: the source of the org's that holds it (an address never names a source)
  t bug new --package anfs/gizmo --title "x" --actual "y" -n
  [[ "$output" == *"would go to: github acme/stack"* ]]
  t bug new --package anfs/anything --title "x" --actual "y" -n
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"--package anfs/anything: none of anfs's sources has it"* ]]
  t bug new --package widget --title "x" --actual "y" -n
  [[ "$output" == *'Package: `anfs/widget`'* && "$output" == *"acme/stack"* ]]
  t bug new --package gizmo --title "x" --actual "y" -n
  [[ "$output" == *'Package: `anfs/gizmo`'* ]]
  t bug new --package nothing --title "x" --actual "y" -n
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"not installed and in no source"* ]]
}

@test "new, github: an origin that is not GitHub is 1, says to set ANFS_REPORT_TO; no gh call" {
  git -C "$SRC/anfs/kernel" remote set-url origin git@gitlab.com:acme/core.git
  t bug new --title "x" --actual "y" -y
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"anfs/kernel's origin (git@gitlab.com:acme/core.git) is not on GitHub: set ANFS_REPORT_TO to a file"* ]]
  [ ! -f "$T/gh.log" ]
}

# --- close, status, wait --------------------------------------------------------------------

# A file report r-<day>-1, and a commit in anfs/kernel that is (or is not) on its HEAD
file_report() {
  to_file
  t bug new --title "a bug" --actual "y"
  [ "$status" -eq 0 ]
}

@test "file: open, then close rewrites that section's Status line only; status follows the commit" {
  file_report
  t bug --title "another" --actual "z"
  t bug status "r-$DAY-1"
  [ "$status" -eq 1 ]
  [ "$output" = "r-$DAY-1: open (not fixed yet)" ]
  cp "$HOME/notes/bugs.md" "$T/before"
  # a fix on a branch: not in the checkout's HEAD
  git -C "$SRC/anfs/kernel" checkout -q -b fix
  git -C "$SRC/anfs/kernel" -c user.name=t -c user.email=t@t commit -q --allow-empty -m fix
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  git -C "$SRC/anfs/kernel" checkout -q main
  t bug close "r-$DAY-1" --commit "$sha"
  [ "$status" -eq 0 ]
  [ "$output" = "r-$DAY-1: fixed in anfs/kernel $sha (~/notes/bugs.md)" ]
  run diff "$T/before" "$HOME/notes/bugs.md"
  [ "$(printf '%s\n' "$output" | grep -c '^[<>]')" -eq 2 ]
  [[ "$output" == *"> Status: fixed in anfs/kernel $sha ($(date +%Y-%m-%d))"* ]]
  [ "$(grep -c '^Status: open$' "$HOME/notes/bugs.md")" -eq 1 ]
  t bug status "r-$DAY-1"
  [ "$status" -eq 1 ]
  [[ "$output" == "r-$DAY-1: fixed (anfs/kernel $sha is not in this machine's checkout yet"* ]]
  git -C "$SRC/anfs/kernel" merge -q --ff-only fix
  t bug status "r-$DAY-1"
  [ "$status" -eq 0 ]
  [[ "$output" == "r-$DAY-1: available (anfs/kernel $sha is in this machine's checkout)" ]]
  t --json bug status "r-$DAY-1"
  [ "$output" = "{\"id\":\"r-$DAY-1\",\"status\":\"available\",\"source\":\"anfs/kernel\",\"commit\":\"$sha\",\"detail\":\"anfs/kernel $sha is in this machine's checkout\"}" ]
}

@test "status and close: an unknown id is 2; close needs a commit's sha (64)" {
  file_report
  t bug status "r-$DAY-9"
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"no report r-$DAY-9 in ~/.local/state/anfs/reports/machine"* ]]
  t bug status "nonsense"
  [ "$status" -eq 2 ]
  t bug close "r-$DAY-9" --commit abcdef1
  [ "$status" -eq 2 ]
  t bug close "r-$DAY-1"
  [ "$status" -eq 64 ]
  t bug close "r-$DAY-1" --commit xyz
  [ "$status" -eq 64 ]
}

@test "file: close --reason with no commit is closed with no fix (status closed, 1; wait 1 at once); with a commit the reason follows it; reopen opens it" {
  notes_space
  file_report
  t ANFS_EVENT_LOG=on bug close "r-$DAY-1" --reason $'not a bug:\nas designed'
  [ "$status" -eq 0 ]
  [ "$output" = "r-$DAY-1: closed: not a bug: as designed (~/notes/bugs.md)" ]
  grep -qx "Status: closed: not a bug: as designed ($(date +%Y-%m-%d))" "$HOME/notes/bugs.md"
  run yq -p json -o json -I0 '[.type, .subject, .data.reason, (.data | has("commit"))]' <<< "$(last_event notesspc22)"
  [ "$output" = "[\"io.anfs.report.closed\",\"r-$DAY-1\",\"not a bug: as designed\",false]" ]
  t bug status "r-$DAY-1"
  [ "$status" -eq 1 ]
  [ "$output" = "r-$DAY-1: closed (closed with no fix: not a bug: as designed)" ]
  t bug wait "r-$DAY-1" --timeout 30
  [ "$status" -eq 1 ]
  [[ "$output" == "r-$DAY-1: closed"* ]]
  t bug list
  [[ "$output" == *"r-$DAY-1	closed	"* ]]
  t ANFS_EVENT_LOG=on bug reopen "r-$DAY-1" --reason "it is a bug after all"
  [ "$status" -eq 0 ]
  [ "$output" = "r-$DAY-1: open again (~/notes/bugs.md)" ]
  grep -qx "Status: open" "$HOME/notes/bugs.md"
  run yq -p json -o json -I0 '[.type, .subject, .data.reason]' <<< "$(last_event notesspc22)"
  [ "$output" = "[\"io.anfs.report.reopened\",\"r-$DAY-1\",\"it is a bug after all\"]" ]
  t bug status "r-$DAY-1"
  [ "$output" = "r-$DAY-1: open (not fixed yet)" ]
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  t bug close "r-$DAY-1" --commit "$sha" --reason "already fixed"
  grep -qx "Status: fixed in anfs/kernel $sha: already fixed ($(date +%Y-%m-%d))" "$HOME/notes/bugs.md"
  t bug status "r-$DAY-1"
  [ "$status" -eq 0 ]
  [[ "$output" == "r-$DAY-1: available"* ]]
  t bug close "r-$DAY-1" --source anfs/kernel --reason x
  [ "$status" -eq 64 ]
  t bug reopen "r-$DAY-9"
  [ "$status" -eq 2 ]
}

@test "github: close --reason with no commit comments Closed: and closes as not planned; status closed; reopen reopens and comments" {
  t ANFS_EVENT_LOG=on bug close "acme/core#7" --reason "not a bug: as designed"
  [ "$status" -eq 0 ]
  [ "$output" = "acme/core#7: closed: not a bug: as designed" ]
  grep -q '^issue comment 7 --repo acme/core --body Closed: not a bug: as designed (anfs bug close' "$T/gh.log"
  grep -qx 'issue close 7 --repo acme/core --reason not planned' "$T/gh.log"
  run yq -p json -r '.type + " " + .subject + " " + .data.reason' <<< "$(last_event machine)"
  [ "$output" = "io.anfs.report.closed acme/core#7 not a bug: as designed" ]
  printf 'CLOSED\nFixed in anfs/kernel 1234567 (anfs bug close, 2026-10-20)\nClosed: not a bug: as designed (anfs bug close, 2026-10-22)\n' > "$T/gh-view"
  t bug status "acme/core#7"
  [ "$status" -eq 1 ]
  [ "$output" = "acme/core#7: closed (closed with no fix: not a bug: as designed)" ]
  t ANFS_EVENT_LOG=on bug reopen "acme/core#7" --reason "after all"
  [ "$status" -eq 0 ]
  grep -qx 'issue reopen 7 --repo acme/core' "$T/gh.log"
  grep -q '^issue comment 7 --repo acme/core --body Reopened: after all (anfs bug reopen)' "$T/gh.log"
  run yq -p json -r '.type + " " + .subject' <<< "$(last_event machine)"
  [ "$output" = "io.anfs.report.reopened acme/core#7" ]
}

@test "github: close comments the commit and closes; the source is the one whose origin is the repo" {
  t bug close "acme/stack#5" --commit abcdef1
  [ "$status" -eq 0 ]
  [ "$output" = "acme/stack#5: fixed in anfs/extensions abcdef1, closed" ]
  grep -q '^issue comment 5 --repo acme/stack --body Fixed in anfs/extensions abcdef1 (anfs bug close' "$T/gh.log"
  grep -qx 'issue close 5 --repo acme/stack' "$T/gh.log"
  t bug close "other/repo#5" --commit abcdef1
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"name it with --source"* ]]
}

@test "github status: open; closed with the fix commit, fixed or available; unknown is 2" {
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  printf 'OPEN\n' > "$T/gh-view"
  t bug status "acme/core#42"
  [ "$status" -eq 1 ]
  [[ "$output" == "acme/core#42: open"* ]]
  grep -q '^issue view 42 --repo acme/core --json state,comments' "$T/gh.log"
  printf 'CLOSED\nlooks good\nFixed in anfs/kernel 1234567 (anfs bug close, 2026-10-22)\n' > "$T/gh-view"
  t bug status "acme/core#42"
  [ "$status" -eq 1 ]
  [[ "$output" == "acme/core#42: fixed (anfs/kernel 1234567 is not in this machine's checkout yet"* ]]
  printf 'CLOSED\nFixed in anfs/kernel %s (anfs bug close, 2026-10-22)\n' "$sha" > "$T/gh-view"
  t bug status "acme/core#42"
  [ "$status" -eq 0 ]
  [[ "$output" == "acme/core#42: available"* ]]
  rm "$T/gh-view"
  t bug status "acme/core#43"
  [ "$status" -eq 2 ]
}

# --- list -----------------------------------------------------------------------------------

# Days from <YYYYMMDD> to today (local), as report list counts AGE
days_since() { echo $(( ( $(date +%s) - $(date -j -f %Y%m%d%H%M%S "${1}120000" +%s 2>/dev/null || date -d "$1 12:00" +%s) + 43200 ) / 86400 )); }
# An ISO time (UTC) <secs> seconds ago
iso_ago() { local t=$(( $(date +%s) - $1 )); date -u -r "$t" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$t" +%Y-%m-%dT%H:%M:%SZ; }

@test "list, a file: the fixture's entries in order, STATUS as status judges it (the record first), PACKAGE, AGE; --status, --package and patterns (the list flags); --json" {
  head=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  mkdir -p "$HOME/notes"
  sed "s/@HEAD@/$head/" "$BATS_TEST_DIRNAME/fixtures/report-backlog.md" > "$HOME/notes/BACKLOG.md"
  printf 'ANFS_REPORT_TO=~/notes/BACKLOG.md\n' > "$CFG/anfs/anfs.local.env"
  # r-20261023-1's record says what the file does not yet (anfsd renders it later): the record wins
  mkdir -p "$HOME/.local/state/anfs/reports/machine"
  printf '## r-20261023-1 widget breaks\n\nStatus: fixed in anfs/kernel %s (2026-10-24)\n\nPackage: `anfs/widget`\n' "$head" \
    > "$HOME/.local/state/anfs/reports/machine/r-20261023-1.md"
  cp "$HOME/notes/BACKLOG.md" "$T/before"
  t bug list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  [ "${lines[0]}" = "r-20261020-1	open	anfs/pcm	pcm up hangs	$(days_since 20261020)d" ]
  [ "${lines[1]}" = "r-20261020-2	available	-	ppm list is slow	$(days_since 20261020)d" ]
  [ "${lines[2]}" = "r-20261021-1	fixed	anfs/wsm	wsm ls says nothing	$(days_since 20261021)d" ]
  [ "${lines[3]}" = "r-20261022-1	fixed	-	closed by hand	$(days_since 20261022)d" ]
  [ "${lines[4]}" = "r-20261023-1	available	anfs/widget	widget breaks	$(days_since 20261023)d" ]
  # read-only, and no gh
  cmp "$T/before" "$HOME/notes/BACKLOG.md"
  [ ! -e "$T/gh.log" ]
  t bug ls --status=open
  [ "$output" = "r-20261020-1	open	anfs/pcm	pcm up hangs	$(days_since 20261020)d" ]
  t bug ls --status='^open,fixed'
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "r-20261020-2 r-20261023-1" ]
  t bug ls 'r-20261020-*'
  [ "${#lines[@]}" -eq 2 ]
  t bug ls --package anfs/wsm
  [[ "$output" == "r-20261021-1	fixed	anfs/wsm	"* ]] && [ "${#lines[@]}" -eq 1 ]
  t bug ls --package widget
  [[ "$output" == "r-20261023-1	available	"* ]] && [ "${#lines[@]}" -eq 1 ]
  t --json bug ls --status open
  [ "$output" = "[{\"id\":\"r-20261020-1\",\"status\":\"open\",\"package\":\"anfs/pcm\",\"title\":\"pcm up hangs\",\"age\":\"$(days_since 20261020)d\"}]" ]
  t ANFS_TABLE=aligned bug ls --status=open
  [ "${lines[0]}" = "BUG           STATUS  PACKAGE   TITLE         AGE" ]
  # no file yet, or no entry: nothing, 0
  rm "$HOME/notes/BACKLOG.md"
  t bug ls
  [ "$status" -eq 0 ] && [ -z "$output" ]
  t --json bug ls
  [ "$output" = "[]" ]
  # help: the framework's
  t bug list --help
  [[ "$output" == *"List flags:"* && "$output" == *"BUG STATUS PACKAGE TITLE AGE"* ]]
  # its own --open and --package options are the standard flags now
  t bug ls --open
  [ "$status" -eq 64 ]
}

@test "list, github: one gh issue list on the package's source repo (read-only), oldest first; STATUS from state and the Fixed in comment; --status=open asks gh for open ones" {
  head=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  US=$'\x1f'
  {
    printf '7%sOPEN%s2026-10-20T10:00:00Z%sanfs/pcm%spcm hangs%s\n' "$US" "$US" "$US" "$US" "$US"
    printf '9%sCLOSED%s%s%s%swsm slow%sFixed in anfs/kernel %s (anfs bug close, 2026-10-24)\n' "$US" "$US" "$(iso_ago 7300)" "$US" "$US" "$US" "$head"
    printf '12%sCLOSED%s%s%sanfs/widget%sold one%sFixed in anfs/extensions 1234567 (anfs bug close, 2026-10-23)\n' "$US" "$US" "$(iso_ago 300)" "$US" "$US" "$US"
    printf '13%sCLOSED%s%s%s%sclosed by hand%s\n' "$US" "$US" "$(iso_ago 30)" "$US" "$US" "$US"
  } > "$T/gh-list"
  t bug list
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
  [[ "${lines[0]}" == "acme/core#7	open	anfs/pcm	pcm hangs	"*d ]]
  [ "${lines[1]}" = "acme/core#9	available	-	wsm slow	2h" ]
  [ "${lines[2]}" = "acme/core#12	fixed	anfs/widget	old one	5m" ]
  [[ "${lines[3]}" == "acme/core#13	fixed	-	closed by hand	"*s ]]
  grep -q '^issue list --repo acme/core --state all --limit 100 --json number,state,title,createdAt,body,comments --jq ' "$T/gh.log"
  # read-only: one call, a list
  [ "$(grep -c '^issue ' "$T/gh.log")" -eq 1 ]
  not grep -qE '^(issue (create|close|comment|edit|view)|api)' "$T/gh.log"
  : > "$T/gh.log"
  t bug ls --status=open --package=anfs/widget
  [ "$status" -eq 0 ] && [ -z "$output" ]
  grep -q '^issue list --repo acme/stack --state open ' "$T/gh.log"
  t bug ls --package anfs/widget
  [[ "$output" == "acme/stack#12	fixed	anfs/widget	old one	"* ]] && [ "${#lines[@]}" -eq 1 ]
  # gh failing is 1
  printf '#!/usr/bin/env bash\nexit 1\n' > "$T/bin/gh"
  t bug ls
  [ "$status" -eq 1 ] && [[ "$stderr" == *"gh issue list on acme/core failed"* ]]
}

# --- the record, and the file as its view ---------------------------------------------------

# The event line report new or close wrote last (ANFS_EVENT_LOG=on), from the space's log
last_event() { tail -n 1 "$HOME"/.local/state/anfs/events/"$1"/*.jsonl; }

@test "the record: in STATE per space; the file shows it; status and show read the record" {
  notes_space
  to_file
  t bug new --title "rec" --actual "it broke"
  [ "$status" -eq 0 ]
  rec="$HOME/.local/state/anfs/reports/notesspc22/r-$DAY-1.md"
  [ "$(head -3 "$rec")" = "$(printf '## r-%s-1 rec\n\nStatus: open' "$DAY")" ]
  # the file's section is the record, byte for byte
  [ "$(cat "$HOME/notes/bugs.md")" = "$(cat "$rec")" ]
  t bug show "r-$DAY-1"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$rec")" ]
  t --json bug show "r-$DAY-1"
  [[ "$output" == "{\"id\":\"r-$DAY-1\",\"status\":\"open\",\"record\":\"$rec\",\"file\":\"$HOME/notes/bugs.md\",\"report\":\"## r-$DAY-1 rec"* ]]
  # the file is a view: its section gone, status still reads the record
  : > "$HOME/notes/bugs.md"
  t bug status "r-$DAY-1"
  [ "$status" -eq 1 ]
  [[ "$output" == "r-$DAY-1: open"* ]]
  t bug show "r-$DAY-9"
  [ "$status" -eq 2 ]
  t bug show nonsense
  [ "$status" -eq 2 ]
  # GitHub: the issue
  printf 'issue text\n' > "$T/gh-view"
  t bug show "acme/core#42"
  [ "$status" -eq 0 ]
  grep -qx 'issue view 42 --repo acme/core --comments' "$T/gh.log"
}

@test "ids are unique per space: two sink files in one space, and a heading already in the file" {
  notes_space
  t ANFS_REPORT_TO=~/notes/bugs.md bug new --title one --actual a
  [ "$output" = "r-$DAY-1: created in ~/notes/bugs.md" ]
  t ANFS_REPORT_TO=~/notes/other.md bug new --title two --actual a
  [ "$output" = "r-$DAY-2: created in ~/notes/other.md" ]
  # a section written before the records: its id is not taken again
  mkdir -p "$HOME/old"
  printf '## r-%s-4 an old one\n\nStatus: open\n' "$DAY" > "$HOME/old/BACKLOG.md"
  t ANFS_REPORT_TO=~/old/BACKLOG.md bug new --title three --actual a
  [ "$output" = "r-$DAY-5: created in ~/old/BACKLOG.md" ]
  [ -f "$HOME/.local/state/anfs/reports/machine/r-$DAY-5.md" ]
  # which becomes its record at its first status (anfs-hsj3), saying so; close then works
  t ANFS_REPORT_TO=~/old/BACKLOG.md bug status "r-$DAY-4"
  [ "$status" -eq 1 ]
  [[ "$output" == "r-$DAY-4: open"* ]]
  [[ "$stderr" == *"its record made from its section"* ]]
  rec="$HOME/.local/state/anfs/reports/machine/r-$DAY-4.md"
  [ "$(cat "$rec")" = "$(printf '## r-%s-4 an old one\n\nStatus: open' "$DAY")" ]
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  t ANFS_REPORT_TO=~/old/BACKLOG.md bug close "r-$DAY-4" --commit "$sha"
  [ "$status" -eq 0 ]
  grep -qx "Status: fixed in anfs/kernel $sha (.*)" "$rec"
  grep -qx "Status: fixed in anfs/kernel $sha (.*)" "$HOME/old/BACKLOG.md"
  [ "$(grep -c '^## r-' "$HOME/old/BACKLOG.md")" -eq 2 ]
  # a section with no Status line is open, and its record gets one
  printf '\n## r-%s-7 older still\n\nsome text\n' "$DAY" >> "$HOME/old/BACKLOG.md"
  t ANFS_REPORT_TO=~/old/BACKLOG.md bug close "r-$DAY-7" --reason "gone"
  [ "$status" -eq 0 ]
  [ "$(sed -n 3p "$HOME/.local/state/anfs/reports/machine/r-$DAY-7.md")" = "Status: closed: gone ($(date +%Y-%m-%d))" ]
  t ANFS_REPORT_TO=~/old/BACKLOG.md bug status "r-$DAY-8"
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"no report r-$DAY-8 in"* ]]
}

@test "a record under an older scope's directory: status, close and note find it, moving it once (anfs-hsj3)" {
  to_file
  old="$HOME/.local/state/anfs/reports/tkj76y3nfx"
  mkdir -p "$old" "$HOME/notes"
  printf '## r-20261025-1 old scope\n\nStatus: open\n\nbody\n' > "$old/r-20261025-1.md"
  cat "$old/r-20261025-1.md" > "$HOME/notes/bugs.md"
  t bug status r-20261025-1
  [ "$status" -eq 1 ]
  [[ "$output" == "r-20261025-1: open"* ]]
  [[ "$stderr" == *"its record moved from ~/.local/state/anfs/reports/tkj76y3nfx"* ]]
  rec="$HOME/.local/state/anfs/reports/machine/r-20261025-1.md"
  [ -f "$rec" ] && [ ! -e "$old/r-20261025-1.md" ]
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  t bug close r-20261025-1 --commit "$sha"
  [ "$status" -eq 0 ]
  [[ "$stderr" != *moved* ]]
  grep -qx "Status: fixed in anfs/kernel $sha (.*)" "$rec"
  grep -qx "Status: fixed in anfs/kernel $sha (.*)" "$HOME/notes/bugs.md"
  t bug status r-20261025-1
  [ "$status" -eq 0 ]
}

@test "ten new at once: ten ids, ten records, ten sections" {
  to_file
  local i pids=()
  for i in 1 2 3 4 5 6 7 8 9 10; do
    env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$SYSPATH" STUB_DIR="$T" TMPDIR="$T" ANFS_LOG=off ANFS_EVENT_LOG=off \
      anfs bug new --title "p$i" --actual a >"$T/out.$i" 2>&1 &
    pids+=($!)
  done
  wait "${pids[@]}"
  [ "$(cat "$T"/out.* | sed -n 's/: created in.*//p' | sort -u | wc -l | tr -d ' ')" -eq 10 ]
  [ "$(ls "$HOME/.local/state/anfs/reports/machine" | wc -l | tr -d ' ')" -eq 10 ]
  [ "$(grep -c '^## r-' "$HOME/notes/bugs.md")" -eq 10 ]
  [ "$(grep '^## r-' "$HOME/notes/bugs.md" | cut -d' ' -f2 | sort -u | wc -l | tr -d ' ')" -eq 10 ]
}

@test "__sink: renders a report.created once however often it runs; report.closed rewrites the line" {
  notes_space
  to_file
  # anfsd is up (a live pid) and events are on: new leaves the file to the sink
  bus_up
  t ANFS_EVENT_LOG=on bug new --title "sunk" --actual a
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/notes/bugs.md" ]
  ev=$(last_event notesspc22)
  [[ "$ev" == *'"type":"io.anfs.report.created"'* ]]
  for i in 1 2 3; do
    run bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off ANFS_EVENT_LOG=off anfs bug __sink' _ "$ev" "$HOME/.local/bin:$SYSPATH"
    [ "$status" -eq 0 ]
    # what it wrote, for anfsd's commit: the first time only
    if [ "$i" -eq 1 ]; then [ "$output" = "$(printf 'rendered\t%s\t%s\tcreated\tsunk' "$HOME/notes/bugs.md" "r-$DAY-1")" ]
    else [ -z "$output" ]; fi
  done
  [ "$(grep -c "^## r-$DAY-1 sunk" "$HOME/notes/bugs.md")" -eq 1 ]
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  t ANFS_EVENT_LOG=on bug close "r-$DAY-1" --commit "$sha"
  grep -qx 'Status: open' "$HOME/notes/bugs.md"
  ev=$(last_event notesspc22)
  for i in 1 2; do
    run bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off anfs bug __sink' _ "$ev" "$HOME/.local/bin:$SYSPATH"
    [ "$status" -eq 0 ]
    if [ "$i" -eq 1 ]; then [ "$output" = "$(printf 'rendered\t%s\t%s\tclosed\tfixed in anfs/kernel %s (%s)' "$HOME/notes/bugs.md" "r-$DAY-1" "$sha" "$(date +%Y-%m-%d)")" ]
    else [ -z "$output" ]; fi
  done
  [ "$(grep -c '^Status: ' "$HOME/notes/bugs.md")" -eq 1 ]
  grep -qx "Status: fixed in anfs/kernel $sha ($(date +%Y-%m-%d))" "$HOME/notes/bugs.md"
  # anfsd gone: new renders itself again
  bus_down
  t ANFS_EVENT_LOG=on bug new --title "self" --actual a
  grep -qx "## r-$DAY-2 self" "$HOME/notes/bugs.md"
  # what is not the sink's: another type, another space's record, GitHub ids, not an event
  for ev in '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000001","source":"/anfs/host","type":"io.anfs.source.updated","subject":"anfs/kernel","actor":"x","anfsv":1,"data":{}}' \
            '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000002","source":"/anfs/spaces/zzzzz23456","type":"io.anfs.report.created","subject":"r-20261023-1","actor":"x","anfsv":1,"data":{"to":"file"}}' \
            '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000003","source":"/anfs/host","type":"io.anfs.report.created","subject":"acme/core#1","actor":"x","anfsv":1,"data":{"to":"github"}}'; do
    run bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off anfs bug __sink' _ "$ev" "$HOME/.local/bin:$SYSPATH"
    [ "$status" -eq 0 ]
  done
  run bash -c 'echo nonsense | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$1" ANFS_LOG=off anfs bug __sink' _ "$HOME/.local/bin:$SYSPATH"
  [ "$status" -eq 1 ]
  [ "$(grep -c '^## r-' "$HOME/notes/bugs.md")" -eq 2 ]
}

@test "__sink: waits for the lock beside the file, and takes over one a dead process left" {
  to_file
  t bug new --title "l" --actual a
  : > "$HOME/notes/bugs.md"
  mkdir "$HOME/notes/.bugs.md.lock"
  echo 999999 > "$HOME/notes/.bugs.md.lock/pid"
  ev='{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000001","source":"/anfs/machine","type":"io.anfs.report.created","subject":"r-'"$DAY"'-1","actor":"x","anfsv":1,"data":{"to":"file"}}'
  run bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off anfs bug __sink' _ "$ev" "$HOME/.local/bin:$SYSPATH"
  [ "$status" -eq 0 ]
  grep -qx "## r-$DAY-1 l" "$HOME/notes/bugs.md"
  [ ! -e "$HOME/notes/.bugs.md.lock" ]
}

# An event from another process (ANFS_EVENT_LOG on): anfs_event_log <args...>
emit() {
  env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$SYSPATH" ANFS_LOG=off ANFS_ACTOR=shell:test \
    bash -c 'source "$1/paths.sh"; source "$1/log.sh"; source "$1/events.sh"; shift; anfs_event_log "$@"' _ "$LIB" "$@"
}

# The report file in a space with an id, so its events have a scope of their own
notes_space() { mkdir -p "$HOME/notes"; printf 'id: notesspc22\n' > "$HOME/notes/space.yml"; }

# A fix on a branch of anfs/kernel, not in the checkout's HEAD: its sha in FIX
fix_branch() {
  git -C "$SRC/anfs/kernel" checkout -q -b fix
  git -C "$SRC/anfs/kernel" -c user.name=t -c user.email=t@t commit -q --allow-empty -m fix
  FIX=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  git -C "$SRC/anfs/kernel" checkout -q main
}

@test "wait: 0 at once when available; 1 at the timeout; 2 for an unknown id; --interval is gone" {
  file_report
  t bug wait "r-$DAY-1" --timeout 0
  [ "$status" -eq 1 ]
  [[ "$output" == "r-$DAY-1: open"* ]]
  [[ "$stderr" == *"timed out after 0s"* ]]
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  t bug close "r-$DAY-1" --commit "$sha"
  t bug wait "r-$DAY-1" --timeout 5
  [ "$status" -eq 0 ]
  [[ "$output" == "r-$DAY-1: available"* ]]
  t bug wait "r-$DAY-7" --timeout 5
  [ "$status" -eq 2 ]
  t bug wait "nonsense" --timeout 5
  [ "$status" -eq 2 ]
  t bug wait "r-$DAY-1" --interval 1
  [ "$status" -eq 64 ]
}

@test "wait: returns when another process closes the report with a commit already here" {
  notes_space
  file_report
  sha=$(git -C "$SRC/anfs/kernel" rev-parse HEAD)
  ( sleep 2; t ANFS_EVENT_LOG=on bug close "r-$DAY-1" --commit "$sha" ) &
  bg=$!
  local t0=$EPOCHSECONDS
  t bug wait "r-$DAY-1" --timeout 30
  wait "$bg"
  [ "$status" -eq 0 ]
  [[ "$output" == "r-$DAY-1: available"* ]]
  (( EPOCHSECONDS - t0 < 10 ))
}

@test "wait: closed, then the fix pulled: returns on the source.updated" {
  file_report
  fix_branch
  t bug close "r-$DAY-1" --commit "$FIX"
  ( sleep 2; git -C "$SRC/anfs/kernel" merge -q --ff-only fix; emit --machine source.updated anfs/kernel from=a "to=$FIX" ) &
  bg=$!
  t bug wait "r-$DAY-1" --timeout 30
  wait "$bg"
  [ "$status" -eq 0 ]
  [[ "$output" == "r-$DAY-1: available"* ]]
}

@test "wait: the fix merged with no event is not seen: it times out with 1 (nothing polls git)" {
  file_report
  fix_branch
  t bug close "r-$DAY-1" --commit "$FIX"
  ( sleep 1; git -C "$SRC/anfs/kernel" merge -q --ff-only fix ) &
  bg=$!
  t bug wait "r-$DAY-1" --timeout 3
  wait "$bg"
  [ "$status" -eq 1 ]
  [[ "$output" == "r-$DAY-1: fixed"* ]]
  [[ "$stderr" == *"timed out after 3s"* ]]
}

@test "wait: git merge-base once per event, none per second; other events read nothing" {
  notes_space
  file_report
  fix_branch
  t bug close "r-$DAY-1" --commit "$FIX"
  local real
  real=$(command -v git)
  printf '#!/bin/sh
[ "$1 $2 $3" != "-C %s merge-base" ] || echo x >> "%s/merge-base.log"
exec %s "$@"
' \
    "$SRC/anfs/kernel" "$T" "$real" > "$T/bin/git"
  chmod +x "$T/bin/git"
  ( sleep 1; emit --at "$HOME/notes" report.closed "r-$DAY-9" commit=abc source=anfs/kernel; emit --machine report.created x ) &
  bg=$!
  t bug wait "r-$DAY-1" --timeout 4
  wait "$bg"
  [ "$status" -eq 1 ]
  # the first read only, over 4 s and two events not about it
  [ "$(wc -l < "$T/merge-base.log" | tr -d ' ')" = 1 ]
  ( sleep 1; emit --machine source.updated anfs/extensions from=a to=b ) &
  bg=$!
  t bug wait "r-$DAY-1" --timeout 3
  wait "$bg"
  [ "$(wc -l < "$T/merge-base.log" | tr -d ' ')" = 3 ]
}

# --- check ----------------------------------------------------------------------------------

skill_installed() {
  printf '[{"name":"anfs-bug-report","agents":[%s],"source":"anfs/kernel","path":"%s/.agents/skills/anfs-bug-report"}]\n' "$1" "$HOME" > "$T/skills.json"
}

@test "check, github, all ok: gh, its auth, both origins, the skill; exit 0" {
  skill_installed '"Claude Code"'
  t bug check
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$(printf 'report-to\tok\tgithub (default, ~/.config/anfs/anfs.env)')" ]
  [ "${lines[1]}" = "$(printf 'gh\tok\t%s/bin/gh' "$T")" ]
  [ "${lines[2]}" = "$(printf 'gh-auth\tok\tlogged in')" ]
  [ "${lines[3]}" = "$(printf 'origin anfs/kernel\tok\tacme/core')" ]
  [ "${lines[4]}" = "$(printf 'origin anfs/extensions\tok\tacme/stack')" ]
  [ "${lines[5]}" = "$(printf 'skill\tok\tanfs-bug-report: installed for Claude Code')" ]
  grep -qx 'auth status' "$T/gh.log"
  grep -q 'list -g --json' "$T/npx.log"
}

@test "check, github: gh auth failing, a non-GitHub origin, the skill missing: each a fail, exit 1" {
  touch "$T/gh-auth-fail"
  git -C "$SRC/anfs/extensions" remote set-url origin /srv/stack.git
  t bug check
  [ "$status" -eq 1 ]
  [[ "$output" == *"gh-auth"$'\t'"fail"$'\t'"gh auth status: You are not logged into any GitHub hosts. (gh auth login)"* ]]
  [[ "$output" == *"origin anfs/kernel"$'\t'"ok"* ]]
  [[ "$output" == *"origin anfs/extensions"$'\t'"fail"$'\t'"anfs/extensions's origin (/srv/stack.git) is not on GitHub"* ]]
  [[ "$output" == *"skill"$'\t'"fail"$'\t'"anfs-bug-report: not installed (psm install anfs/anfs-bug-report)"* ]]
}

@test "check: a linked skill (psm, a source's) is judged by its links, not npx: ok, then not in a harness's folder" {
  mkdir -p "$SRC/anfs/kernel/skills/anfs-bug-report" "$HOME/.agents/skills" "$HOME/.claude/skills"
  echo s > "$SRC/anfs/kernel/skills/anfs-bug-report/SKILL.md"
  printf 'meta:\n  agent: claude-code\n  skills: {user: ~/.claude/skills}\n' > "$SRC/anfs/kernel/packages/claude-code/package.yml"
  ln -s "$SRC/anfs/kernel/skills/anfs-bug-report" "$HOME/.agents/skills/anfs-bug-report"
  ln -s "$SRC/anfs/kernel/skills/anfs-bug-report" "$HOME/.claude/skills/anfs-bug-report"
  t bug check
  [[ "$output" == *"skill"$'\t'"ok"$'\t'"anfs-bug-report: linked for every harness"* ]]
  not grep -q 'list -g --json' "$T/npx.log"
  rm "$HOME/.claude/skills/anfs-bug-report"
  t bug check
  [[ "$output" == *"skill"$'\t'"fail"$'\t'"anfs-bug-report: linked, not in every harness's folder (psm sync)"* ]]
}

@test "check, github: no gh on PATH" {
  skill_installed '"Claude Code"'
  # the system's directories, without any gh
  mkdir -p "$T/nogh"
  for d in ${SYSPATH//:/ }; do
    for f in "$d"/*; do
      [[ "${f##*/}" != gh && ! -e "$T/nogh/${f##*/}" ]] || continue
      ln -s "$f" "$T/nogh/${f##*/}"
    done
  done
  rm "$T/bin/gh"
  run --separate-stderr env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$T/bin:$HOME/.local/bin:$T/nogh" STUB_DIR="$T" ANFS_LOG=off anfs bug check
  [ "$status" -eq 1 ]
  [[ "$output" == *"gh"$'\t'"fail"$'\t'"not on PATH (brew install gh)"* ]]
  [[ "$output" == *"skill"$'\t'"ok"* ]]
}

@test "check, a file: writable or to be created is ok; one that cannot be written is a fail" {
  skill_installed '"Claude Code"'
  to_file
  t bug check
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$(printf 'report-to\tok\t~/notes/bugs.md (local, ~/.config/anfs/anfs.local.env)')" ]
  [ "${lines[1]}" = "$(printf 'file\tok\t~/notes/bugs.md: will be created')" ]
  [[ "$output" != *"gh"* ]]
  mkdir -p "$HOME/notes"; touch "$HOME/notes/bugs.md"
  t bug check
  [ "${lines[1]}" = "$(printf 'file\tok\t~/notes/bugs.md: writable')" ]
  chmod a-w "$HOME/notes/bugs.md"
  t bug check
  chmod u+w "$HOME/notes/bugs.md"
  [ "$status" -eq 1 ]
  [ "${lines[1]}" = "$(printf 'file\tfail\t~/notes/bugs.md: not a writable file')" ]
}

@test "check: the skill on some agents only is a fail (partial); --json is the rows" {
  printf 'version: 1.0.0\n' > "$HOME/.local/state/ppm/installed/anfs/pi.yml"
  mkdir -p "$SRC/anfs/kernel/packages/pi"
  printf 'meta:\n  agent: pi\n' > "$SRC/anfs/kernel/packages/pi/package.yml"
  skill_installed '"Claude Code"'
  # the universal agent counts only with the shared copy; the stub's path is elsewhere
  sed -i.bak 's#/.agents/skills/#/elsewhere/#' "$T/skills.json"
  t bug check
  [ "$status" -eq 1 ]
  [[ "$output" == *"skill"$'\t'"fail"$'\t'"anfs-bug-report: installed for Claude Code, not every agent (psm sync)"* ]]
  t --json bug check
  [ "$status" -eq 1 ]
  [[ "$output" == '[{"check":"report-to","status":"ok","detail":"github (default, ~/.config/anfs/anfs.env)"}'* ]]
  [[ "$output" == *'{"check":"skill","status":"fail",'* ]]
}


# --- events (lib/anfs/events.sh) -----------------------------------------------------------

# The one event a scope's log has (its last line), as JSON
last_event() { tail -n 1 "$HOME/.local/state/anfs/events/$1/"*.jsonl; }

@test "events: a file report logs report.created into the file's space, close report.closed; -n logs nothing" {
  to_file
  mkdir -p "$HOME/notes"
  printf 'id: notesspc22\n' > "$HOME/notes/space.yml"
  t ANFS_EVENT_LOG=on bug --title "-n first" --actual x -n
  [ "$status" -eq 0 ]
  [ ! -d "$HOME/.local/state/anfs/events" ]
  t ANFS_EVENT_LOG=on bug --package anfs/pcm --title 'it "broke"' --actual x
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
  run yq -p json -o json -I0 '[.type, .subject, .source, .data.package, .data.title, .data.to]' <<< "$(last_event notesspc22)"
  [ "$output" = "[\"io.anfs.report.created\",\"r-$DAY-1\",\"/anfs/spaces/notesspc22\",\"anfs/pcm\",\"it \\\"broke\\\"\",\"file\"]" ]
  t ANFS_EVENT_LOG=on bug close "r-$DAY-1" --commit abcdef1
  [ "$status" -eq 0 ]
  run yq -p json -o json -I0 '[.type, .subject, .data.commit, .data.source]' <<< "$(last_event notesspc22)"
  [ "$output" = "[\"io.anfs.report.closed\",\"r-$DAY-1\",\"abcdef1\",\"anfs/kernel\"]" ]
  [ "$(cat "$HOME/.local/state/anfs/events/notesspc22/"*.jsonl | wc -l | tr -d ' ')" = 2 ]
}

@test "events: GitHub reports go to the machine scope, with the repo; ANFS_EVENT_LOG=off writes nothing" {
  t bug new --title "off" --actual x -y
  [ ! -d "$HOME/.local/state/anfs/events" ]
  t ANFS_EVENT_LOG=on bug new --title "pcm up hangs" --actual "it hangs" -y
  [ "$status" -eq 0 ]
  run yq -p json -o json -I0 '[.type, .subject, .source, .data.to, .data.repo, has("data") and (.data | has("package"))]' <<< "$(last_event machine)"
  [ "$output" = '["io.anfs.report.created","acme/core#42","/anfs/machine","github","acme/core",false]' ]
  t ANFS_EVENT_LOG=on bug close "acme/stack#5" --commit abcdef1
  run yq -p json -r '.type + " " + .subject + " " + .data.source' <<< "$(last_event machine)"
  [ "$output" = "io.anfs.report.closed acme/stack#5 anfs/extensions" ]
}

# --- note (anfsd's post-merge: the same tests failed again) --------------------------------

@test "note, a file: the record gets a dated note at its end, the file's section is rewritten from it (the next one kept), report.noted; the sink renders it once" {
  notes_space
  file_report
  t bug new --title "second" --actual "z"
  printf 'Failed again at abc1234.\n\n- `x.bats`: y\n' > "$T/note"
  t ANFS_EVENT_LOG=on bug note "r-$DAY-1" --body-file "$T/note"
  [ "$status" -eq 0 ]
  [ "$output" = "r-$DAY-1: noted (~/notes/bugs.md)" ]
  rec="$HOME/.local/state/anfs/reports/notesspc22/r-$DAY-1.md"
  [ "$(tail -n 5 "$rec")" = "$(printf '### Note (%s)\n\nFailed again at abc1234.\n\n- `x.bats`: y' "$(date +%Y-%m-%d)")" ]
  # the file: the first section is the record now, the second untouched, one heading each
  awk "/^## r-$DAY-1 /{p=1} /^## r-$DAY-2 /{p=0} p" "$HOME/notes/bugs.md" > "$T/sec"
  [ "$(cat "$T/sec")" = "$(cat "$rec")" ]
  [ "$(grep -c "^## r-$DAY-" "$HOME/notes/bugs.md")" -eq 2 ]
  grep -qx "## r-$DAY-2 second" "$HOME/notes/bugs.md"
  [ "$(grep -c '^### Note' "$HOME/notes/bugs.md")" -eq 1 ]
  ev=$(last_event notesspc22)
  run yq -p json -o json -I0 '[.type, .subject]' <<< "$ev"
  [ "$output" = "[\"io.anfs.report.noted\",\"r-$DAY-1\"]" ]
  # the sink: nothing more to render (new rendered itself); after a second note from stdin, it renders once
  run bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off anfs bug __sink' _ "$ev" "$HOME/.local/bin:$SYSPATH"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  bus_up
  t ANFS_EVENT_LOG=on bug note "r-$DAY-1" --body-file - <<< "and again"
  [ "$status" -eq 0 ]
  [ "$(grep -c '^### Note' "$HOME/notes/bugs.md")" -eq 1 ]
  ev=$(last_event notesspc22)
  for i in 1 2; do
    run bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off anfs bug __sink' _ "$ev" "$HOME/.local/bin:$SYSPATH"
    [ "$status" -eq 0 ]
    if [ "$i" -eq 1 ]; then [ "$output" = "$(printf 'rendered\t%s\t%s\tnoted\tnoted' "$HOME/notes/bugs.md" "r-$DAY-1")" ]
    else [ -z "$output" ]; fi
  done
  bus_down
  [ "$(grep -c '^### Note' "$HOME/notes/bugs.md")" -eq 2 ]
  grep -qx "and again" "$HOME/notes/bugs.md"
  grep -qx "## r-$DAY-2 second" "$HOME/notes/bugs.md"
}

@test "note: --body-file required and not empty (64); an unknown id is 2; github: an issue comment, report.noted in the machine scope" {
  to_file
  t bug note "r-$DAY-1"
  [ "$status" -eq 64 ]
  t bug note "r-$DAY-1" --body-file - <<< "   "
  [ "$status" -eq 64 ]
  t bug note "r-$DAY-9" --body-file - <<< "x"
  [ "$status" -eq 2 ]
  t bug note "nonsense" --body-file - <<< "x"
  [ "$status" -eq 2 ]
  rm "$CFG/anfs/anfs.local.env"
  t ANFS_EVENT_LOG=on bug note "acme/core#7" --body-file - <<< "failed again"
  [ "$status" -eq 0 ]
  [ "$output" = "acme/core#7: noted" ]
  grep -q '^issue comment 7 --repo acme/core --body-file ' "$T/gh.log"
  run yq -p json -r '.type + " " + .subject' <<< "$(last_event machine)"
  [ "$output" = "io.anfs.report.noted acme/core#7" ]
}

# --- another host's report (remote-agents/03) ---------------------------------------------------

@test "events: a file report's report.created carries its summary (no diagnostics); a long one is cut on a character, summary_cut" {
  to_file
  mkdir -p "$HOME/notes"
  printf 'id: notesspc22\n' > "$HOME/notes/space.yml"
  t ANFS_EVENT_LOG=on ANFS_HOST=mbp2 bug --package anfs/pcm --title "pcm up" --expected "it starts" --actual "exit 1" --steps "pcm up x"
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
  run yq -p json -r '.host + "|" + .data.summary + "|" + (.data.summary_cut // "none")' <<< "$(last_event notesspc22)"
  [ "$output" = $'mbp2|### What was expected\n\nit starts\n\n### What happened\n\nexit 1\n\n### Steps to reproduce\n\npcm up x|none' ]
  # 3000 bytes of text with multi-byte characters: cut to at most 2048 bytes as JSON, valid UTF-8
  printf 'é%.0s' {1..1500} > "$T/body"
  t ANFS_EVENT_LOG=on ANFS_HOST=mbp2 bug --title "long" --body-file "$T/body"
  [ "$status" -eq 0 ] && [ -z "$stderr" ]
  line=$(last_event notesspc22)
  [ "$(yq -p json -r '.data.summary_cut' <<< "$line")" = true ]
  n=$(yq -p json -o json -I0 '.data.summary' <<< "$line" | LC_ALL=C wc -c | tr -d ' ')
  (( n <= 2049 && n > 1900 ))
  yq -p json -r '.data.summary' <<< "$line" | iconv -f UTF-8 -t UTF-8 >/dev/null
  (( $(printf '%s\n' "$line" | LC_ALL=C wc -c) <= 4096 - 512 ))
}

@test "show: a report created on another host, from its event (no record here); its status from report.closed; --host; two hosts, one id" {
  to_file
  mkdir -p "$HOME/notes"
  printf 'id: notesspc22\n' > "$HOME/notes/space.yml"
  t ANFS_EVENT_LOG=on ANFS_HOST=mbp2 bug --package anfs/pcm --title "pcm up" --actual "exit 1"
  id="r-$DAY-1"
  # the record is mbp2's: not here
  rm "$HOME/.local/state/anfs/reports/notesspc22/$id.md"
  t ANFS_HOST=mini bug show "$id"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "## $id pcm up" ]
  [ "${lines[1]}" = "Status: open" ]
  [[ "${lines[2]}" == "Created on mbp2, in notesspc22, "*", by shell:"* ]]
  [ "${lines[3]}" = 'Package: `anfs/pcm`' ]
  [[ "$output" == *$'### What happened\n\nexit 1'* ]]
  [[ "${lines[-1]}" == "from its event; the diagnostics are on mbp2 (anfs bug show $id there)" ]]
  t ANFS_HOST=mini --json bug show "$id"
  [ "$(yq -p json -r '.host + " " + .status + " " + .from + " " + (.cut | tostring)' <<< "$output")" = "mbp2 open event false" ]
  # closed on mbp2
  printf '{"specversion":"1.0","id":"%s","source":"/anfs/spaces/notesspc22","type":"io.anfs.report.closed","subject":"%s","time":"2099-01-01T00:00:00.000Z","datacontenttype":"application/json","actor":"shell:x","host":"mbp2","anfsv":1,"data":{"commit":"abcdef1","source":"anfs/kernel"}}\n' \
    "f4865fd5-a000-7000-8000-000000000000" "$id" >> "$HOME/.local/state/anfs/events/notesspc22/$(date -u +%Y-%m).bus.jsonl"
  t ANFS_HOST=mini bug show "$id"
  [ "${lines[1]}" = "Status: closed: fixed in anfs/kernel abcdef1" ]
  # this host has a report of the same id (ids are per host and space): show is its record;
  # --host mbp2 is mbp2's
  printf '## %s mine\n\nStatus: open\n\nx\n' "$id" > "$HOME/.local/state/anfs/reports/notesspc22/$id.md"
  printf '{"specversion":"1.0","id":"f4865fd5-b000-7000-8000-000000000000","source":"/anfs/spaces/notesspc22","type":"io.anfs.report.created","subject":"%s","time":"2099-01-01T00:00:00.000Z","datacontenttype":"application/json","actor":"shell:x","host":"mini","anfsv":1,"data":{"title":"mine","to":"file"}}\n' \
    "$id" >> "$HOME/.local/state/anfs/events/notesspc22/$(date -u +%Y-%m).jsonl"
  t ANFS_HOST=mini bug show "$id"
  [ "${lines[0]}" = "## $id mine" ]
  t ANFS_HOST=mini bug show "$id" --host mbp2
  [ "${lines[0]}" = "## $id pcm up" ]
  # no record here and two hosts' events: which one
  rm "$HOME/.local/state/anfs/reports/notesspc22/$id.md"
  t ANFS_HOST=studio bug show "$id"
  [ "$status" -eq 2 ] && [[ "$stderr" == *"created on more than one host (mbp2, mini): anfs bug show $id --host <host>"* ]]
  t ANFS_HOST=mini bug show "$id" --host air
  [ "$status" -eq 2 ] && [[ "$stderr" == *"no report $id from air in this host's log"* ]]
}

# --- a docs store as the target (format 2: items, not the file) --------------------------------

# A docs store (format 2) in a space: $DOCS (git, one commit), its .anfs/store.yml (prefix: proj), an
# item of a migrated report (r-20261022-4) and MIGRATION.md's row of another (r-20261022-5);
# ANFS_REPORT_TO its BACKLOG.md stub
store_docs() {
  DOCS="$HOME/sp/docs"
  mkdir -p "$DOCS/items" "$DOCS/units"
  printf 'id: projspc234\n' > "$HOME/sp/space.yml"
  mkdir -p "$DOCS/.anfs"
  printf '# docs\n' > "$DOCS/README.md"
  printf 'prefix: proj\n' > "$DOCS/.anfs/store.yml"
  printf '# Backlog\n\nMoved to items/.\n' > "$DOCS/BACKLOG.md"
  printf -- '---\ntype: unit\nid: cli\nobjective: "x"\nstate: active\n---\n' > "$DOCS/units/cli.md"
  printf -- '---\ntype: item\nid: proj-ab12\ntitle: "an old report"\nkind: bug\nstate: ready\nreport: r-20261022-4\ncreated: 2026-10-22\n---\n\nStatus: open\n\nold text\n' \
    > "$DOCS/items/proj-ab12-an-old-report.md"
  printf -- '---\ntype: item\nid: proj-cd34\ntitle: "another"\nkind: bug\nstate: ready\ncreated: 2026-10-22\n---\n\nold\n' \
    > "$DOCS/items/proj-cd34-another.md"
  printf '| Was | Id | File |\n|---|---|---|\n| `BACKLOG.md#r-20261022-5` | proj-cd34 | [items/proj-cd34-another.md](items/proj-cd34-another.md) |\n' > "$DOCS/MIGRATION.md"
  git -C "$DOCS" init -q -b main
  git -C "$DOCS" add -A
  git -C "$DOCS" -c user.name=t -c user.email=t@t commit -q -m docs
  printf 'ANFS_REPORT_TO=~/sp/docs/BACKLOG.md\nANFS_HOST=mbp2\n' > "$CFG/anfs/anfs.local.env"
  BACKLOG0=$(cat "$DOCS/BACKLOG.md")
}

# This host's part on the bus (anfs bus status's role)
bus_role() { echo "$1" > "$T/bus/role"; }

# anfsd running here (anfs bus status's pid)
bus_up() { echo 4242 > "$T/bus/pid"; }
bus_down() { rm -f "$T/bus/pid"; }

# anfs bug __sink with one event line, as anfsd runs it
sink() {
  run --separate-stderr bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off ANFS_EVENT_LOG=off anfs bug __sink' _ "$1" "$T/bin:$HOME/.local/bin:$SYSPATH"
}

# The new items (not the fixture's)
new_items() { ls "$DOCS/items" | grep -v -e '^proj-ab12-' -e '^proj-cd34-' || true; }

# One field of an item's front matter
fm() { awk -v k="$2" 'NR > 1 && $0 == "---" { exit } index($0, k ": ") == 1 { print substr($0, length(k) + 3) }' "$1"; }

@test "docs store: new is an item (the id by FORMAT.md's rule, no dsm here), never the file; close, reopen and note change its state and log" {
  store_docs
  t ANFS_EVENT_LOG=on bug new --package anfs/pcm --title 'pcm "up" fails' --actual "exit 1"
  [ "$status" -eq 0 ]
  id="r-$DAY-1"
  [ "$(cat "$DOCS/BACKLOG.md")" = "$BACKLOG0" ]
  [ "$(new_items | wc -l | tr -d ' ')" -eq 1 ]
  f="$DOCS/items/$(new_items)"
  # the store's prefix (.anfs/store.yml), 4 of base36, the slug as dsm makes it
  [[ "${f##*/}" =~ ^proj-[0-9a-z]{4}-pcm-up-fails\.md$ ]]
  iid="${f##*/}"; iid="${iid:0:9}"
  [ "$(fm "$f" id)" = "$iid" ]
  [ "$(fm "$f" type)" = item ]
  [ "$(fm "$f" kind)" = bug ]
  [ "$(fm "$f" state)" = ready ]
  [ "$(fm "$f" title)" = '"pcm \"up\" fails"' ]
  [ "$(fm "$f" report)" = "$id" ]
  [ "$(fm "$f" aka)" = "[$id]" ]
  [ "$(fm "$f" created)" = "$(date +%Y-%m-%d)" ]
  [[ "$(fm "$f" generated)" == '{by: "process:anfs-report", at: "'* ]]
  grep -qx '## Spec' "$f"
  grep -qxF "Filed with \`anfs report\` on mbp2 as $id." "$f"
  grep -qxF 'Package: `anfs/pcm`' "$f"
  grep -qx '### What happened' "$f"
  grep -qx '### Diagnostics' "$f"
  not grep -q '^Status: ' "$f"
  [ "$(sed -n '/^## Log$/,$p' "$f")" = "$(printf '## Log\n\n### %s\n\n- %s created on mbp2.' "$(date +%Y-%m-%d)" "$id")" ]
  # report.created names its item (anfs-6o1zb): the coordinator it wakes reads it
  [ "$(last_event projspc234 | yq -p json -r '.data.item')" = "$iid" ]
  # the record is as before
  grep -qx 'Status: open' "$HOME/.local/state/anfs/reports/projspc234/$id.md"
  # closed: done, closed:, a line under today's entry
  sha=$(git -C "$SRC/anfs/kernel" rev-parse --short HEAD)
  t bug close "$id" --commit "$sha"
  [ "$status" -eq 0 ]
  [ "$(fm "$f" state)" = done ]
  [ "$(fm "$f" closed)" = "$(date +%Y-%m-%d)" ]
  [ "$(tail -n 1 "$f")" = "- $id: fixed in anfs/kernel $sha ($(date +%Y-%m-%d))" ]
  [ "$(grep -c '^### ' <(sed -n '/^## Log$/,$p' "$f"))" -eq 1 ]
  t bug reopen "$id"
  [ "$(fm "$f" state)" = ready ]
  [ -z "$(fm "$f" closed)" ]
  [ "$(tail -n 1 "$f")" = "- $id: open again ($(date +%Y-%m-%d))" ]
  printf 'failed again\n\non abc\n' > "$T/note"
  t bug note "$id" --body-file "$T/note"
  [ "$status" -eq 0 ]
  [ "$(fm "$f" state)" = ready ]
  [ "$(tail -n 4 "$f")" = "$(printf -- '- %s: note 1 (%s)\n  failed again\n\n  on abc' "$id" "$(date +%Y-%m-%d)")" ]
  [ "$(new_items | wc -l | tr -d ' ')" -eq 1 ]
  [ "$(cat "$DOCS/BACKLOG.md")" = "$BACKLOG0" ]
}

@test "docs store, __sink: the item once however often it runs, its line names the item; committed, nothing; a migrated report is updated, not created again" {
  store_docs
  bus_up
  t ANFS_EVENT_LOG=on bug new --title "sunk" --actual a
  [ "$status" -eq 0 ]
  # the item is new's, anfsd up or not, so report.created names it (anfs-6o1zb)
  [ "$(new_items | wc -l | tr -d ' ')" -eq 1 ]
  f="$DOCS/items/$(new_items)"
  iid="${f##*/}"; iid="${iid:0:9}"
  id="r-$DAY-1"
  ev=$(last_event projspc234)
  [ "$(yq -p json -r '.data.item' <<< "$ev")" = "$iid" ]
  sink "$ev"
  [ "$status" -eq 0 ]
  [ "$(new_items | wc -l | tr -d ' ')" -eq 1 ]
  [ "$output" = "$(printf 'item\t%s\t%s\tcreated\tsunk\t%s' "$f" "$id" "$iid")" ]
  # no --commit, no ANFS_COMMIT: where to commit it, said
  [[ "$stderr" == *"commit it in"*"--commit does it"* ]]
  # not committed yet: said again (anfsd commits it then); committed: nothing
  sink "$ev"
  [ "$output" = "$(printf 'item\t%s\t%s\tcreated\tsunk\t%s' "$f" "$id" "$iid")" ]
  git -C "$DOCS" add -A && git -C "$DOCS" -c user.name=t -c user.email=t@t commit -q -m x
  sink "$ev"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ "$(new_items | wc -l | tr -d ' ')" -eq 1 ]
  t ANFS_EVENT_LOG=on bug close "$id" --reason "not a bug"
  ev=$(last_event projspc234)
  sink "$ev"
  [ "$output" = "$(printf 'item\t%s\t%s\tclosed\tclosed: not a bug (%s)\t%s' "$f" "$id" "$(date +%Y-%m-%d)" "$iid")" ]
  [ "$(fm "$f" state)" = done ]
  git -C "$DOCS" -c user.name=t -c user.email=t@t commit -qa -m y
  sink "$ev"
  [ -z "$output" ]
  # migrated reports: the item whose report: names it, and MIGRATION.md's row; no new item
  mkdir -p "$HOME/.local/state/anfs/reports/projspc234"
  for r in r-20261022-4 r-20261022-5; do
    printf '## %s old\n\nStatus: fixed in anfs/kernel abc1234 (2026-12-16)\n\nx\n' "$r" > "$HOME/.local/state/anfs/reports/projspc234/$r.md"
    sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-00000000000'"${r: -1}"'","source":"/anfs/spaces/projspc234","type":"io.anfs.report.closed","subject":"'"$r"'","actor":"x","host":"mbp2","anfsv":1,"data":{"commit":"abc1234"}}'
    [ "$status" -eq 0 ]
    [[ "$output" == item$'\t'* ]]
  done
  [ "$(new_items | wc -l | tr -d ' ')" -eq 1 ]
  for g in "$DOCS/items/proj-ab12-an-old-report.md" "$DOCS/items/proj-cd34-another.md"; do
    [ "$(fm "$g" state)" = done ]
    grep -q '^- r-20261022-[45]: fixed in anfs/kernel abc1234 (2026-12-16)$' "$g"
  done
  # a report.created event of a migrated report changes nothing
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000009","source":"/anfs/spaces/projspc234","type":"io.anfs.report.created","subject":"r-20261022-4","actor":"x","host":"mbp2","anfsv":1,"data":{"title":"old","to":"file"}}'
  git -C "$DOCS" add -A && git -C "$DOCS" -c user.name=t -c user.email=t@t commit -q -m z
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-000000000009","source":"/anfs/spaces/projspc234","type":"io.anfs.report.created","subject":"r-20261022-4","actor":"x","host":"mbp2","anfsv":1,"data":{"title":"old","to":"file"}}'
  [ -z "$output" ]
  [ "$(cat "$DOCS/BACKLOG.md")" = "$BACKLOG0" ]
  bus_down
}

@test "docs store, the one bus: a leaf writes nothing there; the hub writes another host's report from its events; a plain file takes this host's only" {
  store_docs
  bus_role leaf
  t ANFS_EVENT_LOG=on bug new --title "on a leaf" --actual a
  [ "$status" -eq 0 ]
  ev=$(last_event projspc234)
  [ "$(yq -p json -r '.data.item // "none"' <<< "$ev")" = none ]
  sink "$ev"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ -z "$(new_items)" ]
  [ -z "$(git -C "$DOCS" status --porcelain)" ]
  # the hub: sapphire's report.created (its summary), then its close
  bus_role hub
  created='{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000a1","source":"/anfs/spaces/projspc234","type":"io.anfs.report.created","subject":"r-20261215-3","time":"2026-12-15T10:00:00.000Z","actor":"shell:x","host":"sapphire","anfsv":1,"data":{"package":"anfs/pmm","title":"bus test from sapphire","to":"file","summary":"### What happened\n\nit broke"}}'
  sink "$created"
  [ "$status" -eq 0 ]
  f="$DOCS/items/$(new_items)"
  [[ "${f##*/}" == proj-????-bus-test-from-sapphire.md ]]
  [[ "$output" == item$'\t'"$f"$'\tr-20261215-3\tcreated\tbus test from sapphire\t'proj-* ]]
  grep -qxF 'Filed with `anfs report` on sapphire as r-20261215-3.' "$f"
  grep -qxF 'Package: `anfs/pmm`' "$f"
  grep -qx 'it broke' "$f"
  grep -qF 'is on sapphire: `anfs bug show r-20261215-3` there.' "$f"
  [ "$(fm "$f" created)" = 2026-12-15 ]
  # this host's report of the same id is another item
  printf '## r-20261215-3 mine\n\nStatus: open\n\nx\n' > "$HOME/.local/state/anfs/reports/projspc234/r-20261215-3.md"
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000a2","source":"/anfs/spaces/projspc234","type":"io.anfs.report.created","subject":"r-20261215-3","actor":"x","host":"mbp2","anfsv":1,"data":{"title":"mine","to":"file"}}'
  [ "$(new_items | wc -l | tr -d ' ')" -eq 2 ]
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000a3","source":"/anfs/spaces/projspc234","type":"io.anfs.report.closed","subject":"r-20261215-3","time":"2026-12-16T01:00:00.000Z","actor":"x","host":"sapphire","anfsv":1,"data":{"commit":"abcdef1","source":"anfs/kernel"}}'
  [ "$status" -eq 0 ]
  [ "$(fm "$f" state)" = done ]
  [ "$(tail -n 1 "$f")" = "- r-20261215-3: fixed in anfs/kernel abcdef1 (2026-12-16)" ]
  [ "$(new_items | wc -l | tr -d ' ')" -eq 2 ]
  # another space's event: nothing
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000a4","source":"/anfs/spaces/zzzzz23456","type":"io.anfs.report.created","subject":"r-20261215-9","actor":"x","host":"sapphire","anfsv":1,"data":{"title":"t","to":"file"}}'
  [ -z "$output" ]
  # a plain file on the hub: another host's report is not this host's to render
  notes_space
  printf 'ANFS_REPORT_TO=~/notes/bugs.md\nANFS_HOST=mbp2\n' > "$CFG/anfs/anfs.local.env"
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000a5","source":"/anfs/spaces/notesspc22","type":"io.anfs.report.created","subject":"r-20261215-4","actor":"x","host":"sapphire","anfsv":1,"data":{"title":"t","to":"file"}}'
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ ! -e "$HOME/notes/bugs.md" ]
  [ "$(cat "$DOCS/BACKLOG.md")" = "$BACKLOG0" ]
}

# anfs bug __sink --commit, as anfsd runs it (anfs-zf3vi): what it wrote committed by commit.sh
sink_commit() {
  run --separate-stderr bash -c 'printf "%s\n" "$1" | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$2" ANFS_LOG=off ANFS_EVENT_LOG=off GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t anfs bug __sink --commit' _ "$1" "$T/bin:$HOME/.local/bin:$SYSPATH"
}

@test "docs store, __sink --commit: the item committed alone (Dsm-Item:, anfsd's trailer), once; refused, exit 1 and the next try commits it" {
  store_docs
  t ANFS_EVENT_LOG=on bug new --title "a long title that goes on and on past sixty characters, to be cut" --actual a
  [ "$status" -eq 0 ]
  f="$DOCS/items/$(new_items)"
  iid="${f##*/}"; iid="${iid:0:9}"
  id="r-$DAY-1"
  ev=$(last_event projspc234)
  # someone else's change in the store stays as it is
  echo dirt >> "$DOCS/README.md"
  sink_commit "$ev"
  [ "$status" -eq 0 ]
  [[ "$output" == item$'\t'"$f"$'\t'"$id"$'\t'created$'\t'* ]]
  [[ "$stderr" == *"committed "*" in "* ]]
  [ "$(git -C "$DOCS" log -1 --format=%s)" = "$iid: $id created: a long title that goes on and on past sixty characters, to … (anfsd)" ]
  [ "$(git -C "$DOCS" log -1 --format='%(trailers:key=Dsm-Item,valueonly)' | head -n 1)" = "$iid" ]
  [ "$(git -C "$DOCS" log -1 --format='%(trailers:key=Generated-By,valueonly)' | head -n 1)" = "anfsd report sink" ]
  [ "$(git -C "$DOCS" show --name-only --format= HEAD)" = "items/${f##*/}" ]
  [ "$(git -C "$DOCS" status --porcelain)" = " M README.md" ]
  # delivered again: nothing to write, nothing to commit
  n=$(git -C "$DOCS" rev-list --count HEAD)
  sink_commit "$ev"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  [ "$(git -C "$DOCS" rev-list --count HEAD)" -eq "$n" ]
  # closed while the store is mid-merge: written, refused (exit 1), the next try commits it
  t ANFS_EVENT_LOG=on bug close "$id" --reason "not a bug"
  ev=$(last_event projspc234)
  touch "$DOCS/.git/MERGE_HEAD"
  sink_commit "$ev"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"not committed in"*"a merge is under way"* ]]
  [ "$(git -C "$DOCS" rev-list --count HEAD)" -eq "$n" ]
  rm "$DOCS/.git/MERGE_HEAD"
  sink_commit "$ev"
  [ "$status" -eq 0 ]
  [ "$(git -C "$DOCS" log -1 --format=%s)" = "$iid: $id closed: not a bug (anfsd)" ]
  [ "$(fm "$f" state)" = done ]
  [ -z "$(git -C "$DOCS" status --porcelain -- items)" ]
}

@test "__sink --commit, a plain file: committed when git tracks it; one it does not track is left, said; in no repository, said" {
  notes_space
  to_file
  git -C "$HOME/notes" init -q -b main
  t ANFS_EVENT_LOG=on bug new --title "first" --actual a
  ev=$(last_event notesspc22)
  # untracked: rendered, not committed
  : > "$HOME/notes/bugs.md"
  sink_commit "$ev"
  [ "$status" -eq 0 ]
  [[ "$output" == rendered$'\t'* ]]
  [[ "$stderr" == *"not committed: ~/notes/bugs.md is not tracked in ~/notes"* ]]
  not git -C "$HOME/notes" rev-parse -q --verify HEAD
  # tracked: the render committed, that path only
  git -C "$HOME/notes" add bugs.md space.yml
  git -C "$HOME/notes" -c user.name=t -c user.email=t@t commit -q -m start
  : > "$HOME/notes/bugs.md"
  git -C "$HOME/notes" -c user.name=t -c user.email=t@t commit -q -am empty
  sink_commit "$ev"
  [ "$status" -eq 0 ]
  [ "$(git -C "$HOME/notes" log -1 --format=%s)" = "bugs: r-$DAY-1 created: first (anfsd)" ]
  [ -z "$(git -C "$HOME/notes" log -1 --format='%(trailers:key=Dsm-Item,valueonly)')" ]
  [ -z "$(git -C "$HOME/notes" status --porcelain -- bugs.md)" ]
  sha=$(git -C "$SRC/anfs/kernel" rev-parse --short HEAD)
  t ANFS_EVENT_LOG=on bug close "r-$DAY-1" --commit "$sha"
  sink_commit "$(last_event notesspc22)"
  [ "$status" -eq 0 ]
  [ "$(git -C "$HOME/notes" log -1 --format=%s)" = "bugs: r-$DAY-1 fixed in anfs/kernel $sha (anfsd)" ]
  # no repository around the file
  rm -rf "$HOME/notes/.git"
  t ANFS_EVENT_LOG=on bug new --title "second" --actual a
  : > "$HOME/notes/bugs.md"
  sink_commit "$(last_event notesspc22)"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"not committed: ~/notes/bugs.md is in no git repository"* ]]
  # an option it does not take
  run bash -c 'echo x | env -i ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$1" ANFS_LOG=off anfs bug __sink --push' _ "$HOME/.local/bin:$SYSPATH"
  [ "$status" -eq 64 ]
}

@test "docs store: dsm new item allocates the id when dsm is installed" {
  store_docs
  cat > "$T/bin/dsm" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_DIR/dsm.log"
[[ "$1 $2" == "new item" ]] || exit 0
src=""; while [[ $# -gt 0 ]]; do [[ "$1" != --source ]] || src="$2"; shift; done
printf -- '---\ntype: item\nid: proj-zz99\n---\n' > "$src/items/proj-zz99-from-dsm.md"
printf '{"result":{"id":"proj-zz99","path":"%s"}}\n' "$src/items/proj-zz99-from-dsm.md"
STUB
  chmod +x "$T/bin/dsm"
  t bug new --title "via dsm" --actual a
  [ "$status" -eq 0 ]
  [ "$(new_items)" = proj-zz99-from-dsm.md ]
  [ "$(cat "$T/dsm.log")" = "new item --source $DOCS --kind bug --state ready --json -- via dsm" ]
  f="$DOCS/items/proj-zz99-from-dsm.md"
  [ "$(fm "$f" id)" = proj-zz99 ]
  [ "$(fm "$f" report)" = "r-$DAY-1" ]
  grep -qx '## Log' "$f"
}

@test "docs store: list reads its items (dsm list) and this host's records, each judged as status does (anfs-2erw)" {
  store_docs
  bus_role hub
  t bug new --package anfs/pcm --title "mine, open" --actual a
  [ "$status" -eq 0 ]
  mine="r-$DAY-1"
  # another host's report, from its events: an item with no record here; then closed with no fix
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000b1","source":"/anfs/spaces/projspc234","type":"io.anfs.report.created","subject":"r-20261215-3","time":"2026-12-15T10:00:00.000Z","actor":"x","host":"sapphire","anfsv":1,"data":{"package":"anfs/pmm","title":"from sapphire","to":"file","summary":"it broke"}}'
  sink '{"specversion":"1.0","id":"01a169de-e9bb-7000-8000-0000000000b2","source":"/anfs/spaces/projspc234","type":"io.anfs.report.closed","subject":"r-20261215-3","actor":"x","host":"sapphire","anfsv":1,"data":{"reason":"not a bug"}}'
  # a record no item shows (a leaf wrote it, say)
  printf '## r-20261201-7 only a record\n\nStatus: open\n\nPackage: `anfs/ppm`\n' > "$HOME/.local/state/anfs/reports/projspc234/r-20261201-7.md"
  # no dsm here: the store's items/ files
  t --json bug list
  [ "$status" -eq 0 ]
  [ "$(yq -p json -oy -r "length" <<< "$output")" -eq 4 ]
  [ "$(yq -p json -oy -r '.[] | select(.id == "r-20261215-3") | .title' <<< "$output")" = "from sapphire" ]
  # with dsm: its list is what is read (a stub that lists the store's items)
  cat > "$T/bin/dsm" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_DIR/dsm.log"
[[ "$1" == list ]] || exit 1
src="${!#}" sep=""
printf '['
for f in "$src"/items/*.md; do printf '%s{"path":"%s","title":"%s"}' "$sep" "$f" "$(basename "$f")"; sep=,; done
printf ']\n'
STUB
  chmod +x "$T/bin/dsm"
  t --json bug list
  [ "$status" -eq 0 ]
  grep -qx "list --json -- $DOCS" "$T/dsm.log"
  row() { yq -p json -oy -r ".[] | select(.id == \"$1\") | .$2" <<< "$output"; }
  [ "$(row "$mine" status)" = open ]
  [ "$(row "$mine" package)" = anfs/pcm ]
  [ "$(row r-20261215-3 status)" = closed ]
  [ "$(row r-20261215-3 package)" = anfs/pmm ]
  [ "$(row r-20261201-7 status)" = open ]
  [ "$(row r-20261022-4 status)" = open ]
  # the migrated report closed with a fix: fixed (anfs/kernel's commit, which this host has: available)
  sha=$(git -C "$SRC/anfs/kernel" rev-parse --short HEAD)
  printf '\n## Log\n\n### 2026-12-16\n\n- r-20261022-4: fixed in anfs/kernel %s (2026-12-16)\n' "$sha" >> "$DOCS/items/proj-ab12-an-old-report.md"
  sed -i.bak 's/^state: ready$/state: done/' "$DOCS/items/proj-ab12-an-old-report.md" && rm "$DOCS/items/"*.bak
  t --json bug list
  [ "$(row r-20261022-4 status)" = available ]
  # this host's record judges this host's item
  t bug close "$mine" --commit "$sha"
  t --json bug list
  [ "$(row "$mine" status)" = available ]
  [[ "$(row r-20261215-3 title)" == proj-*-from-sapphire.md ]]
  # mine, the migrated one, sapphire's and the record alone (MIGRATION.md's row has no report: item)
  [ "$(yq -p json -oy -r "length" <<< "$output")" -eq 4 ]
  # report check: the file is in a docs store, its reports its items
  t bug check
  [[ "$output" == *"in docs store ~/sp/docs, reports are its items"* ]]
}
