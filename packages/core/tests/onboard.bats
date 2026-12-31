#!/usr/bin/env bats
# anfs setup (lib/anfs/onboard.sh, lib/ppm/onboard.sh): the runner, with the real anfs and ppm
# commands in a temp $HOME. The steps come from a fixture source (demo) whose packages declare
# them the way any package does; `ppm install` is stubbed (it records the package as installed and
# records nothing else), `ppm __onboard` is the real one. No network.
# The steps real packages bring (git, ssh, secrets) are tested where they live, in the stack repo.
# Run: bats packages/core/tests/

load not
load distro

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_PACKAGE_ROOT ZDOTDIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  # core's directory is this checkout (no source core in the temp HOME): anfs's own steps
  export _ANFS_CORE_DIR="$(cd "$packages/.." && pwd)"

  export HOME="$BATS_TEST_TMPDIR/home"
  ST="$HOME/stub-state"
  SOURCES="$HOME/.local/share/anfs/sources"
  INSTALLED="$HOME/.local/state/anfs/tools/ppm/installed"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$ST" "$tools" "$SOURCES" "$INSTALLED/anfs"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  ln -s "$(cd "$packages/../distro/lib/ppm" && pwd)" "$HOME/.local/lib/ppm"

  # Only bash (the floor) and yq from wherever they are; the rest from the system dirs
  for t in bash yq; do ln -s "$(command -v "$t")" "$tools/$t"; done
  # ppm puts Homebrew on PATH when brew is not there (brew_env), and with it whatever is
  # installed: a brew that is found keeps the PATH as it is
  printf '#!/bin/sh\nexit 0\n' > "$tools/brew"
  chmod +x "$tools/brew"
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"

  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ANFS_JSON
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_NOSYSTEM=1

  # demo, the tool's own list's organisation (a lower layer: not the person's own repo), its
  # default source checked out at sources/demo/anfs; the machine's list is empty
  # (ANFS_GITHUB: nothing reaches the network)
  export _ANFS_MACHINE_DEFAULT="$BATS_TEST_TMPDIR/machine.yml" ANFS_GITHUB="file://$BATS_TEST_TMPDIR/nowhere"
  printf 'organizations:\n  demo: {resolve: auto}\n' > "$_ANFS_MACHINE_DEFAULT"
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
  # The shell row reads the login shell of whoever runs the tests: say its package is installed
  for t in bash zsh fish sh dash; do touch "$INSTALLED/anfs/$t.yml"; done

  # a repo started here is named for this machine's user (--repo-name's default): never user
  ME=$(id -un)
  USER_REPO="$SOURCES/$ME/anfs"
  PPMLOG="$ST/ppm.log"
  : > "$PPMLOG"

  # ppm: the real one for the plumbing; install only records
  cat > "$HOME/.local/bin/ppm" <<SH
