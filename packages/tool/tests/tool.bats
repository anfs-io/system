#!/usr/bin/env bats
# anfs tool (lib/anfs/tool.sh): `new` writes a tool from lib/anfs/tool/template, `validate` (its
# validate group's kind, tool: THING RULE STATUS DETAIL) holds a package's tools to the standard's
# mechanical rules. The test that keeps the template honest is
# here: a tool generated into a temp source, installed by the real ppm, its own bats file run and
# `anfs tool validate` run on it, all passing. When cli.sh changes, this fails first.
#
# The real anfs and ppm of this checkout in a temp HOME (every XDG directory inside
# it), their libraries linked from it, and this package's anfs-tool; one local source, mine (the person's own). PATH is
# links to bash 5, yq, bats and timeout, a brew that does nothing, then the system's.
# Run: bats packages/tool/tests/tool.bats </dev/null

load helper

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  local pkgs t core
  core=$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)
  pkgs="$core/packages"
  PKGS="$pkgs"
  LIB="$pkgs/../distro/lib/anfs"
  # core's directory is that checkout (no source core in the temp HOME): its shipped columns.yml
  export _ANFS_CORE_DIR="$core"
  ANFS="$pkgs/../distro/bin/anfs"
  PPM="$pkgs/../distro/bin/ppm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.local/lib" "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources" \
    "$HOME/.local/state/anfs/tools/ppm/installed" "$T/bin" "$T/tmp"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  ln -s "$pkgs/../distro/lib/ppm" "$HOME/.local/lib/ppm"
  # anfs tool is anfs/tool's anfs-tool: in the home's bin, as ppm links it, so anfs runs it
  mkdir -p "$HOME/.local/bin"
  ln -s "$BATS_TEST_DIRNAME/../home/.local/bin/anfs-tool" "$HOME/.local/bin/anfs-tool"
  for t in bash yq timeout; do
    command -v "$t" >/dev/null || continue
    ln -s "$(command -v "$t")" "$T/bin/$t"
  done
  # bats finds its own files from where it is: run, not linked (this one's bin/bats: on a test's
  # PATH, bats is its libexec's)
  if [[ -x "${BATS_ROOT:-}/bin/bats" ]]; then
    printf '#!/bin/sh\nexec "%s" "$@"\n' "$BATS_ROOT/bin/bats" > "$T/bin/bats"
    chmod +x "$T/bin/bats"
  fi
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/brew"
  chmod +x "$T/bin/brew"
  # mine, a local path, is the person's own organisation's default source (gitsrc_own_repo: the
  # machine's first that a bare name reaches)
  SRC="$T/srcs/mine"
  mkdir -p "$SRC/packages"
  mkdir -p "$HOME/.local/share/anfs/sources/mine"
  ln -s "$SRC" "$HOME/.local/share/anfs/sources/mine/anfs"
  printf 'organizations:\n  mine:\n    resolve: auto\n    priority: 1\n    sources:\n      anfs: {origin: "%s"}\n' "$SRC" > "$HOME/.config/anfs/machine.yml"
}

# A command of this clone in a clean environment: the temp HOME, every XDG directory in it
run_env() {
  env -i _ANFS_MACHINE_DEFAULT= ANFS_LIB="${ANFS_LIB:-}" HOME="$HOME" PATH="$HOME/.local/bin:$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" USER=tester \
    TMPDIR="$T/tmp" LANG=en_US.UTF-8 COLUMNS=80 TERM=dumb \
    XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" \
    ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_CORE_DIR="$_ANFS_CORE_DIR" ${ENV_EXTRA:-} "$@" </dev/null
}
anfs() { run_env "$ANFS" "$@"; }
ppm() { run_env "$PPM" "$@"; }

# The rows of `anfs tool validate` whose STATUS is <status>: "<thing> <rule>", a package's thing
# by its name (mine/demo's rows are demo's, as its tool's)
rows() { awk -F'\t' -v s="$1" '$3 == s { t = $1; sub(/.*\//, "", t); print t " " $2 }' <<< "$output"; }

@test "new: the package, every file filled in, in the source named by its directory" {
  run anfs tool new demo --source "$SRC" --description "demo: notes kept as files"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *"demo"*"created"*"$SRC/packages/demo"* ]]
  [ "${lines[1]}" = "next: ppm install mine/demo" ]
  local d="$SRC/packages/demo"
  run find "$d" -type f
  [ "${#lines[@]}" -eq 6 ]
  [ -x "$d/home/.local/bin/demo" ]
  [ -f "$d/home/.config/anfs/tools/demo/demo.env" ]
  [ -f "$d/home/.config/sh/20-tools/demo.sh" ]
  [ -f "$d/tests/demo.bats" ]
  [ -f "$d/README.md" ]
  run grep -rlF '{{' "$d"
  [ "$status" -eq 1 ]
  [ "$(yq -r '.description' "$d/package.yml")" = "demo: notes kept as files" ]
  grep -qx 'description: "demo: notes kept as files"' "$d/package.yml"
  grep -qx '#ANFS_DEMO_STALE_DAYS=30' "$d/home/.config/anfs/tools/demo/demo.env"
  grep -qx 'anfs_complete demo' "$d/home/.config/sh/20-tools/demo.sh"
  grep -q '^CLI_TOOL=demo$' "$d/home/.local/bin/demo"
  # no temp directory left beside it
  [ "$(ls -A "$SRC/packages")" = demo ]
}

