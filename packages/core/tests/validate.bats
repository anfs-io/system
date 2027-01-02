#!/usr/bin/env bats
# lib/anfs/validate.sh and cli.sh's validate family (anfs-g2buy, in anfs-gptfs Q23 b's order):
# every tool's `<kind> validate` (the first kind's noun implicit: `fake validate`), `config validate` (core's rules, no tool code)
# and `installation validate`; one list, THING RULE STATUS DETAIL (--json also file, line, field,
# fix, tool); on a terminal the rows not ok, the counts and next:; exit 0, 1 on a fail, --strict a
# warn too; a subject the tool has no rules for, a skip row; --staged reads git's index; nothing is
# written. And `anfs validate`: every installed tool's config and installation, through their commands.
# A fake tool on this checkout's libraries, run from its own package (its kind is its package.yml's),
# in a temp HOME with every XDG directory inside it.
# Run: timeout 300 bats packages/core/tests/validate.bats </dev/null

load not

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local core
  core=$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)
  LIB="$core/distro/lib/anfs"
  ANFS="$core/distro/bin/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.local/bin" "$HOME/.config/anfs" "$HOME/.config/anfs/tools/fake" "$HOME/.local/state" "$HOME/.cache" "$T/tmp"
  printf 'organizations:\n' > "$HOME/.config/anfs/machine.yml"
  # fake: a tool on core's libraries, in its package (meta.kinds: widgets), linked into the bin
  PKG="$T/src/packages/fake"
  mkdir -p "$PKG/home/.local/bin" "$PKG/home/.config/anfs/tools/fake"
  cat > "$PKG/package.yml" <<'EOF'
version: 0.1.0
description: "fake: widgets"
meta:
  kinds:
    - {name: widgets, noun: widget, installed: true}
EOF
  cat > "$PKG/home/.local/bin/fake" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
source "$ANFS_LIB/bash.sh"
source "$ANFS_LIB/paths.sh"
source "$ANFS_LIB/log.sh"
source "$ANFS_LIB/cli.sh"
source "$ANFS_LIB/table.sh"
source "$ANFS_LIB/config.sh"
anfs_tool_paths fake
CLI_TOOL=fake CLI_VERSION=0.1.0 CLI_NOUN=widget
CLI_DESCRIPTION="fake: widgets"
cli_cmd list "The widgets" --alias ls --table "ITEM:item STATUS:status" --grant read
cmd_list() { :; }
anfs_config_declare
# a widget is a directory with a widget.yml: color: red is a fail, blue a warn, else ok
cli_validate_widget() {
  local w f c
  (( $# )) || set -- "$WIDGETS"/*
  for w in "$@"; do
    [[ "$w" == */* ]] || w="$WIDGETS/$w"
    f="$w/widget.yml"
    [[ -f "$f" ]] || { anfs_finding "$w" widget.yml fail "no widget.yml" fix="fake new ${w##*/}"; continue; }
    c=$(sed -n 's/^color: *//p' "$f")
    case "$c" in
      red) anfs_finding "${w##*/}" color fail "red is not allowed" file="$f" line=1 field=color fix="fake paint ${w##*/}" ;;
      blue) anfs_finding "${w##*/}" color warn "blue: SHOULD be green" file="$f" line=1 field=color ;;
      *) anfs_finding "${w##*/}" color ok "$c" file="$f" field=color ;;
    esac
  done
}
cli_validate_installed() { anfs_finding "fake/one" link ok "~/.fakerc"; }
WIDGETS="${ANFS_FAKE_WIDGETS:-$HOME/widgets}"
cli_standard
cli_dispatch "$@"
SH
  chmod +x "$PKG/home/.local/bin/fake"
  ln -s "$PKG/home/.local/bin/fake" "$HOME/.local/bin/fake"
  printf '# fake settings\n# Where the widgets are\n#ANFS_FAKE_WIDGETS=~/widgets\n# A token\n#ANFS_FAKE_TOKEN=\n' > "$PKG/home/.config/anfs/tools/fake/fake.env"
  ln -s "$PKG/home/.config/anfs/tools/fake/fake.env" "$HOME/.config/anfs/tools/fake/fake.env"
  # bare: a tool with a kind and no rules, and no settings
  BARE="$T/src/packages/bare"
  mkdir -p "$BARE/home/.local/bin"
  printf 'version: 0.1.0\nmeta:\n  kinds:\n    - {name: gadgets, noun: gadget}\n' > "$BARE/package.yml"
  cat > "$BARE/home/.local/bin/bare" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
