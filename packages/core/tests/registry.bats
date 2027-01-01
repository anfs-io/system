#!/usr/bin/env bats
# lib/anfs/cli.sh: a command declared once. Its usage line, its help, the check of what was typed
# and what tab completion offers all come from the declaration.
# Run: bats packages/core/tests/

load not
load kinds

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export ANFS_LOG=off
  unset CLI_EX_USAGE ANFS_JSON
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=demo CLI_VERSION=1.2.3

show() { local k; printf 'args:'; printf ' <%s>' "\$@"; echo; for k in \$(printf '%s\n' "\${!CLI_OPT[@]}" | sort); do printf '%s=%s\n' "\$k" "\${CLI_OPT[\$k]//\$'\n'/,}"; done; }

cli_cmd list "List the things" --alias ls --opt "-a --all: Hidden ones too" --arg "[filter]"
cmd_list() { show "\$@"; }
cli_cmd remove "Remove things

And what belongs to them, which only its own help says" --alias rm --opt "-y --yes: Do not ask" --opt "-f --force: Even if used" --arg "thing..."
cmd_remove() { show "\$@"; }
cli_cmd up "Start a thing" --opt "--share PATH...: Share a directory" --opt "-p PORT: Publish a port" --opt "--fresh: From scratch" --arg "thing" --arg "[snapshot]"
cmd_up() { show "\$@"; }
cli_cmd ps "What is running" --passthrough --opt "-q --quiet: Names only" --arg "[thing...]"
cmd_ps() { show "\$@"; }
cli_cmd run "Run a command in a thing" --arg "thing" --arg "[word...]"
cmd_run() { show "\$@"; }
cli_group link "Things linked to places"
cli_cmd "link add" "Link a directory" --opt "--to SPEC: Where" --opt "--as NAME: Its name" --arg "[dir]"
cmd_link_add() { show "\$@"; }
cli_cmd "link remove" "Unlink" --alias rm --arg "[dir]"
cmd_link_remove() { show "\$@"; }
cli_cmd "link list" "The links" --alias ls
cmd_link_list() { echo links; }
cli_group note "Notes" --default add
cli_cmd "note add" "Add a note" --opt "--text TEXT: What it says" --opt "-q --quiet: Say nothing"
cmd_note_add() { show "\$@"; }
cli_cmd "note list" "The notes"
cmd_note_list() { echo notes; }
cmd_hidden() { echo "plumbing: \$*"; }
cli_standard

complete_thing() { printf 'alpha\tthe first\nbeta\n'; }
complete_spec() { echo "src/ws"; }
complete_word() { printf 'of:%s\n' "\${CLI_COMPLETE_ARGS[*]}"; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

# --- running --------------------------------------------------------------------------------

@test "positional arguments arrive as arguments, options in CLI_OPT by long name" {
  run "$TOOL" remove -y one two
  [ "${lines[0]}" = "args: <one> <two>" ]
  [ "${lines[1]}" = "yes=true" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "options may come anywhere after the command, short or long, and run together" {
  run "$TOOL" remove one --force two -y
  [ "${lines[0]}" = "args: <one> <two>" ]
  [ "${lines[1]}" = "force=true" ]
  [ "${lines[2]}" = "yes=true" ]
  run "$TOOL" remove -yf one
  [ "${lines[1]}" = "force=true" ]
  [ "${lines[2]}" = "yes=true" ]
}

@test "an option with a value: separate, with =, attached to a short one; a repeating one twice" {
  run "$TOOL" up --share /a t
  [ "${lines[1]}" = "share=/a" ]
  run "$TOOL" up --share=/a=b t
  [ "${lines[1]}" = "share=/a=b" ]
  run "$TOOL" up -p8080 t
  [ "${lines[1]}" = "p=8080" ]
  run "$TOOL" up -p 80 --share /a --share "/b c" t snap
  [ "${lines[0]}" = "args: <t> <snap>" ]
  [ "${lines[1]}" = "p=80" ]
  [ "${lines[2]}" = "share=/a,/b c" ]
  run "$TOOL" up --share=/a t --share /b
  [ "${lines[1]}" = "share=/a,/b" ]
}

@test "after -- everything is an argument; a lone - is one too" {
  run "$TOOL" run thing -- --not-an-option -x
  [ "${lines[0]}" = "args: <thing> <--not-an-option> <-x>" ]
  run "$TOOL" run thing -
  [ "${lines[0]}" = "args: <thing> <->" ]
}

@test "a group's default sub-command takes options with no sub-command; alone or -h it is the group" {
  run "$TOOL" note --text hi -q
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args: <>" ]
  [ "${lines[1]}" = "quiet=true" ]
  [ "${lines[2]}" = "text=hi" ]
  run "$TOOL" note list
  [ "$output" = notes ]
  run "$TOOL" note
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: demo note <COMMAND>"* ]]
  [[ "$output" == *"Flags with no command go to note add."* ]]
  run "$TOOL" note -h
  [[ "$output" == *"Usage: demo note <COMMAND>"* ]]
  run "$TOOL" note --bogus
  [ "$status" -eq 64 ]
  [[ "$output" == *"usage: demo note add"* ]]
  run "$TOOL" __complete note -
  [[ "$output" == *"--text"* && "$output" == *"--quiet"* ]]
  run "$TOOL" __complete note ""
  [[ "$output" == *"add"* && "$output" == *"list"* ]]
}

@test "an alias runs the command, at the top level and in a group" {
  run "$TOOL" ls -a x
  [ "${lines[0]}" = "args: <x>" ]
  [ "${lines[1]}" = "all=true" ]
  run "$TOOL" rm one
  [ "${lines[0]}" = "args: <one>" ]
  run "$TOOL" link rm dir
  [ "${lines[0]}" = "args: <dir>" ]
  run "$TOOL" link ls
  [ "$output" = "links" ]
}

@test "a two-word command runs its own function with its own options" {
  run "$TOOL" link add docs --to src/ws --as product
  [ "${lines[0]}" = "args: <docs>" ]
  [ "${lines[1]}" = "as=product" ]
  [ "${lines[2]}" = "to=src/ws" ]
}

@test "a passthrough command keeps what it did not declare, in place" {
  run "$TOOL" ps -q one --format json -a -- x
  [ "${lines[0]}" = "args: <one> <--format> <json> <-a> <--> <x>" ]
  [ "${lines[1]}" = "quiet=true" ]
}

@test "a cmd_ function nothing declared still runs, its arguments untouched, and is in no help" {
  run "$TOOL" hidden a -b
  [ "$output" = "plumbing: a -b" ]
}

# --- refusing -------------------------------------------------------------------------------

@test "every command takes -y and --yes, declared or not; only a declaration puts it in the usage" {
  run "$TOOL" up -y t
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args: <t>" ]
  [ "${lines[1]}" = "yes=true" ]
  run "$TOOL" link add --yes d
  [ "${lines[1]}" = "yes=true" ]
  run "$TOOL" remove -yf one
  [[ "$output" == *"force=true"* && "$output" == *"yes=true"* ]]
  run "$TOOL" up --bogus t
  [[ "${lines[1]}" == "demo: usage: demo up "* && "${lines[1]}" != *"-y"* ]]
}

@test "an unknown option is named, the generated usage follows, exit 64" {
  run "$TOOL" remove --bogus x
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: unknown option '--bogus'" ]
  [ "${lines[1]}" = "demo: usage: demo remove [-y] [-f] <thing>..." ]
  run "$TOOL" remove -yx one
  [ "$status" -eq 64 ]
  [[ "$output" == *"unknown option '-x'"* ]]
  run "$TOOL" list --all=yes
  [ "$status" -eq 64 ]
}

@test "a value that is missing, a one-value option twice, too few arguments and too many are usage errors" {
  run "$TOOL" up t --share
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: --share needs a value (PATH)" ]
  # one value only: given twice, in any form, it is refused by its declared name; nothing runs
  run "$TOOL" up t -p 80 -p81
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: -p takes one value, and was given more than once" ]
  [ "${lines[1]}" = "demo: usage: demo up [--share PATH...] [-p PORT] [--fresh] <thing> [snapshot]" ]
  [[ "$output" != *"args:"* ]]
  run "$TOOL" link add d --to a --to=b
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: --to takes one value, and was given more than once" ]
  run "$TOOL" remove
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: usage: demo remove [-y] [-f] <thing>..." ]
  [ "${lines[1]}" = "next: demo remove -h" ]
  [ "${#lines[@]}" -eq 2 ]
  run "$TOOL" up
  [ "$status" -eq 64 ]
  run "$TOOL" up a b c
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: too many arguments" ]
  [ "${lines[1]}" = "demo: usage: demo up [--share PATH...] [-p PORT] [--fresh] <thing> [snapshot]" ]
  [ "${lines[2]}" = "next: demo up -h" ]
}

# --- asking: -i -----------------------------------------------------------------------------
# The answers are piped in; _ANFS_TEST_TERMINAL=1 makes that stdin count as a terminal.

@test "-i asks for the arguments, then the value options, in order; answers land as if typed" {
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up -i <<< $'beta\nsnap\n/a\n8080'
  [ "$status" -eq 0 ]
  [[ "$output" == *"<thing>: [snapshot]: Share a directory (PATH): Publish a port (PORT): args: <beta> <snap>"* ]]
  [[ "$output" != *"--fresh"* ]]
  [ "${lines[-3]}" = "interactive=true" ]
  [ "${lines[-2]}" = "p=8080" ]
  [ "${lines[-1]}" = "share=/a" ]
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up -i <<< $'beta\n\n\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"args: <beta>"$'\n'"interactive=true" ]]
}

@test "-i: a required argument answered empty is asked again; a ... one is split on spaces" {
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up -i <<< $'\n\nbeta\n\n\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"<thing>: "*"<thing>: "*"<thing>: "*"[snapshot]: "*"args: <beta>"* ]]
  _ANFS_TEST_TERMINAL=1 run "$TOOL" remove -i <<< 'one two  three'
  [[ "$output" == *"<thing>...: args: <one> <two> <three>"* ]]
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up -i < /dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"demo: nothing done" ]]
}

@test "-i shows a kind's candidates; a lone one is the default; dir and file show none" {
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up -i <<< $'alpha\n\n\n'
  [[ "$output" == "  alpha  the first"$'\n'"  beta"$'\n'"<thing>: "* ]]
  _ANFS_TEST_TERMINAL=1 run "$TOOL" link add -i <<< $'\n\nprod'
  [ "$status" -eq 0 ]
  [[ "$output" == "[dir]:   src/ws"$'\n'"Where (SPEC) [src/ws]: Its name (NAME): args:"* ]]
  [[ "$output" == *"as=prod"*"to=src/ws"* ]]
}

@test "-i given some values asks only for the rest; --interactive is -i" {
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up t -p 80 --interactive <<< $'\n/s'
  [ "$status" -eq 0 ]
  [[ "$output" == "[snapshot]: Share a directory (PATH): args: <t>"$'\n'* ]]
  [[ "$output" == *"p=80"*"share=/s"* ]]
}

@test "-i with no terminal is 77; with -y it is a usage error; it is no passthrough's option" {
  run "$TOOL" up -i < /dev/null
  [ "$status" -eq 77 ]
  [ "$output" = "demo: -i needs a terminal" ]
  _ANFS_TEST_TERMINAL=1 run "$TOOL" up -i -y t < /dev/null
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: -i and -y: one asks, the other does not" ]
  _ANFS_TEST_TERMINAL=1 run "$TOOL" ps --format json -i < /dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args: <--format> <json>" ]
  [ "${lines[1]}" = "interactive=true" ]
  run "$TOOL" up --bogus t
  [[ "${lines[1]}" != *"-i"* ]]
  run "$TOOL" --help
  [[ "$output" == *"-i, --interactive"*"Ask for what is not given"* ]]
}

@test "an unknown command, and an unknown sub-command: one line, the nearest, next: the help; 64" {
  run "$TOOL" bogus
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: unknown command 'bogus'" ]
  [ "${lines[1]}" = "next: demo -h" ]
  [ "${#lines[@]}" -eq 2 ]
  run "$TOOL" lsit things
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: unknown command 'lsit' (did you mean list?)" ]
  run "$TOOL" link nope
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: unknown command 'link nope'" ]
  [ "${lines[1]}" = "next: demo link -h" ]
  [ "${#lines[@]}" -eq 2 ]
  run "$TOOL" link ad
  [ "${lines[0]}" = "demo: unknown command 'link ad' (did you mean link add?)" ]
  run "$TOOL" help nope
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "demo: no command or topic 'nope'" ]
}