@test "new: the person's own source by default; a name with a dash; --json" {
  run anfs tool new my-tool --json
  [ "$status" -eq 0 ]
  # an action's JSON Lines (units/cli/09): the item, then the result
  [ "$(yq -p json -r 'select(has("item")) | .status' <<< "$output")" = created ]
  [ "$(yq -p json -r 'select(has("result")) | .result.package' <<< "$output")" = mine/my-tool ]
  [ "$(yq -p json -r 'select(has("result")) | .result.path' <<< "$output")" = "$SRC/packages/my-tool" ]
  grep -qx '#ANFS_MY_TOOL_STALE_DAYS=30' "$SRC/packages/my-tool/home/.config/anfs/tools/my-tool/my-tool.env"
  [ "$(yq -r '.description' "$SRC/packages/my-tool/package.yml")" = "my-tool, an anfs tool" ]
}

@test "new: refuses a package that is there, a bad name, a long or quoted description, an unknown source" {
  mkdir -p "$SRC/packages/demo"
  run anfs tool new demo
  [ "$status" -eq 73 ]
  [[ "$output" == *"packages/demo is there already"* ]]
  run anfs tool new Demo
  [ "$status" -eq 64 ]
  run anfs tool new anfs-demo
  [ "$status" -eq 64 ]
  run anfs tool new other --description "$(printf 'x%.0s' {1..80})"
  [ "$status" -eq 64 ]
  run anfs tool new other --description 'say "hi"'
  [ "$status" -eq 64 ]
  run anfs tool new other --source nowhere
  [ "$status" -eq 1 ]
  [ "${lines[1]}" = "next: anfs source list" ]
  [ ! -e "$SRC/packages/other" ]
}

# The template, kept honest: generated, installed by ppm, its own tests and anfs tool validate passes
@test "a new tool installs, passes its own tests, and passes anfs tool validate" {
  [[ -x "$T/bin/bats" ]] || skip "no bats"
  run anfs tool new demo --description "demo: notes kept as files"
  [ "$status" -eq 0 ]
  run ppm install mine/demo
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$HOME/.local/bin/demo" ]
  [ -L "$HOME/.config/anfs/tools/demo/demo.env" ]
  [ -L "$HOME/.config/sh/20-tools/demo.sh" ]
  # the installed command runs
  mkdir -p "$HOME/.local/share/anfs/tools/demo/items"
  echo "The first" > "$HOME/.local/share/anfs/tools/demo/items/alpha"
  run run_env demo list
  [ "$status" -eq 0 ]
  [ "$output" = $'alpha\tok\tThe first' ]
  # its own bats file
  ENV_EXTRA="ANFS_TEST_LIB=$LIB" run run_env bats "$SRC/packages/demo/tests/demo.bats"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"1..8"* ]]
  # validate: no fail, no warn but the time
  run anfs tool validate mine/demo
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -z "$(rows fail)" ]
  run anfs tool validate demo --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[] | select(.status == "fail")] | length' <<< "$output")" = 0 ]
  [ "$(yq -p json -r '[.[] | select(.thing == "demo" and .rule == "help-levels")][0].tool' <<< "$output")" = "anfs tool" ]
  [ "$(yq -p json -r '.[0] | .thing + " " + .rule + " " + .tool' <<< "$output")" = "mine/demo package.yml ppm" ]
  local c
  for c in package.yml description tests libraries settings completion errors help-levels \
    command-help help-width unknown-command json color detail validate; do
    [ "$(yq -p json -r "[.[] | select((.thing == \"demo\" or .thing == \"mine/demo\") and .rule == \"$c\")][0].status" <<< "$output")" = ok ] ||
      { echo "demo $c is not ok"; return 1; }
  done
  # show's item comes from the list, which has no rows in its empty HOME
  for c in detail-json detail-text; do
    [ "$(yq -p json -r "[.[] | select(.thing == \"demo\" and .rule == \"$c\")][0].detail" <<< "$output")" = \
      "show: no list rows in an empty HOME" ] || { echo "demo $c is not skip"; return 1; }
  done
}

@test "validate: detail: a show with no --detail, or one answering with anfs_result, fails" {
  run anfs tool new demo
  local b="$SRC/packages/demo/home/.local/bin/demo"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tdetail\tok\tdeclared: show'* ]]
  sed -i.bak -e '/^  --detail "item:Name status description path"$/d' \
    -e 's/^  --example "demo show <item>" \\$/  --example "demo show <item>"/' \
    -e 's/^  anfs_detail$/  anfs_result item "$item"/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/demo"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tdetail\tfail\tno --detail: show; anfs_result in a cmd_*show*: .local/bin/demo:'* ]]
}

@test "validate: kinds: a declared kind needs its manifest, a list and a show; none owned is a skip" {
  run anfs tool new demo
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tkinds\tskip\towns no kind'* ]]
  yq -i '.meta.kinds = [{"name": "demos", "noun": "demo"}]' "$SRC/packages/demo/package.yml"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tkinds\tok\tdemos (list, show)'* ]]
  # a second kind: its own <noun> list and show, which demo has not
  yq -i '.meta.kinds += [{"name": "gadgets", "noun": "gadget", "manifest": "gadget.md"}, {"name": "logs", "class": "record", "noun": "log"}]' \
    "$SRC/packages/demo/package.yml"
  run anfs tool validate "$SRC/packages/demo"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tkinds\tfail\tgadgets: no list (gadget list), logs: no list (log list)'* ]]
  # another tool's kind is not demo's
  yq -i '.meta.kinds = [{"name": "demos", "noun": "demo"}, {"name": "others", "tool": "other", "manifest": "-"}]' \
    "$SRC/packages/demo/package.yml"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tkinds\tok\tdemos (list, show)'* ]]
  yq -i '.meta.kinds = [{"name": "demos", "noun": "demo", "manifest": "demo.md"}]' "$SRC/packages/demo/package.yml"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tkinds\twarn\tdemos: demo.md is not YAML'* ]]
}

@test "new --records: install and remove with --by on record.sh; its tests and anfs tool validate passes" {
  [[ -x "$T/bin/bats" ]] || skip "no bats"
  run anfs tool new rec --records
  [ "$status" -eq 0 ]
  local d="$SRC/packages/rec"
  grep -q 'record.sh' "$d/home/.local/bin/rec"
  grep -q '^cmd_install()' "$d/home/.local/bin/rec"
  run grep -rlF '{{' "$d"
  [ "$status" -eq 1 ]
  # without it: none of that
  run anfs tool new plain
  not grep -q 'record.sh\|cmd_install\|--by' "$SRC/packages/plain/home/.local/bin/plain"
  not grep -q '@test "install' "$SRC/packages/plain/tests/plain.bats"
  ENV_EXTRA="ANFS_TEST_LIB=$LIB" run run_env bats "$d/tests/rec.bats"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"1..14"* ]]
  run anfs tool validate "$d"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *$'rec\tclaims\tok\t--by on install remove'* ]]
  [[ "$output" == *$'rec\tstack-blind\tok'* ]]
}