source "$ANFS_LIB/bash.sh"
source "$ANFS_LIB/paths.sh"
source "$ANFS_LIB/log.sh"
source "$ANFS_LIB/cli.sh"
source "$ANFS_LIB/table.sh"
anfs_tool_paths bare
CLI_TOOL=bare CLI_VERSION=0.1.0 CLI_NOUN=gadget
CLI_DESCRIPTION="bare: gadgets, no rules"
cli_cmd list "The gadgets" --alias ls --table "ITEM:item STATUS:status" --grant read
cmd_list() { :; }
cli_standard
cli_dispatch "$@"
SH
  chmod +x "$BARE/home/.local/bin/bare"
  ln -s "$BARE/home/.local/bin/bare" "$HOME/.local/bin/bare"
  mkdir -p "$HOME/widgets/w1" "$HOME/widgets/w2" "$HOME/widgets/w3"
  echo 'color: green' > "$HOME/widgets/w1/widget.yml"
  echo 'color: blue' > "$HOME/widgets/w2/widget.yml"
  echo 'color: green' > "$HOME/widgets/w3/widget.yml"
}

# A command in a clean environment: the temp HOME, every XDG directory in it; NAME=value first
t() {
  local -a vars=()
  while [[ "${1:-}" == *=* ]]; do vars+=("$1"); shift; done
  run env -i HOME="$HOME" PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" USER=tester \
    TMPDIR="$T/tmp" LANG=en_US.UTF-8 TERM=dumb ANFS_LIB="$LIB" _ANFS_MACHINE_DEFAULT= \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" \
    ANFS_LOG=off ANFS_EVENT_LOG=off "${vars[@]}" "$@" </dev/null
}

@test "the family: <noun> validate per kind it keeps (the first's noun implicit), config validate, installation validate" {
  t fake validate -h
  [ "$status" -eq 0 ]
  [[ "$output" == "Its widgets against their rules"* ]]
  [[ "$output" == *"Usage: fake validate "* ]]
  t fake config -h
  [[ "$output" == *"validate "*"Its settings"* ]]
  t fake installation -h
  [[ "$output" == *"validate "*"What it put on this machine"* ]]
  t fake __summaries
  [[ "$output" == *"validate"$'\t'"Its widgets"* && "$output" == *"config validate"$'\t'* && "$output" == *"installation validate"$'\t'* ]]
  # every subject only reads (the toolkit API's grant)
  t fake __grant validate
  [[ "$output" == read* ]]
  t fake __grant config validate
  [[ "$output" == read* ]]
  # and each a method of the toolkit API, the noun in full
  t fake __schema
  [ "$(jq -c '[.methods[].name | select(endswith(".validate"))]' <<< "$output")" = \
    '["fake.widget.validate","fake.config.validate","fake.installation.validate"]' ]
  # its names, or none at all: every one; the noun typed, the same command
  t _ANFS_TABLE=tsv fake validate w1
  [ "$status" -eq 0 ]
  [ "$output" = $'w1\tcolor\tok\tgreen' ]
  t _ANFS_TABLE=tsv fake widget validate w1
  [ "$output" = $'w1\tcolor\tok\tgreen' ]
  t _ANFS_TABLE=tsv fake validate
  [ "${#lines[@]}" -eq 3 ]
  # the old order is gone
  t fake validate config
  [ "$status" -ne 0 ] || [[ "$output" != *"config"*"ok"* ]]
  # a tool whose kinds do not install: no installation validate
  t bare validate -h
  [[ "$output" == "Its gadgets"* ]]
  t bare installation validate
  [ "$status" -eq 64 ]
}