#!/usr/bin/env bash
# the plumbing, and the declarations the kinds register reads (lib/anfs/kinds.sh): the real one
if [ "\$1" = __onboard ] || [ "\$1 \$2" = "list --meta" ]; then exec "$packages/../distro/bin/ppm" "\$@"; fi
echo "\$*" >> "$PPMLOG"
# ppm's own options before the command (stm install runs ppm -q install)
while [ "\${1#-}" != "\$1" ]; do shift; done
# list --json: what install recorded, the way ppm lists it (stm install reads it back after an
# install, and a package not there is failed: anfs-p81v)
if [ "\$1" = list ]; then
  case " \$* " in *" --json "*) ;; *) exit 0 ;; esac
  sep=""; printf '['
  for f in "$INSTALLED"/*/*.yml; do
    [ -f "\$f" ] || continue
    p="\${f#"$INSTALLED"/}"; printf '%s{"package":"%s","status":"installed"}' "\$sep" "\${p%.yml}"; sep=,
  done
  echo ']'
  exit 0
fi
[ "\$1" = install ] || exit 0
shift
by=""
for arg in "\$@"; do
  [ "\$by" != next ] || { by="\$arg"; continue; }
  case "\$arg" in --by) by=next; continue ;; -*) continue ;; esac
  mkdir -p "$INSTALLED/\${arg%%/*}"
  touch "$INSTALLED/\$arg.yml"
done
SH
  chmod +x "$HOME/.local/bin/ppm"
  stub_distro

  # demo/alpha: one step before repo and one after it, which reads what the first one found
  package alpha <<'YML'
version: 0.1.0
onboard:
  offer: "Alpha, the first one"
  steps:
    - name: first
      summary: Pick a color
      before: [repo]
      questions:
        - name: color
          prompt: Your color
          check: '^[a-z]+$'
    - name: last-one
      after: [repo]
YML
  cat > "$SOURCES/demo/anfs/packages/alpha/install.sh" <<'SH'
onboard_first_detect() {
  [[ -f "$HOME/first.done" ]] || { onboard_detail "no color yet"; return 1; }
  onboard_set color "$(cat "$HOME/first.done")"
  onboard_detail "color $(cat "$HOME/first.done")"
}
onboard_first() {
  ! onboard_first_detect || return 0
  onboard_ask color "Your color"
  echo "$REPLY" > "$HOME/first.done"
  onboard_first_detect
}
onboard_last_one_detect() {
  onboard_detail "saw $(onboard_get color), repo $(onboard_user_repo)"
  [[ -f "$HOME/last.done" ]]
}
onboard_last_one() {
  ! onboard_last_one_detect || return 0
  onboard_propose "Finish" || return 1
  touch "$HOME/last.done"
  onboard_last_one_detect
}
SH

  # demo/beta: a step that places itself between alpha's first and repo
  package beta <<'YML'
version: 0.1.0
onboard:
  offer: "Beta"
  steps:
    - name: mid
      after: [first, not-a-step]
      before: [repo]
YML
  cat > "$SOURCES/demo/anfs/packages/beta/install.sh" <<'SH'
onboard_mid_detect() { onboard_state optional; onboard_detail "up to you"; return 1; }
onboard_mid() { onboard_mid_detect; }
SH

  # demo/gamma: declared questions of every kind; choices and a default from commands
  package gamma <<'YML'
version: 0.1.0
onboard:
  offer: "Gamma"
  steps:
    - name: pick
      questions:
        - name: flavor
          type: select
          prompt: A flavor
          choices: {run: [flavors]}
          default: {run: [flavor-now]}
        - name: toppings
          type: multi
          prompt: Toppings
          choices: [nuts, "fudge: hot fudge", sprinkles]
          default: [fudge]
        - name: cone
          type: confirm
          prompt: In a cone
          default: false
        - name: why
          prompt: Why
          when: {flavor: other}
        - name: later
          prompt: Asked by the step only
          collect: false
        - name: token
          prompt: Your token
          secret: true
          when: {cone: "yes"}
        - name: shop
          prompt: The shop
          default: "{user}-dev"
YML
  cat > "$SOURCES/demo/anfs/packages/gamma/install.sh" <<'SH'
onboard_pick_detect() {
  [[ -f "$HOME/pick.done" ]] || { onboard_detail "nothing picked"; return 1; }
  onboard_detail "$(cat "$HOME/pick.done")"
}
onboard_pick() {
  ! onboard_pick_detect || return 0
  printf '%s|%s|%s|%s|%s\n' "$(onboard_opt flavor)" "$(onboard_opt toppings)" "$(onboard_opt cone)" "$(onboard_opt why)" "$(onboard_opt later)" > "$HOME/pick.done"
  onboard_pick_detect
}
SH
  printf '#!/bin/sh\nprintf "vanilla\\tthe plain one\\nmint\\nother\\n"\n' > "$HOME/.local/bin/flavors"
  printf '#!/bin/sh\necho mint\n' > "$HOME/.local/bin/flavor-now"
  chmod +x "$HOME/.local/bin/flavors" "$HOME/.local/bin/flavor-now"

  # demo/delta: a step whose answer is a package to install (installs: true); demo/epsilon, that
  # package, brings a step of its own
  package delta <<'YML'
version: 0.1.0
onboard:
  steps:
    - name: store
      questions:
        - name: store
          type: select
          prompt: Where to keep things
          choices: ["demo/epsilon: the e store", "demo/zeta: the z store"]
          installs: true
YML
  cat > "$SOURCES/demo/anfs/packages/delta/install.sh" <<'SH'
onboard_store_detect() {
  [[ -n "$(compgen -G "$HOME/.local/state/anfs/tools/ppm/installed/demo/[ez]*.yml")" ]] || { onboard_detail "no store"; return 1; }
  onboard_detail "a store"
}
onboard_store() { onboard_store_detect; }
SH
  package epsilon <<'YML'
version: 0.1.0
onboard:
  steps:
    - name: account
      questions:
        - name: acct
          prompt: Your account
YML
  cat > "$SOURCES/demo/anfs/packages/epsilon/install.sh" <<'SH'
onboard_account_detect() {
  [[ -f "$HOME/acct.done" ]] || { onboard_detail "no account"; return 1; }
  onboard_detail "account $(cat "$HOME/acct.done")"
}
onboard_account() {
  ! onboard_account_detect || return 0
  onboard_opt acct > "$HOME/acct.done"
  onboard_account_detect
}
SH

  # demo/plain: a package that takes no part
  package plain <<'YML'
version: 0.1.0
YML
}

package() {
  mkdir -p "$SOURCES/demo/anfs/packages/$1"
  cat > "$SOURCES/demo/anfs/packages/$1/package.yml"
}

onboard() { run "$ANFS" setup --steps "$@" </dev/null; }

# One column of a step's row: 2 package, 3 state, 4 detail
col() { awk -F'\t' -v s="$1" -v c="$2" '$1 == s { print $c }' <<< "$output"; }
state() { col "$1" 3; }
# The steps in the order the table lists them
order() { awk -F'\t' 'NF >= 3 && $3 ~ /^(ok|todo|optional|skip|n\/a)$/ { printf "%s ", $1 }' <<< "$output"; }

@test "--check on a bare home: what is on offer, the repo to do, nothing run or changed" {
  onboard --check
  [ "$status" -eq 1 ]
  [ "$(state packages)" = optional ]
  [[ "$(col packages 4)" == "on offer: demo/alpha demo/beta demo/gamma (--install)" ]]
  [ "$(state repo)" = todo ]
  [ "$(order)" = "shell packages repo " ]
  [ ! -s "$PPMLOG" ]
  [ ! -e "$USER_REPO" ]
}

# login_shell <path>: the login shell's lookup (dscl on macOS, getent elsewhere) says <path>
login_shell() {
  printf '#!/bin/sh\necho "UserShell: %s"\n' "$1" > "$BATS_TEST_TMPDIR/tools/dscl"
  printf '#!/bin/sh\necho "me:x:1:1::/home/me:%s"\n' "$1" > "$BATS_TEST_TMPDIR/tools/getent"
  chmod +x "$BATS_TEST_TMPDIR/tools/dscl" "$BATS_TEST_TMPDIR/tools/getent"
}

@test "--check's shell row: under a package root the shell's package carries no rc, so it names anfs's line until the home's rc has it (anfs-u2r9o)" {
  login_shell /bin/zsh
  # the packages linked into the home: the shell's package carries the line
  ANFS_PACKAGE_ROOT="$HOME" onboard --check
  [ "$(state shell)" = ok ] && [ "$(col shell 4)" = zsh ] || { echo "$output"; false; }
  # under a package root (a new machine's): the home's rc is the person's, with no line yet
  mkdir -p "$HOME/root"
  ANFS_PACKAGE_ROOT="$HOME/root" onboard --check
  [ "$(state shell)" = todo ] || { echo "$output"; false; }
  [ "$(col shell 4)" = 'zsh: no rc has anfs'"'"'s line: add eval "$(anfs shell init zsh)" to ~/.zshrc' ] || { echo "$output"; false; }
  # a commented line is not the line; the line is
  printf '# eval "$(anfs shell init zsh)"\n' > "$HOME/.zshrc"
  ANFS_PACKAGE_ROOT="$HOME/root" onboard --check
  [ "$(state shell)" = todo ]
  printf 'eval "$(anfs shell init zsh)"\n' >> "$HOME/.zshrc"
  ANFS_PACKAGE_ROOT="$HOME/root" onboard --check
  [ "$(state shell)" = ok ] && [ "$(col shell 4)" = "zsh (~/.zshrc has anfs's line)" ] || { echo "$output"; false; }
  # bash's rc, and a home with no package for the shell: ppm install, or the line
  login_shell /bin/bash
  ANFS_PACKAGE_ROOT="$HOME/root" onboard --check
  [ "$(col shell 4)" = 'bash: no rc has anfs'"'"'s line: add eval "$(anfs shell init bash)" to ~/.bashrc' ] || { echo "$output"; false; }
  rm "$INSTALLED/anfs/bash.yml"
  ANFS_PACKAGE_ROOT="$HOME" onboard --check
  [ "$(col shell 4)" = 'no package installed for bash (ppm install bash, or eval "$(anfs shell init bash)" in your rc)' ] || { echo "$output"; false; }
}

@test "an installed package's steps join the walk, ordered by before and after" {
  onboard -y --install all --color red --repo local
  [ "$status" -eq 0 ]
  grep -qx "install --by manual demo/alpha demo/beta demo/gamma" "$PPMLOG"
  # The steps of what was just installed ran in this same walk
  [ "$(order)" = "shell packages first mid repo last-one pick " ]
  [ "$(col first 2)" = demo/alpha ]
  [ "$(col mid 2)" = demo/beta ]
  [ "$(cat "$HOME/first.done")" = red ]
  [ -f "$HOME/last.done" ]
}

@test "what one step finds, a later one reads; and anfs's repo is there for those after it" {
  onboard -y --install alpha --color red --repo local
  [ "$status" -eq 0 ]
  [ "$(col last-one 4)" = "saw red, repo $USER_REPO" ]
  [ "$(state packages)" = optional ]      # beta is still on offer: not something to do
}

@test "an option is known before the package that declares it is installed" {
  onboard -y --install alpha --color red first
  [ "$(cat "$HOME/first.done")" = red ]
}

@test "an option no package declares is a usage error" {
  onboard -y --no-such-thing mint
  [ "$status" -eq 64 ]
}

@test "-y alone installs nothing that is on offer" {
  onboard -y --repo local
  [ "$status" -eq 0 ]
  not grep -q "^install demo/" "$PPMLOG"
  [ "$(order)" = "shell packages repo " ]
}

@test "a step's question no option answered ends the walk as a usage error" {
  onboard -y --install alpha --repo local
  [ "$status" -eq 64 ]
  [[ "$output" == *"--color"* ]]
  [ ! -e "$HOME/first.done" ]
  [ ! -e "$USER_REPO" ]                   # the walk stopped before repo
}

@test "named steps: only those change anything, the others are still looked at" {
  touch "$INSTALLED/demo/alpha.yml" 2>/dev/null || { mkdir -p "$INSTALLED/demo"; touch "$INSTALLED/demo/alpha.yml"; }
  echo blue > "$HOME/first.done"
  onboard -y --repo local last-one
  [ "$status" -eq 1 ]                     # repo was not named, so it is still to do
  [ -f "$HOME/last.done" ]
  [ "$(col last-one 4)" = "saw blue, repo " ]
  [ ! -e "$USER_REPO" ]
}

@test "a rerun does nothing" {
  onboard -y --install alpha --color red --repo local
  [ "$status" -eq 0 ]
  cp "$PPMLOG" "$ST/ppm.before"
  onboard -y
  [ "$status" -eq 0 ]
  cmp "$PPMLOG" "$ST/ppm.before"
  [ "$(git -C "$USER_REPO" rev-list --count HEAD)" = 1 ]
}

@test "repo: a local one is your organisation's own repo (sources/<you>/anfs), its declaration in it, listed first" {
  onboard -y --repo local repo
  [ "$status" -eq 0 ]
  [ -d "$USER_REPO/.git" ] && [ "$(yq -r .name "$USER_REPO/organization.yml")" = "$ME" ]
  # first in the machine's list, resolve: auto, priority 1; its origin the directory itself
  [ "$(yq -r '.organizations | to_entries | .[0] | .key + " " + .value.resolve + " " + (.value.priority | tostring) + " " + .value.sources.anfs.origin' "$HOME/.config/anfs/machine.yml")" = "$ME auto 1 $(cd -P "$USER_REPO" && pwd -P)" ]
  [ "$(readlink "$HOME/.config/anfs/organizations/$ME.yml")" = "$USER_REPO/organization.yml" ]
  not grep -q "^install" "$PPMLOG"
  [ "$(git -C "$USER_REPO" rev-list --count HEAD)" = 1 ]
  [ -z "$(git -C "$USER_REPO" status --porcelain)" ]
}

@test "repo: --repo <url> lists and clones one you have, and stows its core package" {
  local work="$ST/work"
  git init -q --bare "$ST/mine.git"
  git init -q "$work"
  mkdir -p "$work/packages/core/home/.config/anfs"
  echo "version: 0.1.0" > "$work/packages/core/package.yml"
  printf 'name: mine\nsources:\n  anfs: {origin: .anfs}\n' > "$work/organization.yml"
  git -C "$work" add -A
  git -C "$work" -c user.name=t -c user.email=t@t commit -q -m init
  git -C "$work" push -q "$ST/mine.git" HEAD

  onboard -y --repo "file://$ST/mine.git" repo
  [ "$status" -eq 0 ]
  # the organisation mine (the name it gives itself), its default source cloned at sources/mine/anfs
  [ -d "$SOURCES/mine/anfs/packages/core" ]
  grep -qx "install --by manual -f mine/core" "$PPMLOG"
  [ "$(col repo 4)" = "file://$ST/mine.git" ]
  [ "$(yq -r '.organizations.mine | .resolve + " " + (.priority | tostring) + " " + .sources.anfs.origin' "$HOME/.config/anfs/machine.yml")" = "auto 1 file://$ST/mine.git" ]
  [ "$(readlink "$HOME/.config/anfs/organizations/mine.yml")" = "$SOURCES/mine/anfs/organization.yml" ]
}

@test "no terminal and no options: the first question is a usage error naming its option" {
  onboard
  [ "$status" -eq 64 ]
  [[ "$output" == *"--repo"* ]]
}

@test "an unknown step is a usage error that lists the steps there are" {
  onboard nonsense
  [ "$status" -eq 64 ]
  [[ "$output" == *"'nonsense' is not a step (packages repo)"* ]]
}

@test "a declared step with no function says so" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/alpha.yml"
  echo "# nothing" > "$SOURCES/demo/anfs/packages/alpha/install.sh"
  onboard --check
  [ "$status" -eq 70 ]
  [[ "$output" == *"does not define onboard_first_detect"* ]]
}

@test "help lists the options the questions make, anfs's own too" {
  run "$ANFS" setup --steps --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"--color"*"Your color"* ]]
  # setup's own --install, which is the packages step's question too (anfs-01kgg)
  [[ "$output" == *"--install <PACKAGE>..."*"Packages to install too"*"all; ask: pick"* ]]
  # setup's own --repo, which is the repo step's question too
  [[ "$output" == *"--repo <REPO>"*"a git URL or a path"*"local, new,"*"skip"* ]]
  [[ "$output" == *"--toppings <TOPPINGS>...  Toppings (nuts, fudge, sprinkles)"* ]]
  [[ "$output" == *"--cone <YES|NO>"* ]]
  [[ "$output" == *"--later"* ]]
}

# --- declared questions ------------------------------------------------------------------------

@test "questions: -y takes each default, a command's too; when: and collect: false are not asked" {
  onboard -y --install gamma pick
  [ "$status" -eq 1 ]                     # repo was not named
  [ "$(state pick)" = ok ]
  [ "$(cat "$HOME/pick.done")" = "mint|fudge|no||" ]
}

@test "questions: an answer given is checked against the choices and the check" {
  onboard -y --install gamma --toppings bacon pick
  [ "$status" -eq 64 ]
  [[ "$output" == *"--toppings is not 'bacon' (one of: nuts, fudge, sprinkles)"* ]]
  onboard -y --install alpha --color "Not A Color" first
  [ "$status" -eq 64 ]
  onboard -y --repo bogus repo
  [ "$status" -eq 64 ]
  [ ! -e "$USER_REPO" ]
}

@test "questions: a person at a terminal is asked what is missing, again when it is refused" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/gamma.yml" "$INSTALLED/demo/alpha.yml"
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps pick first <<< $'Blue 2\nblue\n3\n1 3\ny\nwhy not\ns3cret\n'
  [ "$(state pick)" = ok ]
  [ "$(cat "$HOME/pick.done")" = "other|nuts sprinkles|yes|why not|" ]
  [ "$(cat "$HOME/first.done")" = blue ]
  # a command's choice "value<TAB>label" shows its label, a lone value itself
  [[ "$output" == *"  1) the plain one"*"  2) mint"* ]]
  [[ "$output" == *"Choice [2]: "* ]]
  [[ "$output" == *"'Blue 2' is not an answer this takes"* ]]
}

@test "questions: -i asks only what the steps lack, not every option (cli_cmd --asks)" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/alpha.yml"
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps -i first <<< 'teal'
  [ "$(state first)" = ok ]
  [ "$(cat "$HOME/first.done")" = teal ]
  [[ "$output" != *"(PACKAGE)"* ]]
  run "$ANFS" setup --steps -i first < /dev/null
  [ "$status" -eq 77 ]
}

@test "repo: --repo url takes --repo-url; --repo skip leaves it" {
  onboard -y --repo skip repo
  [ "$status" -eq 0 ]
  [ "$(state repo)" = skip ]
  git init -q --bare "$ST/mine.git"
  onboard -y --repo url --repo-url "file://$ST/mine.git" repo
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -d "$SOURCES/mine/anfs/.git" ] && [ ! -e "$SOURCES/user" ]   # its repo's name
}

@test "installs: the answer is a package, installed with the person's claim; its steps join the walk" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/delta.yml"
  onboard -y --repo skip --store demo/epsilon --acct ada
  [ "$status" -eq 0 ]
  grep -qx "install --by manual demo/epsilon" "$PPMLOG"
  [ "$(order)" = "shell packages repo store account " ]
  [ "$(col account 4)" = "account ada" ]
  cp "$PPMLOG" "$ST/ppm.before"
  onboard -y --repo skip --store demo/epsilon
  cmp "$PPMLOG" "$ST/ppm.before"           # done: nothing installed again
}

# --- collect, then apply -----------------------------------------------------------------------

ANSWERS_DEFAULT() { printf '%s\n' "$HOME/.config/anfs/answers.yml"; }
answer() { yq -r ".answers[\"$1\"] | select(kind == \"seq\") |= join(\" \")" "${2:-$(ANSWERS_DEFAULT)}"; }

@test "--collect -y: every question of the steps in play, the defaults written; nothing done to the machine" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/gamma.yml"
  onboard --collect -y
  [ "$status" -eq 0 ]
  [ -f "$(ANSWERS_DEFAULT)" ]
  [ "$(answer repo)" = local ]
  [ "$(answer flavor)" = mint ]
  [ "$(answer toppings)" = fudge ]
  [ "$(answer cone)" = no ]
  [ "$(answer shop)" = "$(id -un)-dev" ]                                   # {user}
  [ "$(yq -r '.answers | has("later")' "$(ANSWERS_DEFAULT)")" = false ]   # collect: false
  [ "$(yq -r '.answers | has("why")' "$(ANSWERS_DEFAULT)")" = false ]     # when: not met
  [[ "$output" == *"Saved 5 answers to ~/.config/anfs/answers.yml"* ]]
  [[ "$output" == *"Nothing on this computer was changed."* ]]
  [[ "$output" == *"next: anfs setup --answers ~/.config/anfs/answers.yml"* ]]
  [ ! -s "$PPMLOG" ]
  [ ! -e "$USER_REPO" ]
  [ ! -e "$HOME/pick.done" ]
  [ "$(stat -f %Lp "$(ANSWERS_DEFAULT)" 2>/dev/null || stat -c %a "$(ANSWERS_DEFAULT)")" = 600 ]
}

@test "--collect at a terminal: asked, a pick's own steps join (not installed), -o elsewhere" {
  # packages (a power question: --install ask): alpha (its first step asks color); repo: url; repo-url
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --install ask -o "$ST/a.yml" <<< $'demo/alpha\nred\n3\nfile:///x/mine.git'
  [ "$status" -eq 0 ]
  [ "$(answer install "$ST/a.yml")" = demo/alpha ]
  [ "$(answer repo "$ST/a.yml")" = url ]
  [ "$(answer repo-url "$ST/a.yml")" = file:///x/mine.git ]
  [ "$(answer color "$ST/a.yml")" = red ]
  [ ! -s "$PPMLOG" ]                       # alpha was not installed
  [ ! -e "$(ANSWERS_DEFAULT)" ]
}

@test "--collect: a step already done is not asked, and said; --fresh asks it anyway" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/alpha.yml"
  echo blue > "$HOME/first.done"
  onboard --collect -y --repo skip
  [[ "$output" == *"Already set up: Pick a color (color blue)"* ]]
  [ "$(yq -r '.answers | has("color")' "$(ANSWERS_DEFAULT)")" = false ]
  [ "$(yq -r '.done | join(" ")' "$(ANSWERS_DEFAULT)")" = first ]
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --fresh -y --repo skip
  [ "$status" -eq 0 ]
  [ "$(yq -r '.answers | has("color")' "$(ANSWERS_DEFAULT)")" = false ]  # no default, -y: none
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --fresh --repo skip --install demo/alpha <<< $'green\ny'
  [ "$(answer color)" = green ]
}

@test "--answers: applied as if typed, the line's options win; unattended with -y" {
  mkdir -p "$ST"
  cat > "$ST/a.yml" <<'YML'
answers:
  install: [demo/alpha]
  repo: local
  color: red
  nonsense: 1
YML
  onboard --answers "$ST/a.yml" -y --color teal
  [ "$status" -eq 0 ]
  grep -qx "install --by manual demo/alpha" "$PPMLOG"
  [ "$(cat "$HOME/first.done")" = teal ]
  [ -d "$USER_REPO/.git" ]
  [[ "$output" == *"'nonsense' is no question here; left out"* ]]
}

@test "--answers -i: asked only what the file lacks" {
  printf 'answers:\n  install: [demo/alpha]\n  repo: skip\n' > "$ST/a.yml"
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --answers "$ST/a.yml" -i first repo <<< 'olive'
  [ "$(cat "$HOME/first.done")" = olive ]
  [ "$(state repo)" = skip ]
  [[ "$output" != *"Your own repo"*"Choice"* ]]
}

@test "collect, then apply: the answers --collect wrote are what --answers -y does" {
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --install ask <<< $'demo/alpha\nred\n1'
  [ "$status" -eq 0 ]
  [ ! -s "$PPMLOG" ]
  onboard --answers "$(ANSWERS_DEFAULT)" -y
  [ "$status" -eq 0 ]
  grep -qx "install --by manual demo/alpha" "$PPMLOG"
  [ "$(cat "$HOME/first.done")" = red ]
  [ -d "$USER_REPO/.git" ]
}

@test "--collect: no terminal and no -y is 77; -o, --fresh without it and a missing file are refused" {
  onboard --collect
  [ "$status" -eq 77 ]
  [ ! -e "$(ANSWERS_DEFAULT)" ]
  onboard -o x.yml
  [ "$status" -eq 64 ]
  onboard --fresh
  [ "$status" -eq 64 ]
  onboard --answers "$ST/none.yml" -y
  [ "$status" -eq 66 ]
}

@test "--collect replaces the file only when told: -y, or a yes at the terminal" {
  onboard --collect -y --repo skip
  echo "# mine" >> "$(ANSWERS_DEFAULT)"
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --repo skip <<< $'\nn'
  [ "$status" -eq 1 ]
  grep -q "# mine" "$(ANSWERS_DEFAULT)"
  onboard --collect -y --repo local
  [ "$(answer repo)" = local ]
}

@test "--collect: a secret is asked hidden and never written; the file says it was left out" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/gamma.yml"
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --repo skip pick <<< $'\n\ny\nhunter2\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Your token (hidden): "* ]]
  [[ "$output" != *hunter2* ]]
  not grep -q hunter2 "$(ANSWERS_DEFAULT)"
  [ "$(yq -r '.left_out | join(" ")' "$(ANSWERS_DEFAULT)")" = token ]
  [ "$(answer cone)" = yes ]
}

# --- profiles ----------------------------------------------------------------------------------

profiles() {
  mkdir -p "$SOURCES/demo/anfs/stacks/onboard-small" "$SOURCES/demo/anfs/stacks/onboard-big"
  printf 'version: 0.1.0\ndescription: "Small"\npackages: [demo/alpha]\n' > "$SOURCES/demo/anfs/stacks/onboard-small/stack.yml"
  printf 'version: 0.1.0\ndescription: "Big"\npackages: [demo/alpha, gamma]\n' > "$SOURCES/demo/anfs/stacks/onboard-big/stack.yml"
}

@test "profile: no source has one, no question and no row" {
  onboard --check
  [[ "$output" != *profile* ]]
}

@test "profile: --profile ask, the first question of --collect, by description; its packages' steps are asked, nothing installed" {
  profiles
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --profile ask -o "$ST/a.yml" <<< $'1\nred\n\n\n\n\n4\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Which setup do you want?"*"1) Big"*"2) Small"*"3) Only what is installed already"* ]]
  [[ "$output" != *"demo/onboard-"* ]]
  [ "$(answer profile "$ST/a.yml")" = demo/onboard-big ]
  [ "$(answer color "$ST/a.yml")" = red ]
  [ "$(answer flavor "$ST/a.yml")" = mint ]
  [ ! -s "$PPMLOG" ]
  onboard --collect -y -o "$ST/b.yml"
  [ "$(answer profile "$ST/b.yml")" = none ]
  [ "$(yq -r '.answers | has("color")' "$ST/b.yml")" = false ]
}

@test "profile: applied, the stack is installed (its packages claimed by it), then its steps run" {
  profiles
  onboard -y --profile onboard-small --color red --repo skip
  [ "$status" -eq 0 ]
  grep -q "install .*--by stack:demo/onboard-small.* demo/alpha" "$PPMLOG"
  [ "$(cat "$HOME/first.done")" = red ]
  [ "$(state profile)" = ok ]
  [ "$(order)" = "profile shell packages first repo last-one " ]
}

@test "profile: -y alone is none, the walk of what is installed; one no source has is refused" {
  profiles
  onboard -y --repo skip
  [ "$status" -eq 0 ]
  [ "$(state profile)" = skip ]
  [ ! -s "$PPMLOG" ]
  onboard -y --profile onboard-nope
  [ "$status" -eq 64 ]
}

@test "--collect with gum: the same questions through gum's pickers (stubbed), the same answers file" {
  profiles
  local q="$ST/gum.queue"
  printf '%s\n' "Small" "red" "Not now" > "$q"
  cat > "$BATS_TEST_TMPDIR/tools/gum" <<SH
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$ST/gum.log"
[ "\$1" != filter ] || cat > /dev/null
line=\$(head -n 1 "$q"); tail -n +2 "$q" > "$q.t"; mv "$q.t" "$q"
printf '%s\n' "\$line" | tr '|' '\n'
SH
  chmod +x "$BATS_TEST_TMPDIR/tools/gum"
  _ANFS_TEST_TERMINAL=1 _ANFS_TEST_GUM=1 run "$ANFS" setup --steps --collect --profile ask -o "$ST/a.yml" < /dev/null
  [ "$status" -eq 0 ]
  [ "$(answer profile "$ST/a.yml")" = demo/onboard-small ]
  [ "$(answer color "$ST/a.yml")" = red ]
  [ "$(answer repo "$ST/a.yml")" = skip ]
  # a named choice is shown by its label, the help after it; the question's help under the header
  grep -q "^choose --selected Only what is installed already --header Which setup do you want?" "$ST/gum.log"
  grep -q "^  The full setup suits most people" "$ST/gum.log"
  grep -q "^choose --selected On this computer for now — you can put it online later --header Where should your settings be kept?" "$ST/gum.log"
  not grep -q "Anything else to install" "$ST/gum.log"
  grep -q "^input --header Your color --value" "$ST/gum.log"
  [ ! -s "$PPMLOG" ]
}

# --- dependencies, and the dry run -------------------------------------------------------------

@test "--collect follows depends: a profile package's dependency brings its steps, asked first, once" {
  profiles
  mkdir -p "$SOURCES/demo/anfs/stacks/onboard-deps"
  printf 'version: 0.1.0\npackages: [demo/eta, demo/epsilon]\n' > "$SOURCES/demo/anfs/stacks/onboard-deps/stack.yml"
  package eta <<'YML'
version: 0.1.0
depends: [epsilon]
onboard:
  steps:
    - name: eta-step
      questions:
        - name: eta-q
          prompt: Eta's question
          default: e
YML
  onboard --collect -y -v --profile onboard-deps --acct ada --repo skip -o "$ST/a.yml"
  [ "$status" -eq 0 ]
  [ "$(yq -r '.answers | keys | join(" ")' "$ST/a.yml")" = "profile acct eta-q repo" ]
  [ "$(grep -c 'Your account' <<< "$output")" = 1 ]
  # a package's dependency that is no profile package is in play too
  printf 'version: 0.1.0\npackages: [demo/eta]\n' > "$SOURCES/demo/anfs/stacks/onboard-deps/stack.yml"
  onboard --collect -y --profile onboard-deps --acct ada --repo skip -o "$ST/b.yml"
  [ "$(yq -r '.answers | keys | join(" ")' "$ST/b.yml")" = "profile acct eta-q repo" ]
  [ ! -s "$PPMLOG" ]
}

@test "-n: what applying the answers would do, step by step, each install's claims; nothing done" {
  profiles
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/delta.yml"
  cat > "$ST/a.yml" <<'YML'
answers:
  profile: demo/onboard-big
  color: red
  flavor: mint
  cone: yes
  store: demo/epsilon
  repo: local
left_out: [token]
YML
  onboard --answers "$ST/a.yml" -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"would install the stack demo/onboard-big (stm install -y demo/onboard-big), claiming:"* ]]
  [[ "$output" == *"demo/alpha  by: stack:demo/onboard-big"*"demo/gamma  by: stack:demo/onboard-big"* ]]
  [[ "$output" == *"demo/alpha (not installed: installed first, then its steps run)"*"== first"*"color: red"* ]]
  [[ "$output" == *"== pick"*"flavor: mint"*"cone: yes"*"token: asked at apply (left out of the answers file)"*"shop: asked at apply (default: "* ]]
  [[ "$output" == *"== store"*"would install: ppm install --by manual demo/epsilon, claiming:"*"demo/epsilon  by: manual"* ]]
  [[ "$output" == *"== account"*"acct: asked at apply"* ]]
  [[ "$output" == *"== repo"*"would start your repo at"* ]]
  [[ "$output" == *"nothing done"* ]]
  [ ! -s "$PPMLOG" ]
  [ ! -e "$USER_REPO" ]
  [ -z "$(compgen -G "$HOME/*.done")" ]
  [ ! -e "$INSTALLED/demo/epsilon.yml" ]
  # -y: the defaults it would take
  onboard --answers "$ST/a.yml" -n -y
  [[ "$output" == *"shop: $(id -un)-dev (-y: the default)"* ]]
  [[ "$output" == *"next: anfs setup --answers "*" -y" ]]
}

@test "-n: a step already done says so; an answer it does not take is refused as applying refuses it" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/alpha.yml"
  echo blue > "$HOME/first.done"
  onboard -n --repo skip
  [ "$status" -eq 0 ]
  [[ "$output" == *"== first"*"done: color blue; nothing to do"* ]]
  [[ "$output" == *"== repo"*"skipped"* ]]
  rm "$HOME/first.done"
  onboard -n --color RED
  [ "$status" -eq 64 ]
  [ ! -e "$HOME/first.done" ]
}

@test "-n --json: the plan as JSON Lines (cli/09): its lines info, each step an item, the summary counting them" {
  mkdir -p "$INSTALLED/demo"
  touch "$INSTALLED/demo/alpha.yml"
  echo blue > "$HOME/first.done"
  run bash -c '"$1" setup -n --repo skip --json 2>/dev/null </dev/null' _ "$ANFS"
  [ "$status" -eq 0 ]
  # nothing but JSON on stdout, one object per line
  jq -e . <<< "$output" >/dev/null
  [ "$(jq -sr '[.[] | select(.item == "first")][0] | .status + " " + .detail' <<< "$output")" = "done color blue" ]
  [ "$(jq -sr '[.[] | select(.item == "repo")][0].status' <<< "$output")" = skipped ]
  jq -se 'any(.[]; .info // "" | startswith("== first"))' <<< "$output" >/dev/null
  # the summary last, counting the steps by status
  jq -se '.[-1] | (.summary | startswith("dry run:")) and .counts.done >= 1 and .exit == 0' <<< "$output" >/dev/null
  # the text is as it was: no item lines
  onboard -n --repo skip
  [[ "$output" != *'{"'* ]]
}

@test "-n is applying's: with --collect or --check it is a usage error" {
  onboard -n --collect -y
  [ "$status" -eq 64 ]
  onboard -n --check
  [ "$status" -eq 64 ]
}

# --- a newcomer's walk (setup/06-revisit, the UX pass) --------------------------------------------

# demo/theta: questions as a newcomer reads them: a topic per step, help under each question,
# named choices (a label shown, the value written), a multi with none
newcomer() {
  mkdir -p "$SOURCES/demo/anfs/stacks/onboard-full"
  printf 'version: 0.1.0\ndescription: "The full setup: about you and your things"\npackages: [demo/theta]\n' \
    > "$SOURCES/demo/anfs/stacks/onboard-full/stack.yml"
  package theta <<'YML'
version: 0.1.0
title: Theta
onboard:
  steps:
    - name: me
      topic: About you
      questions:
        - name: nick
          prompt: What should we call you?
          help: It is how you are greeted.
    - name: things
      topic: Your things
      questions:
        - name: pet
          type: select
          prompt: Which pet do you have?
          help: So we know who to feed.
          choices:
            - {value: cat, label: A cat, help: the usual}
            - {value: dog, label: A dog}
          default: cat
        - name: tools
          type: multi
          kind: PACKAGE
          prompt: Which tools do you use?
          help: We set up the ones you pick.
          choices: {run: [tools]}
          none: Neither (or not now)
YML
  printf '#!/bin/sh\nprintf "demo/hammer\\tHammer Pro\\ndemo/saw\\tSaw\\n"\n' > "$HOME/.local/bin/tools"
  chmod +x "$HOME/.local/bin/tools"
  printf 'onboard_me_detect() { return 1; }\nonboard_things_detect() { return 1; }\n' > "$SOURCES/demo/anfs/packages/theta/install.sh"
}

@test "newcomer: onboard-full unless --profile names one, never asked; the intro says it plainly, and that nothing changes" {
  newcomer
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --repo skip -o "$ST/a.yml" <<< $'Ada\n2\n2 3\n'
  [ "$status" -eq 0 ]
  [ "$(answer profile "$ST/a.yml")" = demo/onboard-full ]
  [[ "$output" != *"Which setup"* ]]
  [[ "${lines[0]}" == "Let's set up this computer for you." ]]
  [[ "${lines[1]}" == "The full setup: about you and your things." ]]
  [[ "$output" == *"in 2 parts: About you, Your things."* ]]
  [[ "$output" == *"Nothing on this computer changes now"* ]]
  [[ "$output" != *"demo/onboard-full"* ]]
  # -v: the profile's id too
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect -v -y --repo skip -o "$ST/b.yml"
  [[ "$output" == *"(demo/onboard-full; --profile picks another)"* ]]
  # --profile names another, and none is the walk of what is installed
  onboard --collect -y --profile none --repo skip -o "$ST/c.yml"
  [ "$(answer profile "$ST/c.yml")" = none ]
  [ "$(yq -r '.answers | has("nick")' "$ST/c.yml")" = false ]
  [ ! -s "$PPMLOG" ]
}

@test "newcomer: topics with progress, help under each question, choices by their labels, the values written" {
  newcomer
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --repo skip -o "$ST/a.yml" <<< $'Ada\n2\n2 3\n'
  [ "$status" -eq 0 ]
  [[ "$output" == *"About you (1 of 2)"*"What should we call you?"*"  It is how you are greeted."* ]]
  [[ "$output" == *"Your things (2 of 2)"*"  1) A cat — the usual"*"  2) A dog"* ]]
  [[ "$output" == *"  1) Hammer Pro"*"  2) Saw"*"  3) Neither (or not now)"* ]]
  [[ "$output" != *"1) demo/"* ]]
  [ "$(answer pet "$ST/a.yml")" = dog ]
  # none with other picks is no pick of its own
  [ "$(answer tools "$ST/a.yml")" = demo/saw ]
  # the answers said back as given: labels, not values
  [[ "$output" == *"Your answers"*"Which pet do you have? A dog"*"Which tools do you use? Saw"* ]]
  [[ "$output" == *"Saved 5 answers to ~/stub-state/a.yml (only you can read it)."* ]]
  [[ "$output" == *"next: anfs setup --answers ~/stub-state/a.yml"* ]]
  # a pick that is none of those shown is refused, and asked again
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect -y --repo skip --nick A --pet cat -o "$ST/b.yml" <<< ''
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --fresh --repo skip --nick A --pet cat -o "$ST/b.yml" <<< $'9\n3\ny\n'
  [[ "$output" == *"'9' is not an answer this takes: pick from the list"* ]]
  [ "$(answer tools "$ST/b.yml")" = none ]
}

@test "power questions: the extra packages are asked only with --install ask; --install names them" {
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --repo skip -o "$ST/a.yml" <<< ''
  [ "$status" -eq 0 ]
  [[ "$output" != *"Anything else to install"* ]]
  [ "$(yq -r '.answers | has("install")' "$ST/a.yml")" = false ]
  _ANFS_TEST_TERMINAL=1 run "$ANFS" setup --steps --collect --install ask --repo skip -o "$ST/b.yml" <<< $'1\nred\n'
  [[ "$output" == *"Anything else to install?"*"  1) alpha — Alpha, the first one"* ]]
  [ "$(answer install "$ST/b.yml")" = demo/alpha ]
  onboard --collect -y --install demo/alpha --color red --repo skip -o "$ST/c.yml"
  [ "$(answer install "$ST/c.yml")" = demo/alpha ]
  [ ! -s "$PPMLOG" ]
}