@test "validate: columns: a list's headers are words of columns.yml; a first column that names no row, a word it lacks, SOURCE beside a kind fail" {
  run anfs tool new cols
  local b="$SRC/packages/cols/home/.local/bin/cols"
  run anfs tool validate "$SRC/packages/cols"
  [[ "$output" == *$'cols\tcolumns\tok\tevery list\'s headers are words of columns.yml'* ]]
  sed -i.bak 's/--table "ITEM:item STATUS:status DESCRIPTION:description :path"/--table "NAME:item STATUS:status BLURB:description :path"/' "$b"
  run anfs tool validate "$SRC/packages/cols"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'cols\tcolumns\tfail\t'*'NAME STATUS BLURB: NAME names no kind or row; BLURB is no word of columns.yml'* ]]
  sed -i.bak 's/--table "NAME:item STATUS:status BLURB:description :path"/--table "PACKAGE:item STATUS:status SOURCE:description :path"/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/cols"
  [[ "$output" == *$'cols\tcolumns\tfail\t'*'PACKAGE STATUS SOURCE: a SOURCE column (the first is <org>/<name>)'* ]]
}

@test "validate: quire: a list of Quire's records declares only what it computes; a column Quire has, or a summary's name it computes none of, fails (trinket)" {
  run anfs tool new qq
  local b="$SRC/packages/qq/home/.local/bin/qq" q="$SRC/packages/quire/home/.local/bin"
  run anfs tool validate "$SRC/packages/qq" -a
  [[ "$output" == *$'qq\tquire\tskip\tlists no Quire records (no cli_cmd --quire)'* ]]
  # the checkout's quire, beside the tool: core's fake, its made-up type gadget (its summary's
  # wear is the tool's to compute)
  mkdir -p "$q"
  cp "$BATS_TEST_DIRNAME/../../core/tests/fixtures/quire/quire" "$BATS_TEST_DIRNAME/../../core/tests/fixtures/quire/gadget.json" "$q/"
  sed -i.bak 's/--table "ITEM:item STATUS:status DESCRIPTION:description :path"$/--quire gadget --table "WEAR:wear :colour"/' "$b"
  run anfs tool validate "$SRC/packages/qq" -a
  [[ "$output" == *$'qq\tquire\tfail\tlist (gadget): Quire has colour: drop it from the --table'* ]]
  sed -i.bak 's/--quire gadget --table "WEAR:wear :colour"/--quire gadget --table ":url"/' "$b"
  run anfs tool validate "$SRC/packages/qq" -a
  [[ "$output" == *$'qq\tquire\tfail\tlist (gadget): its summary\'s wear: the tool computes none'* ]]
  sed -i.bak 's/--quire gadget --table ":url"/--quire gadget --table "WEAR:wear :url"/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/qq" -a
  [[ "$output" == *$'qq\tquire\tok\tQuire\'s columns: list (gadget)'* ]]
}

@test "validate: claims: a tool on record.sh without --by fails; matching a caller's prefix fails" {
  run anfs tool new rec --records
  local b="$SRC/packages/rec/home/.local/bin/rec"
  # --by gone from remove, and a stack: claim read for meaning
  sed -i.bak -e 's/^  --opt "--by CLAIM: Whose claim to drop.*$/  \\/' \
    -e 's/^cmd_remove() {$/cmd_remove() {\n  case "${CLI_OPT[by]:-}" in stack:*) : ;; esac/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/rec"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'rec\tclaims\tfail\trecords who asked (by:, record.sh); no --by on: remove'* ]]
  [[ "$output" == *$'rec\tstack-blind\tfail\tmatches a caller\'s claim: .local/bin/rec:'* ]]
}