@test "a subject whose noun is a command too: <command> validate its validate, the command else (dsm index validate)" {
  mkdir -p "$T/src/packages/solo/home/.local/bin"
  cat > "$T/src/packages/solo/home/.local/bin/solo" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
source "$ANFS_LIB/bash.sh"
source "$ANFS_LIB/paths.sh"
source "$ANFS_LIB/log.sh"
source "$ANFS_LIB/cli.sh"
source "$ANFS_LIB/table.sh"
CLI_TOOL=solo CLI_VERSION=0.1.0
CLI_DESCRIPTION="solo: a gauge"
CLI_VALIDATE_KINDS="gauge"
cli_cmd gauge "Read the gauge" --arg "[dir]"
cmd_gauge() { printf 'gauge read %s\n' "${1:-here}"; }
cli_validate_gauge() { anfs_finding "${1:-here}" gauge ok "its needle"; }
cli_standard
cli_dispatch "$@"
SH
  chmod +x "$T/src/packages/solo/home/.local/bin/solo"
  ln -s "$T/src/packages/solo/home/.local/bin/solo" "$HOME/.local/bin/solo"
  t _ANFS_TABLE=tsv solo gauge validate there
  [ "$status" -eq 0 ]
  [ "$output" = $'there\tgauge\tok\tits needle' ]
  t solo gauge validate -h
  [[ "$output" == *"Usage: solo gauge validate "* ]]
  # the command itself, its words as before
  t solo gauge there
  [ "$output" = "gauge read there" ]
  t solo gauge
  [ "$output" = "gauge read here" ]
}

@test "--json: every row, the keys thing rule status detail file line field fix tool; line a number" {
  echo 'color: red' > "$HOME/widgets/w3/widget.yml"
  t fake validate --json
  [ "$status" -eq 1 ]
  [ "$(jq -c '.[2]' <<< "$output")" = "{\"thing\":\"w3\",\"rule\":\"color\",\"status\":\"fail\",\"detail\":\"red is not allowed\",\"file\":\"$HOME/widgets/w3/widget.yml\",\"line\":1,\"field\":\"color\",\"fix\":\"fake paint w3\",\"tool\":\"fake\"}" ]
  [ "$(jq -c '.[0] | [.line, .fix]' <<< "$output")" = '[null,null]' ]
  [ "$(jq -r '[.[].status] | join(" ")' <<< "$output")" = "ok warn fail" ]
  # no summary, no next: under --json
  [ "$(jq -e 'type == "array"' <<< "$output")" = true ]
}

@test "exit: 0 with no fail, a warn too; 1 with a fail; --strict: 1 with a warn" {
  t fake validate w1
  [ "$status" -eq 0 ]
  t fake validate w1 "$HOME/widgets/w2"
  [ "$status" -eq 0 ]
  t fake validate --strict w2
  [ "$status" -eq 1 ]
  t fake validate --strict w1
  [ "$status" -eq 0 ]
  echo 'color: red' > "$HOME/widgets/w1/widget.yml"
  t fake validate w1
  [ "$status" -eq 1 ]
  # through the toolkit API: 0, the rows say it
  t ANFS_RPC=1 fake validate w1 --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0].status' <<< "$output")" = fail ]
}

@test "a terminal: the rows not ok, the counts and the first fix as next:; -a every row; piped every row" {
  echo 'color: red' > "$HOME/widgets/w3/widget.yml"
  t _ANFS_TABLE=aligned fake validate
  [ "$status" -eq 1 ]
  [[ "${lines[0]}" == THING*RULE*STATUS*DETAIL ]]
  [ "${#lines[@]}" -eq 5 ]
  [[ "${lines[1]}" == w2*color*warn*"blue: SHOULD be green" ]]
  [[ "${lines[2]}" == w3*color*fail*"red is not allowed" ]]
  [ "${lines[3]}" = "fake validate: 1 ok, 1 warn, 1 fail" ]
  [ "${lines[4]}" = "next: fake paint w3" ]
  t _ANFS_TABLE=aligned fake validate -a
  [ "${#lines[@]}" -eq 6 ]
  [[ "${lines[1]}" == w1*ok* ]]
  [ "${lines[5]}" = "next: fake paint w3" ]
  # all ok: no list, the counts
  t _ANFS_TABLE=aligned fake validate w1
  [ "$status" -eq 0 ]
  [ "$output" = "fake validate: 1 ok" ]
  # piped: every row, nothing else; the list flags apply
  t _ANFS_TABLE=tsv fake validate
  [ "${#lines[@]}" -eq 3 ]
  t _ANFS_TABLE=tsv fake validate --status=fail --columns=thing,fix
  [ "$output" = $'w3\tfake paint w3' ]
}