# --- help -----------------------------------------------------------------------------------

@test "--version, and -h for help" {
  run "$TOOL" --version
  [ "$output" = "demo 1.2.3" ]
  run "$TOOL" -h
  [[ "${lines[0]}" == "Usage: demo [FLAGS] <COMMAND>" ]]
}

# --- completion -----------------------------------------------------------------------------

complete() { "$TOOL" __complete "$@"; }

@test "completing the command: every command once, aliases in the description" {
  run complete ""
  [[ "$output" == *"list"$'\t'"List the things (short form: ls)"* ]]
  [[ "$output" == *"remove"$'\t'"Remove things (short form: rm)"* ]]
  [[ "$output" == *"link"$'\t'"Things linked to places"* ]]
  not grep -qE '^(ls|rm)	' <<< "$output"
  not grep -q hidden <<< "$output"
}

@test "an alias is offered only when what is typed can be nothing else" {
  run complete "l"
  not grep -qE '^ls	' <<< "$output"
  run complete "rm"
  [[ "$output" == *"rm"$'\t'"short form of remove"* ]]
}

@test "options are offered only once a - is typed" {
  run complete remove ""
  [ "${lines[0]}" = "alpha"$'\t'"the first" ]
  [ "${lines[1]}" = "beta" ]
  [[ "$output" != *"--yes"* ]]
  run complete remove "-"
  [[ "$output" == *"--yes"$'\t'"Do not ask"* ]]
  [[ "$output" == *"-f"$'\t'"Even if used"* ]]
  [[ "$output" != *"alpha"* ]]
}

@test "an argument completes by its kind: the tool's function, a path, or nothing" {
  run complete rm one ""
  [ "${lines[0]}" = "alpha"$'\t'"the first" ]
  run complete up ""
  [ "${lines[0]}" = "alpha"$'\t'"the first" ]
  # the second argument is a snapshot: no function for that kind
  run complete up alpha ""
  [ -z "$output" ]
  run complete link add ""
  [ "$output" = ":dirs" ]
}

@test "a completion function is told the arguments before the one being typed" {
  run complete run alpha ""
  [ "$output" = "of:alpha" ]
  # options and their values are not arguments
  run complete run alpha x ""
  [ "$output" = "of:alpha x" ]
  run complete up --share /x alpha ""
  [ -z "$output" ]
}

@test "an option's value completes by the option's kind, and does not count as an argument" {
  run complete link add --to ""
  [ "$output" = "src/ws" ]
  run complete up --share ""
  [ "$output" = ":files" ]
  run complete up --share /x ""
  [ "${lines[0]}" = "alpha"$'\t'"the first" ]
}

@test "a group completes its sub-commands, then the sub-command's arguments" {
  run complete link ""
  [[ "$output" == *"add"$'\t'"Link a directory"* ]]
  [[ "$output" == *"remove"$'\t'"Unlink (short form: rm)"* ]]
  not grep -qE '^rm	' <<< "$output"
  run complete link rm ""
  [ "$output" = ":dirs" ]
}

@test "the options before the command are stepped over; an unknown command completes nothing" {
  run complete -d --json remove ""
  [ "${lines[0]}" = "alpha"$'\t'"the first" ]
  run complete nope ""
  [ -z "$output" ]
  run complete "-"
  [[ "$output" == *"--json"* && "$output" == *"--version"* ]]
}

@test "help completes command names, and plumbing completes nothing" {
  run complete help ""
  [[ "$output" == *"remove"$'\t'* ]]
  run complete hidden ""
  [ -z "$output" ]
}

# bats test_tags=timing
@test "a tab press costs little: under 100 ms" {
  [[ -n "${EPOCHREALTIME:-}" ]] || skip "no microsecond clock in this bash"
  local start end best=999999 i
  # The best of three: the first run pays for a cold file cache
  for i in 1 2 3; do
    start="${EPOCHREALTIME/[.,]/}"
    complete remove "" >/dev/null
    end="${EPOCHREALTIME/[.,]/}"
    (( end - start >= best )) || best=$(( end - start ))
  done
  echo "best of three: $(( best / 1000 )) ms"
  (( best / 1000 < 100 ))
}

@test "completion zsh prints a script that asks the tool, and knows nothing of its commands" {
  run "$TOOL" completion zsh
  [ "${lines[0]}" = "#compdef demo" ]
  [[ "$output" == *"command demo __complete"* ]]
  [[ "$output" != *"remove"* ]]
  run "$TOOL" completion
  [ "${lines[0]}" = "#compdef demo" ]
  run "$TOOL" completion bash
  [[ "$output" == *"complete -F _demo_complete demo"* ]]
  run "$TOOL" completion fish
  [ "$status" -eq 64 ]
}

# --- anfs: the tools as anfs <resource>, and commands from packages (anfs-<name>) ----------------

# The real anfs in a temp HOME whose ~/.local/bin holds stubs: each prints its name and its
# arguments, notes that it ran, and exits with $STUB_STATUS
anfs_home() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME ANFS_DEBUG ANFS_TRACE
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs"
  # anfs and ppm run from the distro: bin/ beside lib/anfs. A prefix of its own whose lib/anfs is
  # the real one, so `stub ppm` can put a ppm in its bin
  DISTRO="$BATS_TEST_TMPDIR/distro"
  mkdir -p "$DISTRO/bin" "$DISTRO/lib"
  ln -s "$(cd "$LIB" && pwd)" "$DISTRO/lib/anfs"
  ln -s "$(cd "$BATS_TEST_DIRNAME/../../../distro/bin" && pwd)/anfs" "$DISTRO/bin/anfs"
  export ANFS_LIB="$DISTRO/lib/anfs"
  ANFS="$DISTRO/bin/anfs"
  RAN="$BATS_TEST_TMPDIR/ran"
  # the kinds pcm, pmm, psm, wsm and iso declare, as if installed (anfs-k61py: core names none)
  seed_kinds pcm pmm psm wsm iso
}
stub() {
  local dir="$HOME/.local/bin"
  [ "$1" != ppm ] || dir="$DISTRO/bin"      # the distro's own, not found through the home
  cat > "$dir/$1" <<SH
#!/usr/bin/env bash
echo "\${0##*/}: \$*"
echo "\${0##*/}" >> "$RAN"
exit \${STUB_STATUS:-0}
SH
  chmod +x "$dir/$1"
}