@test "new --commit: the package committed in its source, and only it; without: where to commit it" {
  export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
  git config --global user.name Test && git config --global user.email t@example.com
  git -C "$SRC" init -q -b main && echo x > "$SRC/README" && git -C "$SRC" add README &&
    git -C "$SRC" commit -q -m seed
  echo y > "$SRC/other"
  ENV_EXTRA="GIT_CONFIG_GLOBAL=$T/gitconfig GIT_CONFIG_NOSYSTEM=1" run anfs tool new demo --commit
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"committed $(git -C "$SRC" rev-parse --short HEAD) in $SRC"* ]]
  [ "$(git -C "$SRC" log -1 --format=%s)" = "anfs tool create demo" ]   # the command by its verb (new is its short form)
  [ "$(git -C "$SRC" show --name-only --format= HEAD | sed 's|/.*||' | sort -u)" = packages ]
  [ "$(git -C "$SRC" status --porcelain)" = "?? other" ]
  ENV_EXTRA="GIT_CONFIG_GLOBAL=$T/gitconfig GIT_CONFIG_NOSYSTEM=1" run anfs tool new two
  [ "$status" -eq 0 ]
  [[ "$output" == *"next: commit it in $SRC (--commit does it)"* ]]
  [ "$(git -C "$SRC" rev-list --count HEAD)" -eq 2 ]
  ENV_EXTRA="GIT_CONFIG_GLOBAL=$T/gitconfig GIT_CONFIG_NOSYSTEM=1 ANFS_COMMIT=auto" run anfs tool new three
  [ "$(git -C "$SRC" log -1 --format=%s)" = "anfs tool create three" ]
}

@test "validate: commit: anfs_wrote without --writes-source fails; declared is ok; a commit-it hint warns; none skips" {
  run anfs tool new wr
  local b="$SRC/packages/wr/home/.local/bin/wr"
  run anfs tool validate "$SRC/packages/wr"
  [[ "$output" == *$'wr\tcommit\tskip\twrites into no source'* ]]
  # the hint, and nothing recorded: a source written undeclared
  sed -i.bak 's/^cli_dispatch "\$@"$/_said() { anfs_next "commit it in the source"; }\ncli_dispatch "$@"/' "$b"
  run anfs tool validate "$SRC/packages/wr"
  [[ "$output" == *$'wr\tcommit\twarn\tsays to commit what it wrote (.local/bin/wr:'* ]]
  # recorded, not declared
  sed -i.bak 's/^_said() {.*$/_said() { anfs_wrote "$HOME\/x"; }/' "$b"
  run anfs tool validate "$SRC/packages/wr"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'wr\tcommit\tfail\trecords what it writes (anfs_wrote), and no command declares --writes-source'* ]]
  # declared
  sed -i.bak 's/^\(cli_cmd show .*\) \\$/\1 --writes-source \\/' "$b"
  grep -q 'writes-source' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/wr"
  [[ "$output" == *$'wr\tcommit\tok\t--commit on show'* ]]
}

@test "validate: claims: a tool on record.sh only for its lock records nobody's claim: skip, not fail" {
  run anfs tool new locker
  local b="$SRC/packages/locker/home/.local/bin/locker"
  # a stack tool's shape: record.sh sourced, the run lock taken, no by: and no --by
  sed -i.bak 's/^cli_dispatch "\$@"$/source "$_ANFS_LIB_DIR\/record.sh"\n_lock() { anfs_record_lock "$HOME\/run.lock" \&\& anfs_record_unlock "$HOME\/run.lock"; }\ncli_dispatch "$@"/' "$b"
  rm -f "$b.bak"
  grep -q 'record.sh' "$b"
  run anfs tool validate "$SRC/packages/locker"
  echo "$output"
  [[ "$output" == *$'locker\tclaims\tskip\trecords nobody\'s claim (no by:, no --by)'* ]]
}