@test "skip: a subject the tool has no rules for, and one with nothing to look at" {
  t _ANFS_TABLE=tsv bare validate
  [ "$status" -eq 0 ]
  [ "$output" = $'bare\tgadget\tskip\tno rules for a gadget yet (cli_validate_gadget)' ]
  t _ANFS_TABLE=tsv bare config validate
  [ "$status" -eq 0 ]
  [[ "$output" == $'bare\tconfig\tskip\tships no settings ('*'bare.env)' ]]
  # --staged where the index changes none
  mkdir -p "$T/repo" && git -C "$T/repo" init -q
  cd "$T/repo"
  t _ANFS_TABLE=tsv fake validate --staged
  [ "$status" -eq 0 ]
  [ "$output" = $'fake\twidget\tskip\tthe index changes no widget' ]
}

@test "config: a name the tool does not declare, and one the environment overrides, warn; never a value" {
  t _ANFS_TABLE=tsv fake config validate
  [ "$status" -eq 0 ]
  [[ "$output" == $'fake\tconfig\tok\t'* ]]
  printf 'ANFS_FAKE_WIDGETS=/srv/w\nANFS_FAKE_WIDGTES=/srv/typo\n' > "$HOME/.config/anfs/tools/fake/fake.local.env"
  t ANFS_FAKE_TOKEN=s3cr3t-value-123 ANFS_FAKE_COLOUR=red fake config validate --json
  [ "$status" -eq 0 ]
  not grep -q 's3cr3t' <<< "$output"
  not grep -q '/srv/' <<< "$output"
  [ "$(jq -c '[.[] | [.thing, .rule, .status, .line, .fix]]' <<< "$output")" = \
    '[["ANFS_FAKE_TOKEN","config.env","warn",null,"unset ANFS_FAKE_TOKEN"],["ANFS_FAKE_WIDGTES","config.declared","warn",2,"fake config remove ANFS_FAKE_WIDGTES"],["ANFS_FAKE_COLOUR","config.declared","warn",null,"unset ANFS_FAKE_COLOUR"]]' ]
  t ANFS_FAKE_TOKEN=x fake config validate --strict
  [ "$status" -eq 1 ]
}

@test "installed: the tool's rows, its names; never a write anywhere in HOME" {
  t fake installation validate --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.[0] | .thing + " " + .rule + " " + .status' <<< "$output")" = "fake/one link ok" ]
  echo 'color: red' > "$HOME/widgets/w1/widget.yml"
  # the register's cache and the like, once; then nothing is made, changed or taken away
  t fake validate -h
  t bare validate -h
  local before
  before=$(cd "$HOME" && find . | LC_ALL=C sort)
  touch "$T/marker"
  sleep 1
  t fake validate
  t _ANFS_TABLE=aligned fake validate -a
  t fake config validate --json
  t fake installation validate
  t bare validate
  [ -z "$(find "$HOME" -newer "$T/marker")" ] || { find "$HOME" -newer "$T/marker"; false; }
  [ "$before" = "$(cd "$HOME" && find . | LC_ALL=C sort)" ]
}