@test "anfs <name> runs anfs-<name> with the rest of the line, and its exit status is anfs's" {
  anfs_home
  stub anfs-x
  STUB_STATUS=3 run "$ANFS" x a --b "c d"
  [ "$status" -eq 3 ]
  [ "$output" = "anfs-x: a --b c d" ]
  # -d, --trace and --json given to anfs go along
  run "$ANFS" -d x --json a
  [ "$output" = "anfs-x: -d --json a" ]
  run "$ANFS" x --help
  [ "$output" = "anfs-x: --help" ]
  run "$ANFS" help x sub
  [ "$output" = "anfs-x: help sub" ]
}

@test "a declared command wins over anfs-<its name>, a tool's noun too; an unknown name is still 64" {
  anfs_home
  stub anfs-logs
  stub anfs-package
  stub ppm
  run "$ANFS" logs
  [[ "$output" != *"anfs-logs:"* ]]
  run "$ANFS" package --version
  [ "$output" = "ppm: --version" ]
  run "$ANFS" help
  [[ "$output" != *"anfs-log"* && "$output" != *"anfs-ppm"* ]]
  run "$ANFS" bogus
  [ "$status" -eq 64 ]
  [[ "$output" == *"anfs: unknown command 'bogus'"* ]]
}

@test "the tools: anfs package is ppm, line, status and all; anfs ppm is no command (anfs-gptfs Q2)" {
  anfs_home
  stub ppm
  stub pmm
  run "$ANFS" package --version
  [ "$output" = "ppm: --version" ]
  run "$ANFS" ppm --version
  [ "$status" -eq 64 ]
  STUB_STATUS=5 run "$ANFS" machine image build debian-13 --json
  [ "$status" -eq 5 ]
  [ "$output" = "pmm: --json image build debian-13" ]
  run "$ANFS" help machine
  [ "$output" = "pmm: help" ]
}

@test "a tool that is not installed: 69, and how to install it" {
  anfs_home
  run "$ANFS" machine list
  [ "$status" -eq 69 ]
  [[ "$output" == *"pmm is not installed (ppm install anfs/pmm)"* ]]
}

@test "vault is not a resource: anfs vault is an unknown command" {
  anfs_home
  run "$ANFS" vault list
  [ "$status" -eq 64 ]
  run "$ANFS" pvm list
  [ "$status" -eq 64 ]
}

@test "help lists the tools under Tools and the packages' commands under From packages" {
  anfs_home
  stub anfs-x
  run "$ANFS" help
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\nTools:\n'*"  package "*"  skill "*"  machine "*"  space "* ]]
  [[ "$output" != *"package, ppm"* ]]   # the tool's name is no command (anfs-gptfs Q2)
  [[ "$output" != *vault* && "$output" != *pvm* ]]
  [[ "$output" == *$'\nFrom packages:\n  x '* ]]
  [[ "$output" != *$'Commands:\n'*"  package "*$'\nTools:'* ]]
  # without a package command there is no such section
  rm "$HOME/.local/bin/anfs-x"
  run "$ANFS" help
  [[ "$output" != *"From packages"* ]]
}

@test "Tools is the kinds register's: a tool per resource kind's first noun, its summary; a package's kind with no kernel edit" {
  anfs_home
  run "$ANFS" help
  [[ "$output" == *$'\n  package '*"Packages: software and dotfiles (ppm <command>)"* ]]
  [[ "$output" == *$'\n  stack '*$'\n  machine '*$'\n  iso '*"ISOs: the catalog and the store (iso <command>)"* ]]
  [[ "$output" != *$'\n  image '* && "$output" != *$'\n  item '* ]]
  # a package's declarations (the register's cache: ppm's tracker absent, so read as it is); a
  # noun anfs declares itself (setup) keeps anfs's command; no summary: the name, capitalised
  mkdir -p "$XDG_STATE_HOME/anfs/kinds"
  printf '%s\n' "people resource person hrm person.yml package=anfs/hrm -- People: who they are" \
    "widgets resource widget wdm widget.yml package=x/wdm" "setups resource setup stx setup.yml package=x/stx" \
    "notes record note dsm - package=anfs/dsm -- Notes" > "$XDG_STATE_HOME/anfs/kinds/declared"
  run "$ANFS" help
  [[ "$output" == *$'\n  person '*"People: who they are (hrm <command>)"* ]]
  [[ "$output" == *$'\n  widget '*"Widgets (wdm <command>)"* ]]
  [[ "$output" != *"(stx <command>)"* && "$output" != *"(dsm <command>)"* ]]
  stub hrm
  run "$ANFS" person list
  [ "$output" = "hrm: list" ]
}