@test "validate: each rule fails what breaks it; exit 1" {
  run anfs tool new demo
  local d="$SRC/packages/demo" b="$SRC/packages/demo/home/.local/bin/demo"
  # an unquoted description (a SHOULD: warn); a setting not documented; an Error: line; an unknown
  # command that prints more than 3 lines; no completion; a ppm install without --by
  sed -i.bak 's/^description: "\(.*\)"$/description: \1/' "$d/package.yml"
  sed -i.bak '/^#ANFS_DEMO_STALE_DAYS=/d' "$d/home/.config/anfs/tools/demo/demo.env"
  sed -i.bak 's/^anfs_complete demo$//' "$d/home/.config/sh/20-tools/demo.sh"
  sed -i.bak 's/^cli_dispatch "\$@"$/case "${1:-}" in zz*) echo "Error: no"; seq 5; exit 64 ;; esac\ncli_dispatch "$@"/' "$b"
  printf '_fetch() {\n  ppm install -y anfs/jq || anfs_die "ppm install anfs/jq failed"\n}\n' >> "$b"
  rm -f "$d"/*.bak "$d"/home/.config/anfs/tools/*/*.bak "$d"/home/.config/sh/20-tools/*.bak "$b.bak"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  run rows fail
  [ "$output" = "$(printf '%s\n' "demo settings" "demo completion" "demo errors" "demo calls" \
    "demo unknown-command")" ]
  run anfs tool validate "$d"
  run rows warn
  [[ "$output" == *"demo description"* ]]
  [[ "$(anfs tool validate "$d")" == *$'demo\tcalls\tfail\tinstalls or removes through another tool without --by: .local/bin/demo:'* ]]
}

@test "validate: description one string under 80 (MUST); an Internal setting is accounted for" {
  run anfs tool new demo
  local d="$SRC/packages/demo"
  printf 'version: 0.1.0\ndescription: [a, b]\n' > "$d/package.yml"
  # read with a default, listed under the Internal heading: not a setting, no row against it
  printf 'h="${DEMO_HOOK:-}"\n' >> "$d/home/.local/bin/demo"
  printf '# DEMO_HOOK: a test hook\n' >> "$d/home/.config/anfs/tools/demo/demo.env"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tdescription\tfail\tnot one line of text (!!seq)'* ]]
  [[ "$output" == *$'demo\tsettings\tok\t1 in demo.env'* ]]
  # a stale Internal line is caught like a stale setting
  sed -i.bak '/DEMO_HOOK:-/d' "$d/home/.local/bin/demo"
  run anfs tool validate "$d"
  [[ "$output" == *$'demo\tsettings\tfail\tnot read: DEMO_HOOK'* ]]
}

@test "validate: anfs.min: above the anfs it is developed against warns; at or below is ok; none, no row" {
  local have
  have=$(sed -n 's/^version: *//p' "$_ANFS_CORE_DIR/releases/anfs/release.yml")
  mkdir -p "$SRC/packages/needs/tests"
  touch "$SRC/packages/needs/tests/needs.bats"
  printf 'version: 0.1.0\ndescription: "needs: a package"\nmeta: {anfs: {min: 999.0.0}}\n' > "$SRC/packages/needs/package.yml"
  run anfs tool validate mine/needs
  [[ "$output" == *$'needs\tanfs.min\twarn\tmin 999.0.0 is above anfs '"$have"* ]]
  printf 'version: 0.1.0\ndescription: "needs: a package"\nmeta: {anfs: {min: %s}}\n' "$have" > "$SRC/packages/needs/package.yml"
  run anfs tool validate mine/needs
  [[ "$output" == *$'needs\tanfs.min\tok\tmin '"$have, at or below anfs $have"* ]]
  printf 'version: 0.1.0\ndescription: "needs: a package"\n' > "$SRC/packages/needs/package.yml"
  run anfs tool validate mine/needs
  [[ "$output" != *"anfs.min"* ]]
}

@test "validate: a package not there; a bin that is not a cli.sh tool is not run" {
  run anfs tool validate nope
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "anfs tool: package 'nope' not found" ]
  mkdir -p "$SRC/packages/raw/home/.local/bin" "$SRC/packages/raw/tests"
  printf 'version: 0.1.0\ndescription: "raw: a plain script"\n' > "$SRC/packages/raw/package.yml"
  touch "$SRC/packages/raw/tests/raw.bats"
  printf '#!/bin/sh\ntouch "%s/ran"\n' "$T" > "$SRC/packages/raw/home/.local/bin/raw"
  chmod +x "$SRC/packages/raw/home/.local/bin/raw"
  run anfs tool validate mine/raw
  [ "$status" -eq 1 ]
  [[ "$output" == *$'raw\tlibraries\tfail\tno bash.sh paths.sh log.sh cli.sh cli_cmd cli_dispatch'* ]]
  [[ "$output" != *"help-levels"* ]]
  [ ! -e "$T/ran" ]
  # named in meta.scripts: a script, not a tool; not checked as one
  printf 'version: 0.1.0\ndescription: "raw: a plain script"\nmeta:\n  scripts: [raw]\n' \
    > "$SRC/packages/raw/package.yml"
  run anfs tool validate mine/raw
  [ "$status" -eq 0 ]
  [[ "$output" == *$'raw\ttool\tskip\ta script, not a tool (package.yml meta.scripts)'* ]]
  [[ "$output" != *"libraries"* ]]
  [ ! -e "$T/ran" ]
}

@test "anfs tool: in the help, and the template's tool help fits the levels" {
  run anfs tool
  [ "$status" -eq 0 ]
  [[ "$output" == *"new"*"validate"* ]]
  run anfs tool validate -h
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 25 ))
}

@test "validate: json: a command that previews (-n), run -n --json, prints JSON only (units/cli/09)" {
  run anfs tool new demo
  local b="$SRC/packages/demo/home/.local/bin/demo"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tjson\tok\tvalid: list, config list'* ]]
  # a prune that previews: text under --json fails; through the helpers it passes
  sed -i.bak 's/^anfs_config_declare$/cli_cmd prune "Delete stale items" --changes --opt "-n --dry-run: Say what would go"\ncmd_prune() { echo "would delete alpha"; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/demo"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tjson\tfail\tnot JSON: prune -n'* ]]
  sed -i.bak 's/^cmd_prune() { echo "would delete alpha"; }$/cmd_prune() { anfs_item alpha "would delete"; }/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/demo"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *$'demo\tjson\tok\tvalid: list, config list; JSON only: prune -n'* ]]
}

@test "validate: dry-run: a command declared --changes without -n fails; named as a change, undeclared, warns" {
  run anfs tool new demo
  local b="$SRC/packages/demo/home/.local/bin/demo"
  run anfs tool validate "$SRC/packages/demo"
  # every tool's config set and unset are --changes with -n (config.sh)
  [[ "$output" == *$'demo\tdry-run\tok\t-n on config update, config remove'* ]]
  # declared --changes, no -n: the rule's fail
  sed -i.bak 's/^anfs_config_declare$/cli_cmd prune "Delete stale items" --changes\ncmd_prune() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/demo"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tdry-run\tfail\tchanges the machine (--changes), no -n, --dry-run on: prune'* ]]
  # with -n it passes
  sed -i.bak 's/^cli_cmd prune "Delete stale items" --changes$/cli_cmd prune "Delete stale items" --changes --opt "-n --dry-run: Say what would go"/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tdry-run\tok\t-n on prune, config update, config remove'* ]]
  # a command named as a change that declares neither --changes nor --grant read: warn
  sed -i.bak 's/^anfs_config_declare$/cli_cmd apply "Apply the items"\ncmd_apply() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$SRC/packages/demo"
  [[ "$output" == *$'demo\tdry-run\twarn\tnamed as a change, not declared --changes (nor --grant read): apply'* ]]
  # cli.sh names them: __changes
  [ "$(run_env "$b" __changes | tr '\0' ' ')" = "prune config update config remove " ]
}