@test "--staged: the records the index changes, as staged; their paths the repository's" {
  local r="$T/repo"
  mkdir -p "$r/widgets/a" "$r/widgets/b" "$r/widgets/c"
  echo 'color: green' > "$r/widgets/a/widget.yml"
  echo 'color: green' > "$r/widgets/b/widget.yml"
  echo 'color: green' > "$r/widgets/c/widget.yml"
  git -C "$r" init -q
  git -C "$r" add -A && git -C "$r" -c user.name=t -c user.email=t@t commit -qm init
  # a staged red, then the work tree green again: the index's is validated
  echo 'color: red' > "$r/widgets/a/widget.yml"
  git -C "$r" add widgets/a/widget.yml
  echo 'color: green' > "$r/widgets/a/widget.yml"
  # b changed in the work tree only: not staged, not validated
  echo 'color: red' > "$r/widgets/b/widget.yml"
  cd "$r"
  t fake validate --staged --json
  [ "$status" -eq 1 ]
  [ "$(jq -c '[.[] | [.thing, .status, .file]]' <<< "$output")" = "[[\"a\",\"fail\",\"$r/widgets/a/widget.yml\"]]" ]
  # names and --staged: one or the other
  t fake validate --staged a
  [ "$status" -eq 64 ]
  # no temp tree left
  [ -z "$(ls -A "$T/tmp" | grep anfs-staged || true)" ]
}

@test "--at REV: the records as a commit holds them, every one or those named; a commit not there fails" {
  local r="$T/repo"
  mkdir -p "$r/widgets/a" "$r/widgets/b"
  echo 'color: red' > "$r/widgets/a/widget.yml"
  echo 'color: green' > "$r/widgets/b/widget.yml"
  git -C "$r" init -q
  git -C "$r" add -A && git -C "$r" -c user.name=t -c user.email=t@t commit -qm one
  git -C "$r" tag v1
  # the work tree and the next commit green: v1's red is what --at v1 sees
  echo 'color: green' > "$r/widgets/a/widget.yml"
  git -C "$r" add -A && git -C "$r" -c user.name=t -c user.email=t@t commit -qm two
  t fake validate --at v1 --repo "$r" --json
  [ "$status" -eq 1 ]
  [ "$(jq -c '[.[] | [.thing, .status, .file]] | sort' <<< "$output")" = \
    "[[\"a\",\"fail\",\"$r/widgets/a/widget.yml\"],[\"b\",\"ok\",\"$r/widgets/b/widget.yml\"]]" ]
  t fake validate --at v1 --repo "$r" b --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.[] | .thing]' <<< "$output")" = '["b"]' ]
  t fake validate --at HEAD --repo "$r"
  [ "$status" -eq 0 ]
  t fake validate --at nope --repo "$r"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no such commit"* ]]
  t fake validate --at v1 --staged --repo "$r"
  [ "$status" -eq 64 ]
  [ -z "$(ls -A "$T/tmp" | grep anfs-staged || true)" ]
}

@test "git check pre-commit: each kind's validate --staged, in-process; the rows not ok on stderr, a fail refuses, a warn does not" {
  local r="$T/repo"
  mkdir -p "$r/widgets/a" "$r/widgets/b"
  echo 'color: green' > "$r/widgets/a/widget.yml"
  echo 'color: green' > "$r/widgets/b/widget.yml"
  git -C "$r" init -q
  git -C "$r" add -A && git -C "$r" -c user.name=t -c user.email=t@t commit -qm init
  cd "$r"
  # nothing staged, or all ok: nothing said
  t fake git check pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  echo 'color: green ' > widgets/b/widget.yml
  git add -A
  t fake git check pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # a warn: said, the commit goes on
  echo 'color: blue' > widgets/a/widget.yml
  git add -A
  t fake git check pre-commit
  [ "$status" -eq 0 ]
  [[ "$output" == *THING*RULE*STATUS*DETAIL* && "$output" == *"a "*color*warn* ]] || { echo "$output"; false; }
  [[ "$output" == *"fake git check pre-commit: "*"1 warn"* ]]
  # a fail refuses, with its fix as next:
  echo 'color: red' > widgets/a/widget.yml
  git add -A
  t fake git check pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *color*fail*"red is not allowed"* && "$output" == *"next: fake paint a"* ]] || { echo "$output"; false; }
  # its manifest deleted alone: the folder is validated (no widget.yml), a removal whole is not
  git reset -q --hard
  echo x > widgets/a/other && git add widgets/a/other && git -c user.name=t -c user.email=t@t commit -qm other
  git rm -q widgets/a/widget.yml
  t fake git check pre-commit
  [ "$status" -eq 1 ]
  [[ "$output" == *widget.yml*fail*"no widget.yml"* ]] || { echo "$output"; false; }
  git rm -rqf widgets/a
  t fake git check pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # a tool with a kind and no rules: nothing
  mkdir -p gadgets/g && echo x > gadgets/g/gadget.yml && git add -A
  t bare git check pre-commit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$(ls -A "$T/tmp" | grep anfs-staged || true)" ]
}