@test "completion: the names start no process; after the name the executable is asked" {
  anfs_home
  stub anfs-x
  stub ppm
  run "$ANFS" __complete ""
  [[ "$output" == *"x"$'\t'* && "$output" == *"machine"$'\t'* && "$output" != *"(short form: pmm)"* ]]
  run "$ANFS" __complete pa
  [[ "$output" == *"package"$'\t'* ]]
  [ ! -e "$RAN" ]
  run "$ANFS" __complete x ""
  [ "$output" = "anfs-x: __complete " ]
  run "$ANFS" __complete package ins
  [ "$output" = "ppm: __complete ins" ]
  run "$ANFS" __complete -d package install ""
  [ "$output" = "ppm: __complete install " ]
  # a tool that is not installed completes nothing
  run "$ANFS" __complete machine ""
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "the shell function: anfs <resource> goes through the tool's own function (its cd)" {
  anfs_home
  stub anfs
  local sh="$BATS_TEST_DIRNAME/../home/.config/sh/10-lib/anfs.sh"
  # wsm and pmm as shell functions, as sh/20-tools/wsm.sh and sh/20-tools/pmm.sh define them; pcm not installed
  # PATH is the stubs' and the system's only: this machine's own pcm must not be found
  run bash -c 'PATH="$HOME/.local/bin:/usr/bin:/bin"; . "$1"
    wsm() { echo "wsm function: $*"; }; pmm() { echo "pmm function: $*"; }
    anfs space cd x; anfs space ls; anfs machine cd y; anfs container ls' _ "$sh"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "wsm function: cd x" ]
  [ "${lines[1]}" = "wsm function: ls" ]
  [ "${lines[2]}" = "pmm function: cd y" ]
  # pcm is not installed: anfs is asked, and says so
  [ "${lines[3]}" = "anfs: container ls" ]
}

@test "a long command's -h keeps to 80 columns: the global flags' pointer on its own line" {
  local tool="$BATS_TEST_TMPDIR/longtool"
  cat > "$tool" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=longtool
cli_group interaction "Interactions"
cli_cmd "interaction candidates" "The candidates

What --help says more of"
cmd_interaction_candidates() { :; }
cli_cmd ok "Short

More"
cmd_ok() { :; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$tool"
  COLUMNS=80 run "$tool" interaction candidates -h
  [ "$status" -eq 0 ]
  local l
  for l in "${lines[@]}"; do (( ${#l} <= 80 )) || { echo "$l"; return 1; }; done
  [ "${lines[-2]}" = "Global flags: -d -v -q -y -i --json --color --trace" ]
  [ "${lines[-1]}" = "  (longtool interaction candidates --help)" ]
  COLUMNS=80 run "$tool" ok -h
  [ "${lines[-1]}" = "Global flags: -d -v -q -y -i --json --color --trace (longtool ok --help)" ]
}

@test "every list's headers are words of columns.yml: the first a kind or a row, no SOURCE beside a kind" {
  local root="$BATS_TEST_DIRNAME/../.." vocab line head bad=""
  # one vocabulary for every list's columns (AGENTS.md "Lists and --json"); no list is exempt
  vocab="$root/anfs/home/.config/anfs/columns.yml"
  source "$root/../distro/lib/anfs/tool.sh"
  bad=$(anfs_tool_columns "$vocab" "$root"/*) || { echo "columns.yml: cannot be read"; false; }
  [[ -z "$bad" ]] || bad+=$'\n'
  local kinds=" $(yq -r '.kinds[]' "$vocab" | tr '\n' ' ') "
  while IFS= read -r line; do
    head="${line#*anfs_repo_push_cli }" head="${head%% *}"
    [[ "$kinds" == *" ${head^^} "* ]] || bad+="$line"$'\n'
  done < <(grep -rhE '^[[:space:]]*anfs_repo_push_cli [a-z]' "$root"/*/home)
  [ -z "$bad" ] || { printf '%s' "$bad"; false; }
}

@test "columns.yml: every word once, in one section, upper case joined by _ (a kind's or a row's is a column's too)" {
  local vocab="$BATS_TEST_DIRNAME/../home/.config/anfs/columns.yml"
  run yq -r '(.kinds + .rows + .columns)[]' "$vocab"
  [ "$status" -eq 0 ]
  [ -n "$output" ]
  [ -z "$(printf '%s\n' "$output" | sort | uniq -d)" ] || { printf '%s\n' "$output" | sort | uniq -d; false; }
  [ -z "$(printf '%s\n' "$output" | grep -vE '^[A-Z][A-Z0-9]*(_[A-Z0-9]+)*$')" ]
}

# Every core package's lib/ in the temp HOME, as installs stow them: each directory a link, but
# anfs.d, which several packages share (core/nats's bus.sh, for anfsd's commands), one of links
core_libs() {
  local l
  for l in "$1"/*/home/.local/lib/*; do
    [[ "${l##*/}" != anfs.d ]] || continue
    [[ -e "$HOME/.local/lib/${l##*/}" ]] || ln -s "$l" "$HOME/.local/lib/${l##*/}"
  done
  mkdir -p "$HOME/.local/lib/anfs.d"
  for l in "$1"/*/home/.local/lib/anfs.d/*; do ln -s "$l" "$HOME/.local/lib/anfs.d/${l##*/}"; done
}

# A summary is the line a list and completion show (cli.sh): it stands alone, under 72 characters,
# and what more there is comes after a blank line
summaries_ok() {
  local tool="$1" name summary first rest bad=""
  while IFS=$'\t' read -r -d '' name summary; do
    first="${summary%%$'\n'*}"
    (( ${#first} < 72 )) || bad+="$tool $name: ${#first} characters: $first"$'\n'
    [[ -n "$first" ]] || bad+="$tool $name: no summary"$'\n'
    if [[ "$summary" == *$'\n'* ]]; then
      rest="${summary#*$'\n'}"
      [[ "$rest" == $'\n'* ]] || bad+="$tool $name: no blank line after: $first"$'\n'
    fi
  done < <("$tool" __summaries)
  printf '%s' "$bad"
}

@test "every core tool's summaries are a line that stands alone, the details after a blank line" {
  anfs_home
  local root="$BATS_TEST_DIRNAME/../.." f l bad=""
  export _PMM_SOCK_DIR="$BATS_TEST_TMPDIR/pmm-sock"
  printf 'organizations:\n  anfs:\n    sources:\n      kernel: {origin: "%s"}\n' "$(cd "$root/.." && pwd)" > "$HOME/.config/anfs/machine.yml"
  core_libs "$root"
  for f in "$root"/*/home/.local/bin/*; do
    [[ -x "$f" ]] && grep -q 'cli_dispatch' "$f" || continue
    "$f" __summaries | grep -qz . || bad+="${f##*/}: no summaries"$'\n'
    bad+=$(summaries_ok "$f"; echo .) bad="${bad%.}"
  done
  [ -z "$bad" ] || { printf '%s\n' "$bad"; false; }
}

# anfs-73dj6: the toolkit API's methods are the declarations (methods.sh); each tool serves them
@test "every core tool's __schema is one JSON object: its summary, its methods, each name once, each mapped by __argv, identifiers, a result, repeats declared" {
  anfs_home
  local root="$BATS_TEST_DIRNAME/../.." f l bad="" json m
  export _PMM_SOCK_DIR="$BATS_TEST_TMPDIR/pmm-sock"
  printf 'organizations:\n  anfs:\n    sources:\n      kernel: {origin: "%s"}\n' "$(cd "$root/.." && pwd)" > "$HOME/.config/anfs/machine.yml"
  core_libs "$root"
  for f in "$root"/*/home/.local/bin/*; do
    [[ -x "$f" ]] && grep -q 'cli_dispatch' "$f" || continue
    json=$("$f" __schema </dev/null 2>/dev/null) || { bad+="${f##*/}: __schema failed"$'\n'; continue; }
    [[ "$(printf '%s' "$json" | yq -p json -o json -I0 '[(.methods | length > 0), ([.methods[].name] | length) == ([.methods[].name] | unique | length), ([.methods[] | select((.params | tag) != "!!seq" or (.result.schema | tag) != "!!map")] | length)]' 2>&1)" == '[true,true,0]' ]] ||
      bad+="${f##*/}: not a schema (methods, each once, params and a result)"$'\n'
    # the tool's summary; every param's name an identifier; every read's result declared
    # (--table, --detail or --result: methods.sh), an action's Messages at least
    [[ -n "$(printf '%s' "$json" | yq -p json -r '.summary // ""')" ]] || bad+="${f##*/}: no summary (CLI_DESCRIPTION)"$'\n'
    bad+=$(printf '%s' "$json" | yq -p json -r '.methods[] | .name as $m | .params[] | select(.name | test("^[a-z][a-z0-9_]*$") | not) | $m + ": param " + .name + " is no identifier"')${bad:+$'\n'}
    bad+=$(printf '%s' "$json" | yq -p json -r '.methods[] | select((.result.schema | length) == 0) | .name + ": no result schema (--result)"')${bad:+$'\n'}
    # an option whose help says it repeats is declared so (--opt "--name REF..."): cli.sh refuses
    # a one-value option given twice
    bad+=$(printf '%s' "$json" | yq -p json -r '.methods[] | .name as $m | .params[] | select((.description // "") | test("(?i)repeat|again for more|once per|more than once")) | select(.schema["x-anfs-repeat"] != true) | $m + ": --" + .name + " says it repeats, and is not declared ..."')${bad:+$'\n'}
    # the first method: __argv answers ok or invalid (its required params), never nothing
    m=$(printf '%s' "$json" | yq -p json -r '.methods[0]["x-anfs-command"]')
    # shellcheck disable=SC2086 # the command's words
    [[ "$(printf '{}' | "$f" __argv $m 2>/dev/null | tr '\0' '\n' | head -n 1)" == @(ok|invalid) ]] ||
      bad+="${f##*/}: __argv $m answered nothing"$'\n'
  done
  [ -z "$bad" ] || { printf '%s\n' "$bad"; false; }
}

@test "a core tool ships its <tool>.env if and only if it declares the config group" {
  local root="$BATS_TEST_DIRNAME/../.." dir t bad=""
  for dir in "$root"/*/home/.local/bin; do
    t="${dir%/home/.local/bin}" t="${t##*/}"
    [[ -f "$dir/$t" ]] || continue
    if [[ -f "$root/$t/home/.config/anfs/tools/$t/$t.env" ]]; then
      grep -rqs anfs_config_declare "$dir/$t" "$root/$t/home/.local/lib/anfs/tools/$t" || bad+="$t ships $t.env and declares no config group"$'\n'
    else
      ! grep -rqs anfs_config_declare "$dir/$t" "$root/$t/home/.local/lib/anfs/tools/$t" || bad+="$t declares the config group and ships no $t.env"$'\n'
    fi
  done
  [ -z "$bad" ] || { printf '%s' "$bad"; false; }
  # the five with settings, psm without
  # (anfs's and ppm's code is the distro's)
  for t in anfs ppm; do grep -rqs anfs_config_declare "$root/../distro/bin/$t" "$root/../distro/lib/$t" "$root/$t/home/.local"; done
  for t in pcm pmm wsm; do grep -rqs anfs_config_declare "$root/$t/home/.local"; done
  not grep -rqs anfs_config_declare "$root/psm/home/.local"
}

# --- help in sections ----------------------------------------------------------------------

@test "sections: the only help; CLI_HELP_STYLE is gone (classic is not read)" {
  CLI_HELP_STYLE=classic run "$TOOL" remove -h
  [ "${lines[0]}" = "Remove things" ]
  [[ "$output" == *"Usage: demo remove [FLAGS] <THING>…"* ]]
  [[ "$output" != *"[-y] [-f] <thing>..."* ]]
  # a list shows a summary's first line; the rest is the command's own help
  run "$TOOL" -h
  [[ "$output" == *"remove, rm"*"Remove things"* && "$output" != *"belongs to them"* ]]
  [[ "$output" != *"hidden"* && "$output" != *"link add"* ]]
  not grep -qE '^  ls( |$)' <<< "$output"
  run "$TOOL" help rm
  [[ "$output" == *"Usage: demo remove [FLAGS] <THING>…"* ]]
  run "$TOOL" link
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: demo link <COMMAND>"* && "$output" == *"remove, rm"* ]]
}

@test "sections: a command's -h is its summary, usage, arguments, flags, global flags" {
  run "$TOOL" remove -h
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Remove things" ]
  [[ "$output" == *"Usage: demo remove [FLAGS] <THING>…"* ]]
  [[ "$output" == *"Arguments:"*"<THING>…"* ]]
  [[ "$output" == *"Flags:"*"-y, --yes"*"Do not ask"*"-f, --force"*"Even if used"* ]]
  # the global flags are one line in -h, pointing to where there is more
  [[ "$output" == *"Global flags: -d -v -q -y -i --json --color --trace (demo remove --help)"* ]]
  [[ "$output" != *"-d, --debug"* ]]
  [[ "$output" != *"which only its own help says"* ]]
  # -y is the command's own: not again among the global flags
  [ "$(grep -c -- '-y, --yes' <<< "$output")" -eq 1 ]
}

@test "sections: --help and help <command> add the details" {
  run "$TOOL" remove --help
  [[ "$output" == *"which only its own help says"* ]]
  [[ "$output" == *"Global flags:"$'\n'*"-d, --debug"*"-v, --verbose"*"-h, --help"* ]]
  run "$TOOL" help remove
  [[ "$output" == *"which only its own help says"* ]]
}

@test "sections: a group lists its commands by name; the tool's help, its commands and globals" {
  run "$TOOL" link -h
  [[ "$output" == *"Usage: demo link <COMMAND>"* ]]
  [[ "$output" == *"Commands:"*"add "*"Link a directory"*"remove, rm"*"Unlink"* ]]
  [[ "$output" != *"[--to SPEC]"* ]]
  run "$TOOL" --help
  [[ "$output" == *"Usage: demo [FLAGS] <COMMAND>"* && "$output" == *"--version"* ]]
  [[ "$output" == *"link "*"Things linked to places"* ]]
}

@test "cli_section in a group: its commands under the title, numbered with --steps; other scopes untouched" {
  cat > "$BATS_TEST_TMPDIR/sec" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=sec
cli_cmd top "A top-level command"
cli_group dev "The devices"
cli_cmd "dev list" "Every device" --alias ls
cli_section Add --steps
cli_cmd "dev find" "What is there"
cli_cmd "dev define" "Into the file"
cli_group host "The hosts"
cli_cmd "host list" "Every host"
cli_section Remove
cli_cmd "dev remove" "Out of the file"
cli_cmd "host show" "A host"
cli_cmd later "Another top-level command"
cmd_dev_find() { echo found; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/sec"
  run env NO_COLOR=1 "$BATS_TEST_TMPDIR/sec" dev -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"Commands:"*"list"*"Every device"*"Add:"*"1. find"*"What is there"*"2. define"*"Into the file"*"Remove:"*"remove"*"Out of the file"* ]]
  [[ "$output" != *"1. remove"* && "$output" != *"3."* ]]
  # one column for every section: the summaries start in the same place
  local a b
  a="${output%%Every device*}"; a="${a##*$'\n'}"
  b="${output%%Into the file*}"; b="${b##*$'\n'}"
  [ "${#a}" -eq "${#b}" ]
  # the section in dev is dev's alone: host's commands, and the top level's, are in none
  run env NO_COLOR=1 "$BATS_TEST_TMPDIR/sec" host -h
  [[ "$output" == *"Commands:"*"list"*"show"* && "$output" != *"Remove:"* && "$output" != *"Add:"* ]]
  run env NO_COLOR=1 "$BATS_TEST_TMPDIR/sec" -h
  [[ "$output" == *"top"*"dev"*"host"*"later"* && "$output" != *"Add:"* && "$output" != *"Remove:"* ]]
  # the numbers are help's alone: the command is its name
  run "$BATS_TEST_TMPDIR/sec" dev find
  [ "$output" = found ]
  run bash -c "source '$LIB/log.sh'; source '$LIB/cli.sh'; CLI_TOOL=x; cli_section A --numbered"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown declaration '--numbered'"* ]]
}

@test "sections: argument help and examples; colour on a terminal or with CLICOLOR_FORCE=1, never with NO_COLOR" {
  cat > "$BATS_TEST_TMPDIR/ex" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
CLI_TOOL=ex
cli_cmd up "Start a thing, \\\`fast\\\`" --opt "--share PATH: Share a directory" \
  --arg "thing: The thing to start" --arg "[snapshot]" \
  --example "ex up web  # the web thing" --example "ex up db before"
cmd_up() { echo "up: \$*"; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/ex"
  run "$BATS_TEST_TMPDIR/ex" up -h
  [[ "$output" == *"Usage: ex up [FLAGS] <THING> [SNAPSHOT]"* ]]
  [[ "$output" == *"<THING>"*"The thing to start"* ]]
  [[ "$output" == *"--share <PATH>"*"Share a directory"* ]]
  # the examples are --help's; -h says where they are
  [[ "$output" != *"Examples:"* && "$output" == *"(ex up --help)"* ]]
  run "$BATS_TEST_TMPDIR/ex" up --help
  [[ "$output" == *"Examples:"*"# the web thing"*"$ ex up web"*"$ ex up db before"* ]]
  [[ "${lines[0]}" == 'Start a thing, `fast`' && "$output" != *$'\033'* ]]
  # the argument's help is help only: the line is still read as two arguments
  run "$BATS_TEST_TMPDIR/ex" up web snap
  [ "$output" = "up: web snap" ]
  CLICOLOR_FORCE=1 run "$BATS_TEST_TMPDIR/ex" up -h
  [[ "$output" == *$'\033[1;33mUsage:\033[0m'* && "$output" == *$'\033[35m<THING>\033[0m'* ]]
  [[ "${lines[0]}" == $'Start a thing, \033[36mfast\033[0m' ]]
  NO_COLOR=1 CLICOLOR_FORCE=1 run "$BATS_TEST_TMPDIR/ex" up -h
  [[ "$output" != *$'\033'* ]]
}

# --- the four help levels (units/cli/06-ux-review, H) ------------------------------------------

@test "levels: bare, -h and --help differ; bare is short, the common commands and where the rest is" {
  run "$TOOL"
  [ "$status" -eq 0 ]
  bare="$output"
  [ "${#lines[@]}" -le 15 ]
  [[ "$output" == *"Usage: demo <COMMAND> [FLAGS]"* ]]
  [[ "$output" == *"list  remove  up"* ]]
  [[ "$output" == *"demo -h · everything: demo --help"* ]]
  run "$TOOL" -h
  short="$output"
  [[ "$output" == *"Commands:"*"list, ls"*"List the things"* ]]
  [[ "$output" == *"Global flags: -d -v -q -y -i --json --color --trace --version (demo --help)"* ]]
  [[ "$output" != *"-d, --debug"* ]]
  run "$TOOL" --help
  [[ "$output" == *"Global flags:"$'\n'*"-d, --debug"*"--version"* ]]
  [ "$bare" != "$short" ] && [ "$short" != "$output" ] && [ "$bare" != "$output" ]
  run "$TOOL" help
  [ "$output" = "$("$TOOL" --help)" ]
}

@test "levels: CLI_COMMON lists those commands in the bare help, each with its summary" {
  sed -i.bak 's/^CLI_TOOL=demo CLI_VERSION=1.2.3$/CLI_TOOL=demo CLI_VERSION=1.2.3 CLI_COMMON="list up" CLI_DESCRIPTION="Things, and where they are"/' "$TOOL"
  run "$TOOL"
  [ "${lines[0]}" = "demo — Things, and where they are" ]
  [[ "$output" == *$'\n  list  List the things\n  up    Start a thing\n'* ]]
  # the git and validate groups every tool has among them (cli_standard)
  [[ "$output" == *"All 11 commands: demo -h · everything: demo --help"* ]]
  [[ "$output" != *"remove"* ]]
}

@test "levels: help topics: declared, listed in --help and help topics, shown by help <topic>" {
  sed -i.bak 's/^cli_standard$/cli_topic manifest "What a manifest holds"; topic_manifest() { echo "A manifest is a file."; }; cli_standard/' "$TOOL"
  run "$TOOL" help manifest
  [ "$status" -eq 0 ]
  [ "$output" = "A manifest is a file." ]
  run "$TOOL" help topics
  [[ "$output" == *"manifest"*"What a manifest holds"* ]]
  run "$TOOL" --help
  [[ "$output" == *"Topics (demo help <topic>):"*"manifest"*"What a manifest holds"* ]]
  run "$TOOL" -h
  [[ "$output" == *"Topics: demo help topics"* ]]
  run "$TOOL"
  [[ "$output" == *"topics: demo help topics"* ]]
}

@test "levels: every help line fits 80 columns, piped (no COLUMNS)" {
  local a
  for a in "" -h --help "remove -h" "remove --help" "link -h" "up --help"; do
    run env -u COLUMNS "$TOOL" $a
    [ "$(awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }' <<< "$output")" -le 80 ]
  done
}

@test "-v, --verbose: before or after any command; ANFS_VERBOSE, exported; a command's own -v is kept" {
  sed -i.bak 's/^cmd_list() { show "\$@"; }$/cmd_list() { show "$@"; echo "verbose=${ANFS_VERBOSE:-}"; }/' "$TOOL"
  run "$TOOL" list -v
  [[ "$output" == *"verbose=true"* ]]
  run "$TOOL" -v list
  [[ "$output" == *"verbose=true"* ]]
  run "$TOOL" list --verbose
  [[ "$output" == *"verbose=true"* ]]
  run "$TOOL" list
  [[ "$output" == *"verbose="$'\n'* || "$output" == *"verbose=" ]]
}

@test "-q, --quiet: before or after any command; ANFS_QUIET, exported; a command's own -q is kept" {
  sed -i.bak 's/^cmd_list() { show "\$@"; }$/cmd_list() { show "$@"; echo "quiet=${ANFS_QUIET:-}"; }/' "$TOOL"
  run "$TOOL" list -q
  [[ "$output" == *"quiet=true"* ]]
  run "$TOOL" --quiet list
  [[ "$output" == *"quiet=true"* ]]
  run "$TOOL" list
  [[ "$output" == *"quiet="$'\n'* || "$output" == *"quiet=" ]]
  # ps declares its own -q (names only): it is the command's, not the global one
  run "$TOOL" ps -q
  [[ "$output" == *"quiet"* ]]
}

@test "--color=auto|always|never: beats NO_COLOR and CLICOLOR_FORCE, for this tool and what it runs" {
  sed -i.bak 's/^cmd_list() { show "\$@"; }$/cmd_list() { show "$@"; echo "no=${NO_COLOR-unset} force=${CLICOLOR_FORCE-unset}"; }/' "$TOOL"
  NO_COLOR=1 run "$TOOL" --color=always list
  [[ "$output" == *"no=unset force=1"* ]]
  NO_COLOR=1 run "$TOOL" --color always list
  [[ "$output" == *"no=unset force=1"* ]]
  CLICOLOR_FORCE=1 run "$TOOL" list --color=never
  [[ "$output" == *"no=1 force=unset"* ]]
  CLICOLOR_FORCE=1 run "$TOOL" list --color=auto
  [[ "$output" == *"no=unset force=unset"* ]]
  run "$TOOL" --color=sometimes list
  [ "$status" -eq 64 ]
  # help is coloured with --color=always, piped
  run "$TOOL" --color=always -h
  [[ "$output" == *$'\033['* ]]
  run "$TOOL" -h
  [[ "$output" != *$'\033['* && "$output" == *"-q -y -i --json --color --trace"* ]]
  run "$TOOL" --help
  [[ "$output" == *"-q, --quiet"* && "$output" == *"--color <WHEN>"* ]]
}

@test "cli_wants_help: bare, help, -h or --help before --; nothing else" {
  source "$LIB/cli.sh"
  cli_wants_help
  cli_wants_help help up
  cli_wants_help up -h
  cli_wants_help -d up x --help
  not cli_wants_help up web
  not cli_wants_help exec web -- ls -h
  not cli_wants_help -d up
}

# --- lists: cli_cmd --table (LISTS in cli.sh; table.sh applies them) ---------------------------

# A tool with lists: `device list` takes patterns; `device ports` has an argument of its own (so
# none); `device check` is a list not named list, which completion never runs. The cache is the
# test's own. SLOW=<secs> makes device list slow (unless anfs_list_completing); its runs are
# counted in $BATS_TEST_TMPDIR/runs.
lister() {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  CACHE="$XDG_CACHE_HOME/anfs/lists/fleet/device_list.tsv"
  LISTER="$BATS_TEST_TMPDIR/fleet"
  cat > "$LISTER" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
CLI_TOOL=fleet
cli_group device "Devices"
cli_cmd "device list" "The devices" --alias ls --opt "--all: Retired ones too" \\
  --table "DEVICE:device STATUS:status NEXT:next TAGS:tags[] :serial"
cmd_device_list() {
  echo run >> "$BATS_TEST_TMPDIR/runs"
  [[ -z "\${SLOW:-}" ]] || anfs_list_completing || sleep "\$SLOW"
  [[ -z "\${SAY_PATTERNS:-}" ]] || echo "patterns: \${CLI_PATTERNS[*]-} args: \$#" >&2
  {
    anfs_row core/node10 adopted reboot "rack1 gpu" S10
    anfs_row core/node9 failed "" rack1 S9
    anfs_row nas1 Adopted "" "" S1
    anfs_row core/node2 pending "\$HOME/x" rack2 S2
    if \${CLI_OPT[all]:-false}; then anfs_row old retired "" "" S0; fi
  } | anfs_table
}
cli_cmd "device ports" "A device's ports" --arg "device" --table "PORT:port STATUS:status"
cmd_device_ports() { { anfs_row p1 up; anfs_row p2 down; anfs_row p10 up; } | anfs_table; }
cli_cmd "device check" "Checks" --table "CHECK:check STATUS:status"
cmd_device_check() { echo run >> "$BATS_TEST_TMPDIR/runs"; anfs_row c1 ok | anfs_table; }
cli_cmd plain "Not a list"
cmd_plain() { echo plain; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$LISTER"
}

# The rows' first column, one line
firsts() { cut -f1 <<< "$output" | paste -sd' ' -; }

@test "lists: one declaration is the columns: anfs_table with no arguments prints them" {
  lister
  _ANFS_TABLE=aligned run "$LISTER" device list
  [ "${lines[0]}" = "DEVICE       STATUS   NEXT    TAGS" ]
  [ "${lines[1]}" = "core/node10  adopted  reboot  rack1 gpu" ]
  [ "${lines[4]}" = "core/node2   pending  ~/x     rack2" ]
  run "$LISTER" device list --json
  [[ "$output" == '[{"device":"core/node10","status":"adopted","next":"reboot","tags":["rack1","gpu"],"serial":"S10"},'* ]]
  run "$LISTER" device ls
  [ "${lines[2]}" = $'nas1\tAdopted\t-\t-' ]
  run "$LISTER" __tables
  [[ "$output" == *"device list"$'\t'"DEVICE:device STATUS:status NEXT:next TAGS:tags[] :serial"* ]]
}

@test "lists: a declaration the library refuses is a usage error at load" {
  local t="$BATS_TEST_TMPDIR/bad"
  bad() {
    printf '#!/usr/bin/env bash\nset -euo pipefail\nsource "%s/log.sh"\nsource "%s/cli.sh"\nCLI_TOOL=bad\n%s\ncli_dispatch "$@"\n' "$LIB" "$LIB" "$1" > "$t"
    chmod +x "$t"
    run "$t" help
  }
  bad 'cli_cmd list "L" --table "NAME:name STATUS"'
  [ "$status" -eq 64 ]
  [[ "$output" == *"cli_cmd list: --table: 'STATUS' is not HEADER:key"* ]]
  bad 'cli_cmd list "L" --table "NAME:name SORT:sort"'
  [ "$status" -eq 64 ]
  [[ "$output" == *"'sort' is reserved"* ]]
  local k
  for k in columns json help yes debug trace interactive; do
    bad "cli_cmd list L --table \"NAME:name X:$k\""
    [ "$status" -eq 64 ]
  done
  # version is a resource's: --version is the tool's before a command only
  bad 'cli_cmd list "L" --table "NAME:name VERSION:version"'
  [ "$status" -eq 0 ]
  bad 'cli_cmd list "L" --table "NAME:name :file STATUS:status"'
  [ "$status" -eq 64 ]
  [[ "$output" == *"after a key with no header"* ]]
  # the command's own option of a key's name: it drops it and uses the standard one
  bad 'cli_cmd list "L" --opt "--status S: Only these" --table "NAME:name STATUS:status"'
  [ "$status" -eq 64 ]
  [[ "$output" == *"--status is a list flag of its --table: drop the option"* ]]
  bad 'cli_cmd list "L" --table "NAME:name" --opt "--sort: Mine"'
  [ "$status" -eq 64 ]
  bad 'cli_cmd list "L" --table "NAME:name NAME:name"'
  [ "$status" -eq 64 ]
  bad 'cli_cmd list "L" --table "NAME:name :file[]"'
  [ "$status" -eq 0 ]
}

@test "lists: a key in CLI_OWN_FLAGS: the command's own option of its name is its own, the key no filter" {
  local t="$BATS_TEST_TMPDIR/own"
  printf '#!/usr/bin/env bash\nset -euo pipefail\nsource "%s/log.sh"\nsource "%s/cli.sh"\nsource "%s/table.sh"\nCLI_TOOL=own\nCLI_OWN_FLAGS=store\n%s\ncli_dispatch "$@"\n' "$LIB" "$LIB" "$LIB" \
    'cli_cmd list "L" --opt "--store store: The store it reads" --table "NAME:name STORE:store"
cmd_list() { echo "store=${CLI_OPT[store]:-} filters=${#CLI_FILTER[@]}"; }' > "$t"
  chmod +x "$t"
  run "$t" list --store anfs/docs
  [ "$status" -eq 0 ]
  [ "$output" = "store=anfs/docs filters=0" ]
  # its help and completion offer no --store filter
  run "$t" list --help
  [[ "$output" == *"--store <STORE>"*"The store it reads"* ]]
  [[ "$output" == *"Only rows whose <key> matches: name"$'\n'* ]]
  run "$t" __complete list --
  [[ "$output" == *"--store"$'\t'"The store it reads"* && "$output" != *"--store="* ]]
}

@test "lists: patterns are globs over the first column, any of them; the command gets none as arguments" {
  lister
  run "$LISTER" device list 'core/node*'
  [ "$(firsts)" = "core/node10 core/node9 core/node2" ]
  run "$LISTER" device list 'nas?' 'core/node[23]'
  [ "$(firsts)" = "nas1 core/node2" ]
  # a pattern with no / is the name's too, after its source
  run "$LISTER" device list 'node1*' NAS1
  [ "$(firsts)" = "core/node10 nas1" ]
  run "$LISTER" device list nothing
  [ -z "$output" ]
  SAY_PATTERNS=1 run "$LISTER" device list 'n*' x
  [[ "$output" == *"patterns: n* x args: 0"* ]]
  # a command with an argument of its own takes no patterns: its first column's flag does that
  run "$LISTER" device ports dev 'p1*'
  [ "$status" -eq 64 ]
  [[ "$output" == *"too many arguments"* ]]
  run "$LISTER" device ports dev --port='p1*'
  [ "$(firsts)" = "p1 p10" ]
}

@test "lists: --<key> filters: = or a space, a comma list of globs, no NOT, flags AND, case-insensitive" {
  lister
  run "$LISTER" device list --status=adopted
  [ "$(firsts)" = "core/node10 nas1" ]
  run "$LISTER" device list --status 'adopted,fail*'
  [ "$(firsts)" = "core/node10 core/node9 nas1" ]
  # no NOT: the values wanted are listed; a ^ is a character, which no status has
  run "$LISTER" device list '--status=pending'
  [ "$(firsts)" = "core/node2" ]
  run "$LISTER" device list '--status=^adopted'
  [ -z "$output" ]
  run "$LISTER" device list --status=adopted --device='core/*'
  [ "$(firsts)" = "core/node10" ]
  # twice: both must hold
  run "$LISTER" device list --status='a*' --status='*d'
  [ "$(firsts)" = "core/node10 nas1" ]
  run "$LISTER" device list --STATUS=ADOPTED
  [ "$(firsts)" = "core/node10 nas1" ]
  # a field's cell: - for empty, ~ for HOME
  run "$LISTER" device list --next=-
  [ "$(firsts)" = "core/node9 nas1" ]
  run "$LISTER" device list --next='~/*'
  [ "$(firsts)" = "core/node2" ]
  run "$LISTER" device list --next="$HOME/x"
  [ "$(firsts)" = "core/node2" ]
  # a list key: any item
  run "$LISTER" device list --tags=gpu
  [ "$(firsts)" = "core/node10" ]
  run "$LISTER" device list --tags=rack1
  [ "$(firsts)" = "core/node10 core/node9" ]
  # a key with no header filters too; a pattern and a filter AND
  run "$LISTER" device list --serial=S1
  [ "$(firsts)" = "nas1" ]
  run "$LISTER" device list 'core/*' --status=adopted,pending
  [ "$(firsts)" = "core/node10 core/node2" ]
  # with the command's own option, in --json too
  run "$LISTER" device list --all --status=retired --json
  [ "$output" = '[{"device":"old","status":"retired","next":null,"tags":[],"serial":"S0"}]' ]
}

@test "lists: --sort: keys, -key descending, version-aware, case-insensitive, stable; else the tool's order" {
  lister
  run "$LISTER" device list
  [ "$(firsts)" = "core/node10 core/node9 nas1 core/node2" ]
  run "$LISTER" device list --sort=device
  [ "$(firsts)" = "core/node2 core/node9 core/node10 nas1" ]
  run "$LISTER" device list --sort=-device
  [ "$(firsts)" = "nas1 core/node10 core/node9 core/node2" ]
  # adopted and Adopted are one value: stable, the tool's order between them
  run "$LISTER" device list --sort=status
  [ "$(firsts)" = "core/node10 nas1 core/node9 core/node2" ]
  run "$LISTER" device list --sort=Status,-DEVICE
  [ "$(firsts)" = "nas1 core/node10 core/node9 core/node2" ]
  run "$LISTER" device list --sort=-status,device
  [ "$(firsts)" = "core/node2 core/node9 core/node10 nas1" ]
}

@test "lists: --columns: only those, in that order, in every form; a key with no header is headed" {
  lister
  _ANFS_TABLE=aligned run "$LISTER" device list --columns=status,device --sort=device
  [ "${lines[0]}" = "STATUS   DEVICE" ]
  [ "${lines[1]}" = "pending  core/node2" ]
  run "$LISTER" device list --columns=SERIAL,device 'nas*'
  [ "$output" = $'S1\tnas1' ]
  _ANFS_TABLE=aligned run "$LISTER" device list --columns=serial 'nas*'
  [ "${lines[0]}" = "SERIAL" ]
  run "$LISTER" device list --columns=tags,device --json --tags=gpu
  [ "$output" = '[{"tags":["rack1","gpu"],"device":"core/node10"}]' ]
}

@test "lists: an unknown key's flag, or one in --sort or --columns, is a usage error that lists the keys" {
  lister
  run "$LISTER" device list --colour=red
  [ "$status" -eq 64 ]
  [[ "${lines[0]}" == "fleet: unknown option '--colour' (a list flag is --<key> of its columns, device, "*"; --sort, --columns, --limit, --after or --offset)" ]]
  [[ "${lines[1]}" == "fleet: usage: fleet device list [--all] [--<key> VALUES] [--sort=KEYS] [--columns=KEYS] [--limit N] [--after CURSOR|--offset N] [pattern...]" ]]
  # the keys are on the next: command's help (06's E3), not in a long line
  [[ "${lines[2]}" == "next: fleet device list -h" ]]
  run "$LISTER" device list --sort=device,bogus
  [ "$status" -eq 64 ]
  [[ "${lines[0]}" == "fleet: --sort: no key 'bogus'" ]]
  run "$LISTER" device list --columns=nope
  [ "$status" -eq 64 ]
  [[ "${lines[0]}" == "fleet: --columns: no key 'nope'"* ]]
  run "$LISTER" device list --status
  [ "$status" -eq 64 ]
  [[ "${lines[0]}" == "fleet: --status needs a value (VALUE)" ]]
  # not a list: no list flags
  run "$LISTER" plain --status=x
  [ "$status" -eq 64 ]
  [ "${lines[0]}" = "fleet: unknown option '--status'" ]
}

@test "lists: help shows the list flags (--help: -h says where)" {
  lister
  run "$LISTER" device list -h
  [[ "$output" == *"Usage: fleet device list [FLAGS] [PATTERN]…"* ]]
  [[ "$output" != *"List flags:"* && "$output" == *"(fleet device list --help)"* ]]
  run "$LISTER" device list --help
  [[ "$output" == *"List flags:"*"[PATTERN]…"*"--<key>=<VALUE>"*"Only rows whose <key> matches: device,"*"--sort=<KEYS>"*"--columns=<KEYS>"* ]]
  [[ "$output" == *"--limit=<N>"*"--after=<CURSOR>"* && "$output" == *"a comma list of globs, any of them; flags AND"* ]]
  [[ "$output" != *"(^: none)"* ]]
  run "$LISTER" device ports --help
  [[ "$output" == *"Usage: fleet device ports [FLAGS] <DEVICE>"* && "$output" != *"[PATTERN]"* ]]
  [[ "$output" == *"List flags:"*"--<key>=<VALUE>"*"port, status"* ]]
}

@test "lists: the cache: the rows as received, 600, written only with no pattern and no filter" {
  lister
  run "$LISTER" device list
  [ -f "$CACHE" ]
  [ "$(stat -c %a "$CACHE" 2>/dev/null || stat -f %Lp "$CACHE")" = 600 ]
  [ "$(wc -l < "$CACHE")" -eq 4 ]
  [ "$(head -n1 "$CACHE")" = "core/node10"$'\x1f'"adopted"$'\x1f'"reboot"$'\x1f'"rack1 gpu"$'\x1f'"S10" ]
  [[ "$(sed -n 4p "$CACHE")" == "core/node2"$'\x1f'"pending"$'\x1f'"$HOME/x"* ]]
  : > "$CACHE"
  run "$LISTER" device list 'n*'
  [ ! -s "$CACHE" ]
  run "$LISTER" device list --status=adopted
  [ ! -s "$CACHE" ]
  # a sort or columns changes nothing of the rows: cached
  run "$LISTER" device list --sort=-device --columns=device
  [ "$(wc -l < "$CACHE")" -eq 4 ]
  run "$LISTER" device ports dev
  [ -f "$XDG_CACHE_HOME/anfs/lists/fleet/device_ports.tsv" ]
}

@test "lists: completion: --sta is --status=; --sort= and --columns= the keys, after a comma too" {
  lister
  run "$LISTER" __complete device list --sta
  [[ "$output" == *$'--status=\tOnly rows whose status matches'* ]]
  [[ "$output" == *$'--tags=\t'* && "$output" == *$'--serial=\t'* && "$output" == *$'--sort=\t'* && "$output" == *$'--columns=\t'* ]]
  [[ "$output" == *$'--all\tRetired ones too'* ]]
  run "$LISTER" __complete device list --sort=
  [[ "$output" == *$'--sort=device\n--sort=-device\n--sort=status'* ]]
  run "$LISTER" __complete device list --sort=device,st
  [[ "$output" == *"--sort=device,status"* && "$output" != *"--sort=device,device"* ]]
  run "$LISTER" __complete device list --columns=serial,
  [[ "$output" == *"--columns=serial,device"* && "$output" != *"--columns=serial,-"* && "$output" != *"serial,serial"* ]]
  run "$LISTER" __complete device list --sort ""
  [[ "$output" == *$'device\n-device'* ]]
  run "$LISTER" __complete plain --s
  [ -z "$output" ]
}

@test "lists: completion: a filter's values and a pattern's come from the cache" {
  lister
  "$LISTER" device list > /dev/null
  : > "$BATS_TEST_TMPDIR/runs"
  run "$LISTER" __complete device list --status=
  [ "$output" = $'--status=adopted\n--status=failed\n--status=pending' ]
  run "$LISTER" __complete device list --status=adopted,
  [ "$output" = $'--status=adopted,failed\n--status=adopted,pending' ]
  # no NOT: a ^ is no prefix the completion keeps
  run "$LISTER" __complete device list --status=^
  [ "$output" = $'--status=adopted\n--status=failed\n--status=pending' ]
  run "$LISTER" __complete device list --status ""
  [ "${lines[0]}" = adopted ]
  run "$LISTER" __complete device list --tags=
  [ "$output" = $'--tags=rack1\n--tags=gpu\n--tags=rack2' ]
  run "$LISTER" __complete device list --serial=
  [[ "$output" == *"--serial=S10"* ]]
  # a pattern: the first column's values, each one's source whole once (<org>/, anfs-2fev4) and
  # its name after its source
  run "$LISTER" __complete device list ""
  [ "$output" = $'core/node10\ncore/\nnode10\ncore/node9\nnode9\nnas1\ncore/node2\nnode2' ]
  run "$LISTER" __complete device list 'node*' ""
  [[ "$output" == *"nas1"* ]]
  # nothing ran: the cache was fresh
  [ ! -s "$BATS_TEST_TMPDIR/runs" ]
  # a command with an argument of its own: its argument is not a pattern
  run "$LISTER" __complete device ports ""
  [ -z "$output" ]
}

@test "lists: completion runs a list named list when its cache is missing or stale, with anfs_list_completing" {
  lister
  run "$LISTER" __complete device list --status=
  [[ "$output" == *"--status=failed"* ]]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/runs")" -eq 1 ]
  [ -f "$CACHE" ]
  # fresh: not run again
  run "$LISTER" __complete device list --status=
  [ "$(wc -l < "$BATS_TEST_TMPDIR/runs")" -eq 1 ]
  # older than 5 minutes: run again
  touch -t 202001010000 "$CACHE"
  run "$LISTER" __complete device list --status=
  [ "$(wc -l < "$BATS_TEST_TMPDIR/runs")" -eq 2 ]
  # a slow list skips its slow work when completing (anfs_list_completing)
  rm -f "$CACHE"
  SLOW=5 run "$LISTER" __complete device list --status=
  [[ "$output" == *"--status=adopted"* ]]
}

@test "lists: completion gives up on a run after 2 s: the stale cache, or nothing" {
  lister
  # a list that is slow even when completing
  sed -i.bak 's/|| anfs_list_completing || sleep/|| sleep/' "$LISTER"
  mkdir -p "${CACHE%/*}"
  printf 'old\x1fstale\n' > "$CACHE"
  touch -t 202001010000 "$CACHE"
  local start="$EPOCHSECONDS"
  SLOW=8 run "$LISTER" __complete device list --status=
  [ "$output" = "--status=stale" ]
  (( EPOCHSECONDS - start < 5 ))
  rm -f "$CACHE"
  start="$EPOCHSECONDS"
  SLOW=8 run "$LISTER" __complete device list ""
  [ -z "$output" ]
  (( EPOCHSECONDS - start < 5 ))
}

@test "lists: completion never runs a list not named list (it may change things): its last run's rows" {
  lister
  run "$LISTER" __complete device check --status=
  [ -z "$output" ]
  [ ! -e "$BATS_TEST_TMPDIR/runs" ]
  "$LISTER" device check > /dev/null
  run "$LISTER" __complete device check --status=
  [ "$output" = "--status=ok" ]
}

@test "lists: a cache under bats outside the test's directories is never read or written" {
  lister
  export XDG_CACHE_HOME="$(mktemp -d)"
  run "$LISTER" device list
  [ ! -e "$XDG_CACHE_HOME/anfs" ]
  rm -rf "$XDG_CACHE_HOME"
}

@test "lists: a tool with a list says so in its zsh script, and anfs.zsh aliases it to noglob" {
  lister
  run "$LISTER" completion zsh
  [ "${lines[0]}" = "#compdef fleet" ]
  [[ "$output" == *$'\n# anfs: noglob\n'* ]]
  # a candidate that ends in =: no space after it
  [[ "$output" == *"compadd -S '' -a opens"* ]]
  run "$TOOL" completion zsh
  [[ "$output" != *"# anfs: noglob"* ]]
  run "$LISTER" completion bash
  [[ "$output" == *"quote them in bash"* && "$output" == *"compopt -o nospace"* ]]
  command -v zsh >/dev/null || skip "no zsh"
  local fp="$BATS_TEST_TMPDIR/fpath" bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$fp" "$bin"
  "$LISTER" completion zsh > "$fp/_fleet"
  "$TOOL" completion zsh > "$fp/_demo"
  printf '#!/bin/sh\n' > "$bin/anfs"
  chmod +x "$bin/anfs"
  run env PATH="$bin:$PATH" _PPM_FPATH="$fp" zsh -f -c "source '$BATS_TEST_DIRNAME/../home/.config/zsh/20-tools/anfs.zsh'; _anfs_noglob; alias fleet; alias demo || echo 'no demo'; print -r -- \${#precmd_functions}"
  [ "${lines[0]}" = "fleet='noglob fleet'" ]
  [ "${lines[1]}" = "no demo" ]
  [ "${lines[2]}" = 0 ]
}

@test "lists: sourcing anfs.sh (and anfs/iso's iso.sh) again in zsh, with the noglob aliases set, still parses" {
  command -v zsh >/dev/null || skip "no zsh"
  local bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bin"
  printf '#!/bin/sh\n' > "$bin/anfs"
  printf '#!/bin/sh\n' > "$bin/iso"
  chmod +x "$bin/anfs" "$bin/iso"
  # the rc files sourced again (zsrc, ppm install's reload) after the first prompt made the aliases
  run env PATH="$bin:$PATH" zsh -f -c "alias iso='noglob iso' anfs='noglob anfs' ll='ls -l'
    anfs_complete() { :; }
    source '$BATS_TEST_DIRNAME/../home/.config/sh/10-lib/anfs.sh' &&
      source '$BATS_TEST_DIRNAME/../../iso/home/.config/sh/20-tools/iso.sh' && whence -w iso anfs; alias ll"
  [ "$status" -eq 0 ]
  [[ "$output" != *"parse error"* ]]
  [ "${lines[0]}" = "iso: function" ]
  [ "${lines[1]}" = "anfs: function" ]
  [ "${lines[2]}" = "ll='ls -l'" ]
}

@test "lists: bash completion reads --status=ad whole, and answers past the =" {
  lister
  export PATH="$BATS_TEST_TMPDIR:$PATH"
  "$LISTER" device list > /dev/null
  run bash -c "$("$LISTER" completion bash)"'
    COMP_LINE="fleet device ls --status=ad" COMP_POINT=${#COMP_LINE}
    COMP_WORDS=(fleet device ls --status = ad) COMP_CWORD=5
    _fleet_complete; printf "%s\n" "${COMPREPLY[@]}"'
  [ "$output" = $'adopted' ]
  run bash -c "$("$LISTER" completion bash)"'
    COMP_LINE="fleet device ls --sta" COMP_POINT=${#COMP_LINE}
    COMP_WORDS=(fleet device ls --sta) COMP_CWORD=3
    _fleet_complete; printf "%s\n" "${COMPREPLY[@]}"'
  [ "$output" = $'--status=' ]
}

# Every tool's list (a command named list, or <group> list) declares --table: it takes the list
# flags, and nothing of its own filters.
@test "every core tool's list command declares --table" {
  anfs_home
  local root="$BATS_TEST_DIRNAME/../.." f l name bad=""
  export _PMM_SOCK_DIR="$BATS_TEST_TMPDIR/pmm-sock"
  printf 'organizations:\n  anfs:\n    sources:\n      kernel: {origin: "%s"}\n' "$(cd "$root/.." && pwd)" > "$HOME/.config/anfs/machine.yml"
  core_libs "$root"
  for f in "$root"/*/home/.local/bin/*; do
    [[ -x "$f" ]] && grep -q 'cli_dispatch' "$f" || continue
    local -A tables=()
    while IFS=$'\t' read -r -d '' name _; do tables[$name]=1; done < <("$f" __tables 2>/dev/null)
    while IFS=$'\t' read -r -d '' name _; do
      [[ "$name" == list || "$name" == *" list" ]] || continue
      [[ -n "${tables[$name]:-}" ]] || bad+="${f##*/} $name: no --table"$'\n'
    done < <("$f" __summaries)
    unset tables
  done
  [ -z "$bad" ] || { printf '%s' "$bad"; false; }
}

# Every tool's detail view (a command named show or info, or <group> show|info; a status that is
# not a --table) declares --detail (lib/anfs/detail.sh), or --detail text (exempt: a document as
# written, a check).
@test "every core tool's show, info and one-object status declares --detail" {
  anfs_home
  local root="$BATS_TEST_DIRNAME/../.." f l name bad="" key
  export _PMM_SOCK_DIR="$BATS_TEST_TMPDIR/pmm-sock"
  printf 'organizations:\n  anfs:\n    sources:\n      kernel: {origin: "%s"}\n' "$(cd "$root/.." && pwd)" > "$HOME/.config/anfs/machine.yml"
  core_libs "$root"
  for f in "$root"/*/home/.local/bin/*; do
    [[ -x "$f" ]] && grep -q 'cli_dispatch' "$f" || continue
    local -A tables=() details=()
    while IFS=$'\t' read -r -d '' name _; do tables[$name]=1; done < <("$f" __tables 2>/dev/null)
    while IFS=$'\t' read -r -d '' name _; do details[$name]=1; done < <("$f" __details 2>/dev/null)
    while IFS=$'\t' read -r -d '' name _; do
      [[ "$name" =~ (^|\ )(show|info|status)$ ]] || continue
      [[ -z "${tables[$name]:-}" ]] || continue
      key="${f##*/}:${name// /_}"
      [[ -n "${details[$name]:-}" ]] || bad+="$key: no --detail"$'\n'
    done < <("$f" __summaries)
    unset tables details
  done
  [ -z "$bad" ] || { printf '%s' "$bad"; false; }
}