@test "validate: grammar: the template is [noun] verb; a noun alone, a short form's name, --alias, --grant read, a -n verb without --changes, CLI_NOUN fail" {
  run anfs tool new gram
  local d="$SRC/packages/gram" b="$SRC/packages/gram/home/.local/bin/gram"
  run anfs tool validate "$d"
  [[ "$output" == *$'gram\tgrammar\tok\t[noun] verb, from lib/anfs/verbs'* ]]
  sed -i.bak 's/^anfs_config_declare$/cli_cmd items "The items"\ncmd_items() { :; }\ncli_cmd new "A new item"\ncmd_new() { :; }\ncli_cmd count "How many" --alias n --grant read\ncmd_count() { :; }\ncli_cmd prune "Stale items go"\ncmd_prune() { :; }\ncli_cmd "status install" "A verb first"\ncmd_status_install() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'gram\tgrammar\tfail\tno verb last: items; named by a short form (declare the verb): new (create); a verb before its noun: status install; --alias (the verb\'s short form, or none): count (n); --grant (the verb\'s): count; its verb takes -n, not --changes: prune'* ]]
  # a package with kinds declares its first kind's noun; a noun no kind names fails
  yq -i '.meta.kinds = [{"name": "grams", "noun": "gram", "type": "entries"}]' "$d/package.yml"
  sed -i.bak 's/^anfs_config_declare$/cli_group widget "Widgets"\ncli_cmd "widget list" "Widgets"\ncmd_widget_list() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$d"
  [[ "$output" == *"a noun no kind of its package names: widget list (widget); "* ]]
  [[ "$output" == *"; no CLI_NOUN (its first kind's noun: gram)"* ]]
  sed -i.bak 's/^CLI_TOOL=gram$/CLI_TOOL=gram CLI_NOUN=gadget/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$d"
  [[ "$output" == *"CLI_NOUN gadget is not its first kind's noun (gram)"* ]]
}

@test "validate: grammar: one noun (Q28), the git family outside; an event's verb a verb's past tense" {
  run anfs tool new deep
  local d="$SRC/packages/deep" b="$SRC/packages/deep/home/.local/bin/deep"
  yq -i '.meta.kinds = [{"name": "deeps", "noun": "deep", "type": "entries"}, {"name": "widgets", "noun": "widget", "type": "entries"}]' "$d/package.yml"
  sed -i.bak 's/^CLI_TOOL=deep$/CLI_TOOL=deep CLI_NOUN=deep/; s/^anfs_config_declare$/cli_group widget "Widgets"\ncli_cmd "widget deep list" "Two deep"\ncmd_widget_deep_list() { :; }\ncli_cmd "widget create" "A widget"\ncmd_widget_create() { anfs_event_log widget.created w; anfs_event_log --machine "widget.made" w; anfs_event_log "$t" w; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$d"
  [[ "$output" == *"two nouns deep (one noun, its parent an argument or a flag): widget deep list"* ]] || { echo "$output"; false; }
  [[ "$output" == *"an event whose verb is no verb's past tense (lib/anfs/verbs): widget.made (deep)"* ]]
  [[ "$output" != *"widget.created"* && "$output" != *"git history list"* ]]
}

@test "validate: grammar: a --passthrough command is outside it; a state kind is named, listed and shown, with no validate of its own" {
  run anfs tool new gram
  local d="$SRC/packages/gram" b="$SRC/packages/gram/home/.local/bin/gram"
  # a door's forward or a wrapped CLI: named for what it hands its words to, a verb or none
  sed -i.bak 's/^anfs_config_declare$/cli_cmd release "Forwarded" --passthrough\ncmd_release() { :; }\ncli_cmd nats "A wrapped CLI" --passthrough\ncmd_nats() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate "$d"
  [[ "$output" == *$'gram\tgrammar\tok\t[noun] verb, from lib/anfs/verbs (wrapping: release, nats)'* ]] || { echo "$output"; false; }
  # a state kind (a machine's working data, anfs-gptfs Q8): its noun is declared; list and show,
  # no validate <noun> (the validate group's kinds have rules of their own)
  yq -i '.meta.kinds = [{"name": "grams", "noun": "gram"}, {"name": "widgets", "class": "state", "noun": "widget"}]' "$d/package.yml"
  sed -i.bak 's/^CLI_TOOL=gram$/CLI_TOOL=gram CLI_NOUN=gram/; s/^anfs_config_declare$/cli_group widget "Widgets"\ncli_cmd "widget list" "Widgets" --table "WIDGET:widget"\ncmd_widget_list() { anfs_table; }\ncli_cmd "widget show" "A widget" --arg widget --detail "widget"\ncmd_widget_show() { anfs_field widget "$1"; anfs_detail; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate -a "$d"
  [[ "$output" != *"widget list (widget)"* ]] || { echo "$output"; false; }
  [[ "$output" != *"no validate widget"* ]] || { echo "$output"; false; }
  [[ "$output" == *$'gram\tkinds\t'*'widgets (widget list, widget show)'* ]] || { echo "$output"; false; }
  # a tool whose first kind is state has no implicit noun (anfs: its commands name theirs)
  sed -i.bak 's/^CLI_TOOL=gram CLI_NOUN=gram$/CLI_TOOL=gram/' "$b"
  yq -i '.meta.kinds[0] = {"name": "things", "class": "state", "noun": "thing"}' "$d/package.yml"
  rm -f "$b.bak"
  run anfs tool validate -a "$d"
  [[ "$output" != *"no CLI_NOUN"* ]] || { echo "$output"; false; }
}