@test "anfs validate: anfs's settings, then every installed tool's config and installed, each row's tool" {
  # what ppm recorded: fake and bare, installed (their links into the bin)
  mkdir -p "$HOME/.local/state/anfs/tools/ppm/installed/test"
  printf 'version: "0.1.0"\nfiles:\n  - ".local/bin/fake"\n' > "$HOME/.local/state/anfs/tools/ppm/installed/test/fake.yml"
  printf 'version: "0.1.0"\nfiles:\n  - ".local/bin/bare"\n' > "$HOME/.local/state/anfs/tools/ppm/installed/test/bare.yml"
  t "$ANFS" validate --json
  [ "$(jq -e 'type == "array"' <<< "$output")" = true ] || { echo "$output"; false; }
  [ "$(jq -r '[.[] | select(.tool == "fake") | .thing + " " + .rule + " " + .status] | join(",")' <<< "$output")" = \
    "fake config ok,fake/one link ok" ]
  [ "$(jq -r '[.[] | select(.tool == "bare") | .rule + " " + .status] | join(",")' <<< "$output")" = "config skip" ]
  [ "$(jq -r '[.[] | select(.tool == "anfs")] | length' <<< "$output")" -ge 1 ]
  [ "$(jq -r '[.[] | select(.tool == "ppm")] | length' <<< "$output")" -ge 1 ]
  # a tool's warn is the machine's
  t ANFS_FAKE_TOKEN=x _ANFS_TABLE=aligned "$ANFS" validate --strict
  [ "$status" -eq 1 ]
  [[ "$output" == *ANFS_FAKE_TOKEN*config.env*warn* ]]
  [[ "$output" == *"anfs validate: "* ]]
}