@test "validate: host: lists the commands a job's sandbox refuses, as declared (--host, --bus); none is a skip (anfs-dvzsb)" {
  run anfs tool new demo
  local b="$SRC/packages/demo/home/.local/bin/demo"
  run anfs tool validate -a "$SRC/packages/demo"
  [[ "$output" == *$'demo\thost\tskip\tchanges nothing of the host\'s (no --host or --bus)'* ]] || { echo "$output"; return 1; }
  sed -i.bak 's/^anfs_config_declare$/cli_cmd apply "Apply the items to the host" --changes --host --opt "-n --dry-run: The plan"\ncmd_apply() { :; }\ncli_cmd publish "Publish the items on the bus" --bus\ncmd_publish() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate -a "$SRC/packages/demo"
  [[ "$output" == *$'demo\thost\tok\trefused in a job\'s sandbox: --host: apply; --bus: publish'* ]] || { echo "$output"; return 1; }
  [ "$(run_env "$b" __hosts | tr '\0' ' ')" = $'apply\thost publish\tbus ' ]
}

@test "validate: cd and arg-kind: a new tool's are ok; a cd without its path, a path without its cd, a builtin cd, an object's argument that does not complete fail (anfs-glxb9)" {
  run anfs tool new demo
  local d="$SRC/packages/demo" b="$SRC/packages/demo/home/.local/bin/demo"
  run anfs tool validate -a "$d"
  [[ "$output" == *$'demo\tcd\tskip\tnames no place (no path, no cd)'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *$'demo\targ-kind\tskip\tno argument names one of its kinds, an id or a ref'* ]] || { echo "$output"; return 1; }
  # a cd with no path, a path (not --file) with no cd, an argument of a path that does not complete
  sed -i.bak 's/^anfs_config_declare$/cli_cmd "item cd" "Go to an item" --arg "[item]"\ncli_group place "Places"\ncli_cmd "place path" "A place" --arg "spot" --result text\ncmd_place_path() { :; }\nanfs_config_declare/' "$b"
  mkdir -p "$d/home/.config/sh/20-tools"
  printf 'demo() { builtin cd "$(command demo path)"; }\n' > "$d/home/.config/sh/20-tools/demo.sh"
  rm -f "$b.bak"
  run anfs tool validate -a "$d"
  [[ "$output" == *$'demo\tcd\tfail\ta cd with no path or show: item cd; a path with no cd (a file\'s: --file): place path; builtin cd in sh/20-tools (core\'s _anfs_cd does it): demo.sh; an argument that does not complete: place path SPOT'* ]] || { echo "$output"; return 1; }
  # --file: a path to a file needs no cd
  sed -i.bak 's/cli_cmd "place path" "A place" --arg "spot" --result text/cli_cmd "place path" "A place" --result text --file/; s/cli_cmd "item cd" "Go to an item" --arg "\[item\]"/cli_cmd "item path" "An item" --arg "[item]" --result text\ncmd_path() { :; }\ncli_cmd "item cd" "Go to an item" --arg "[item]"/' "$b"
  rm -f "$b.bak" "$d/home/.config/sh/20-tools/demo.sh"
  run anfs tool validate -a "$d"
  [[ "$output" == *$'demo\tcd\tok\t1 cd, each with its path: item cd'* ]] || { echo "$output"; return 1; }
  # an id that nothing completes; then completed
  sed -i.bak 's/^anfs_config_declare$/cli_cmd "item update" "Change an item" --arg "id"\ncmd_update() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate -a "$d"
  [[ "$output" == *$'demo\targ-kind\tfail\tan object\'s argument that does not complete (complete_<word>): item update ID'* ]] || { echo "$output"; return 1; }
  sed -i.bak 's/^anfs_config_declare$/complete_id() { :; }\nanfs_config_declare/' "$b"
  rm -f "$b.bak"
  run anfs tool validate -a "$d"
  [[ "$output" == *$'demo\targ-kind\tok\t1 object arguments, each completes'* ]] || { echo "$output"; return 1; }
}

@test "validate: dry-run: new --records gives install and remove --changes and -n" {
  run anfs tool new rec --records
  run anfs tool validate "$SRC/packages/rec"
  [[ "$output" == *$'rec\tdry-run\tok\t-n on install, remove, config update and 1 more'* ]]
}

@test "validate: skill: a tool names its skill (meta.skill, a source's) or why it needs none (meta.no_skill); neither fails (anfs-fk39q)" {
  run anfs tool new demo
  local d="$SRC/packages/demo"
  # the template says why, until its skill is written
  run anfs tool validate "$d"
  [[ "$output" == *$'\tskill\tok\tnone: new: its --help is enough until it has a skill'* ]] || { echo "$output"; return 1; }
  mkdir -p "$SRC/skills/demo-notes"
  printf -- '---\nname: demo-notes\ndescription: Notes kept with demo. Use when writing notes.\n---\n# demo-notes\n' > "$SRC/skills/demo-notes/SKILL.md"
  yq -i 'del(.meta.no_skill) | .meta.skill = "demo-notes"' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *$'\tskill\tok\tmine/demo-notes'* ]] || { echo "$output"; return 1; }
  yq -i '.meta.skill = "nosuch"' "$d/package.yml"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'\tskill\tfail\tmeta.skill: nosuch: '* ]]
  yq -i '.meta.skill = "demo-notes" | .meta.no_skill = "both"' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *$'\tskill\tfail\tmeta.skill and meta.no_skill both'* ]]
  yq -i 'del(.meta.skill) | .meta.no_skill = ""' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *$'\tskill\tfail\tmeta.no_skill is empty'* ]]
  yq -i 'del(.meta.no_skill)' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *$'\tskill\tfail\tno skill named: meta.skill: <its skill>'* ]]
  # one row, the package's
  run anfs tool validate "$d" --json
  [ "$(yq -p json -r '[.[] | select(.rule == "skill")] | length' <<< "$output")" = 1 ]
}

@test "validate: onboard: a question that names a tool, or an id in its prompt, fails" {
  run anfs tool new demo
  local d="$SRC/packages/demo"
  cat >> "$d/package.yml" <<'YML'
onboard:
  steps:
    - name: pick
      questions:
        - name: thing
          prompt: Which thing should we keep?
          help: It is where your notes go.
YML
  run anfs tool validate "$d"
  [[ "$output" == *$'demo\tonboard\tok\t1 question, each with a prompt and a help; no tool names or ids; choices named'* ]]
  sed -i.bak 's/It is where your notes go./ppm installs it for you./' "$d/package.yml"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tonboard\tfail\ta question a newcomer cannot read (a tool\'s name or an id): thing: names ppm'* ]]
  sed -i.bak -e 's/ppm installs it for you./Why./' -e 's/Which thing should we keep?/Keep stack\/notes?/' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *"thing: an id in its prompt"* ]]
  # the tool's own name counts too
  sed -i.bak 's/Keep stack\/notes?/Should demo keep them?/' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *"thing: names demo"* ]]
}

@test "validate: onboard: a product's name is not a tool's; a command as written or in backticks is" {
  run anfs tool new vault
  local d="$SRC/packages/vault"
  cat >> "$d/package.yml" <<'YML'
onboard:
  steps:
    - name: pick
      questions:
        - name: email
          prompt: What email do you sign in to Vault with?
          help: Your Vault password is never asked for here.
YML
  # "Vault", as written, is the product: the command vault is lowercase
  run anfs tool validate "$d"
  [[ "$output" == *$'vault\tonboard\tok\t1 question'* ]] || { echo "$output"; return 1; }
  # the command in backticks, any case, names the tool
  sed -i.bak 's/Your Vault password is never asked for here./Run `Vault login` later./' "$d/package.yml"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *"email: names vault"* ]]
  # a core tool's name, lowercase in prose, still counts
  sed -i.bak 's/Run `Vault login` later./wsm keeps it./' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *"email: names wsm"* ]]
  # in backticks too
  sed -i.bak 's/wsm keeps it./It is kept by `ppm`./' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *"email: names ppm"* ]]
  # an id is still refused
  sed -i.bak -e 's/It is kept by `ppm`./Why./' -e 's/What email do you sign in to Vault with?/Sign in to user\/vault?/' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *"email: an id in its prompt"* ]]
}

@test "validate: onboard: a word that is a package's title is a product's name, even lowercase" {
  run anfs tool new vault
  local d="$SRC/packages/vault"
  printf 'title: vault\n' >> "$d/package.yml"
  cat >> "$d/package.yml" <<'YML'
onboard:
  steps:
    - name: pick
      questions:
        - name: email
          prompt: What email do you sign in to vault with?
          help: It stays on this computer.
YML
  run anfs tool validate "$d"
  [[ "$output" == *$'vault\tonboard\tok\t1 question'* ]] || { echo "$output"; return 1; }
  # in backticks it is the command
  sed -i.bak 's/sign in to vault with/sign in to `vault` with/' "$d/package.yml"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *"email: names vault"* ]]
}

@test "validate: onboard: a choice labelled with an id fails; a prompt or a help missing fails (ppm show's questions)" {
  run anfs tool new demo
  local d="$SRC/packages/demo"
  cat >> "$d/package.yml" <<'YML'
onboard:
  steps:
    - name: pick
      questions:
        - name: where
          prompt: Where should the notes go?
          help: Somewhere you back up.
          choices: [{label: Your laptop, value: local}, "stack/notes: the shared one"]
YML
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tonboard\tfail\ta choice labelled with an id, not a name a person knows: where: stack/notes'* ]] || { echo "$output"; return 1; }
  sed -i.bak 's|"stack/notes: the shared one"|{label: The shared one, value: stack/notes}|' "$d/package.yml"
  run anfs tool validate "$d"
  [[ "$output" == *$'demo\tonboard\tok\t1 question'* ]] || { echo "$output"; return 1; }
  sed -i.bak '/help: Somewhere you back up./d' "$d/package.yml"
  run anfs tool validate "$d"
  [ "$status" -eq 1 ]
  [[ "$output" == *$'demo\tonboard\tfail\ta question without a prompt or a help (why it is asked): where'* ]]
}