# A git repository at <dir> with its files (path content, \n-escaped), committed
gitrepo() {
  local d="$1" f
  shift
  git init -q -b main "$d"
  while (( $# >= 2 )); do mkdir -p "$(dirname "$d/$1")"; printf '%b' "$2" > "$d/$1"; shift 2; done
  git -C "$d" add -A && git -C "$d" -c user.name=t -c user.email=t@example.com commit -q -m start
}

@test "anfs source validate: core's repository rules where the repo declares them, a row a hit with its file and line; none declared, a skip" {
  local r="$T/repo" o="$T/ownership.sh"
  # the stack checkout layering.sh reads its terms from: one package, zork
  mkdir -p "$T/stack/packages/zork"
  gitrepo "$r" .layering-allow '# none\n' lib/x.sh 'echo ok\nrun zork apply\n' .ownership-allow 'lib/y.sh:pcm:containers anfs-1x2y3 # gone\nlib/z.sh:pmm:machines\n'
  # ownership's checker as git config names it (anfs.ownershipCheck): its report, as tests/ownership.sh prints one
  printf '#!/usr/bin/env bash\ncat >&2 <<X\nownership: %s: these .ownership-allow entries no longer match: remove them (the debt is paid)\n  lib/y.sh:pcm:containers\nownership: %s: these .ownership-allow entries name no item (the one that removes the hit):\n  lib/z.sh:pmm:machines\nownership: names another tool'"'"'s files:\n  lib/x.sh:1: pcm'"'"'s containers\nX\nexit 1\n' "$r" "$r" > "$o"
  git -C "$r" config anfs.ownershipCheck "$o"
  t LAYERING_STACK="$T/stack" "$ANFS" source validate "$r" --json
  [ "$status" -eq 1 ] || { echo "$output"; false; }
  # layering: core's tests/layering.sh (the core checkout's), its hit with its file and line
  [ "$(jq -r '.[] | select(.rule == "layering" and .status == "fail") | "\(.thing) \(.line) \(.file) \(.detail)"' <<< "$output")" = "lib/x.sh 2 $r/lib/x.sh names zork" ]
  [ "$(jq -r '[.[] | select(.rule == "ownership") | "\(.thing) \(.status) \(.line // "-")"] | join(",")' <<< "$output")" = "lib/y.sh warn 1,lib/z.sh fail 2,lib/x.sh fail 1" ]
  [[ "$(jq -r '.[] | select(.rule == "ownership" and .status == "warn") | .detail' <<< "$output")" == *"no longer matches: remove it"* ]]
  [ "$(jq -r '[.[] | select(.rule == "calls")] | length' <<< "$output")" -eq 0 ]
  # anfs.ownership warn: its hits warn; off: a skip row
  git -C "$r" config anfs.ownership warn
  t LAYERING_STACK="$T/stack" "$ANFS" source validate "$r" --json
  [ "$(jq -r '[.[] | select(.rule == "ownership") | .status] | unique | join(",")' <<< "$output")" = "warn" ]
  git -C "$r" config anfs.ownership off
  git -C "$r" rm -q lib/x.sh
  t LAYERING_STACK="$T/stack" "$ANFS" source validate "$r" --json
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | "\(.rule) \(.status)"' <<< "$output" | sort | tr '\n' ',')" = "layering ok,ownership skip," ] || { echo "$output"; false; }
  # a repo that declares none: one skip row; no checkout: refused
  gitrepo "$T/plain" README.md 'hi\n'
  t LAYERING_STACK="$T/stack" _ANFS_TABLE=tsv "$ANFS" source validate "$T/plain"
  [ "$status" -eq 0 ]
  [[ "$output" == *"source"*"skip"*"declares none of core's repository rules"* ]]
  mkdir -p "$T/nogit"
  t LAYERING_STACK="$T/stack" "$ANFS" source validate "$T/nogit"
  [ "$status" -ne 0 ]
  [[ "$output" == *"is no git checkout"* ]]
}

@test "anfs installation validate: each checkout's git hooks path: core's runner ok; none or missing a fail naming the fix; its own path with no runner a warn" {
  local run="$T/hooks"
  mkdir -p "$run" "$T/own"; printf '#!/bin/sh\n' > "$run/run"; chmod +x "$run/run"
  for d in ok none missing own; do gitrepo "$T/r-$d" README.md "$d\n"; done
  git -C "$T/r-ok" config core.hooksPath "$run"
  git -C "$T/r-missing" config core.hooksPath "$T/gone"
  git -C "$T/r-own" config core.hooksPath "$T/own"
  t "$ANFS" installation validate "$T/r-ok" "$T/r-none" "$T/r-missing" "$T/r-own" --json
  [ "$status" -eq 1 ] || { echo "$output"; false; }
  [ "$(jq -r '.[] | "\(.thing | sub(".*/"; "")) \(.rule) \(.status)"' <<< "$output" | tr '\n' ',')" = "r-ok hooks ok,r-none hooks fail,r-missing hooks fail,r-own hooks warn," ]
  [[ "$(jq -r '.[1].fix' <<< "$output")" == "git -C $T/r-none config core.hooksPath "*/git-hooks ]] || { echo "$output"; false; }
  [[ "$(jq -r '.[2].detail' <<< "$output")" == *"core.hooksPath $T/gone does not exist: no git hook runs there"* ]]
  [[ "$(jq -r '.[3].detail' <<< "$output")" == *"has no hook runner (run)"* ]]
  # a name that is no source, nor a directory: refused
  t "$ANFS" installation validate nope/nothing
  [ "$status" -ne 0 ]
  [[ "$output" == *"no source 'nope/nothing'"* ]]
}
