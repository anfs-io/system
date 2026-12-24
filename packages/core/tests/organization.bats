#!/usr/bin/env bats
# `anfs organization` (lib/anfs/sources.sh's gitsrc_org_*, gitsrc_migrate; lib/anfs/rename.sh's
# relocation): machine.yml as add, remove, set write it, the merged view list
# and show read, the organization.* events, and migrate (user.yml and system.yml to
# machine.yml, flat checkouts to sources/<org>/<label> with every link and record after
# them). The real anfs in a temp HOME (every XDG directory in it); the tool's own list a temp one
# (ANFS_MACHINE_DEFAULT) and GitHub a directory of bare repos named as the origins (ANFS_GITHUB).
# Run: bats packages/core/tests/organization.bats

unset ANFS_WORK ANFS_WORK_SAID  # a person's ANFS_WORK never reaches a test (lib/anfs/work.sh)
unset ANFS_RUN ANFS_AS ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL ANFS_RECORD_HELD AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

bats_require_minimum_version 1.5.0

load not
load orgs

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  W=$(cd "$packages" && pwd)
  ANFS="$W/../distro/bin/anfs"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  S="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$tools" "$S"
  # the keepers a relocation has rewrite their own records (psm __relocate, pmm __relocate)
  for t in psm pmm; do ln -s "$W/$t/home/.local/bin/$t" "$HOME/.local/bin/$t"; done
  ln -s "$W/pmm/home/.local/lib/pmm" "$HOME/.local/lib/pmm"
  export ANFS_LIB="$(cd "$W/../distro/lib/anfs" && pwd)"
  for t in bash git yq perl; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON ANFS_TABLE COLUMNS PPM_STATE_HOME PSM_STATE_HOME PMM_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export PMM_SOCK_DIR="$T/pmm-sock"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  LIST="$HOME/.config/anfs/machine.yml"
  ODIR="$HOME/.config/anfs/organizations"
  ST="$XDG_STATE_HOME"
  # the tool's own list, in the shipped one's shape; anfs-io's repos, as GitHub names them
  export ANFS_MACHINE_DEFAULT="$T/default.yml"
  cat > "$ANFS_MACHINE_DEFAULT" <<'YML'
organizations:
  anfs:
    origin: anfs-io
    resolve: auto
    sources:
      kernel: {origin: system}
      extensions: {origin: stack}
YML
  export ORGS_REMOTES="$T/remotes"
  orgs_github
  printf 'organization.yml\tname: anfs\\nsources:\\n  anfs: {origin: .anfs}\\n  kernel: {origin: system}\\n  extensions: {origin: stack}\n' |
    remote anfs-io .anfs >/dev/null
  printf 'packages/core/package.yml\tversion: 0.1.0\n' | remote anfs-io system >/dev/null
  printf 'packages/git/package.yml\tversion: 0.1.0\n' | remote anfs-io stack >/dev/null
  # acme: an organisation whose .anfs declares one more source, tools
  printf 'organization.yml\tsources:\\n  anfs: {origin: .anfs}\\n  tools: {}\n' | remote acme .anfs >/dev/null
  printf 'packages/hammer/package.yml\tversion: 0.1.0\n' | remote acme tools >/dev/null
  # maxcole's .anfs calls itself roteoh
  printf 'organization.yml\tname: roteoh\\nsources:\\n  anfs: {origin: .anfs}\n' | remote maxcole .anfs >/dev/null
  # lgat-io's .anfs calls itself lgat; plain's declares no name (its name is its GitHub owner)
  printf 'organization.yml\tname: lgat\n' | remote lgat-io .anfs >/dev/null
  remote plain .anfs < /dev/null >/dev/null
}

A() { "$ANFS" "$@" </dev/null; }

# the events so far, one line each: type subject
evs() { cat "$ST"/anfs/events/machine/*.jsonl 2>/dev/null | yq -p json -r '(.type | sub("^io\\.anfs\\."; "")) + " " + .subject' | grep -v -e '^---$' -e '^ *$' || true; }
# the data of the last event of <type> on <subject>, as key=value lines in the event's order
evdata() {
  grep -h -F "\"type\":\"io.anfs.$1\",\"subject\":\"$2\"" "$ST"/anfs/events/machine/*.jsonl | tail -n 1 |
    yq -p json -r '.data | to_entries | .[] | .key + "=" + (.value | tostring)'
}

# --- add ----------------------------------------------------------------------------------------

@test "add: clones the .anfs at once, links its organization.yml, clones the sources it declares" {
  run A organization add acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"Added organisation acme"* ]]
  [ -d "$S/acme/anfs/.git" ]
  [ -d "$S/acme/tools/.git" ]
  [ -f "$S/acme/tools/packages/hammer/package.yml" ]
  [ -L "$ODIR/acme.yml" ]
  [ "$(readlink "$ODIR/acme.yml")" = "$S/acme/anfs/organization.yml" ]
  # origin is the name, so not written; resolve explicit, the default, not written either
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
  # the tools source is the organisation's (its layer org), not the machine's
  [ "$(yq -r '.organizations.acme.sources.tools.origin' <(A organization show acme --json))" = tools ]
}

@test "add: <origin> written only when it differs; --resolve and --priority" {
  run A organization add lgat lgat-io --resolve auto --priority 2
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.lgat' "$LIST")" = '{"origin":"lgat-io","resolve":"auto","priority":2}' ]
  [ -d "$S/lgat/anfs/.git" ]
  [ -L "$ODIR/lgat.yml" ]
  run A organization add acme acme
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
  run A organization add bad --resolve sometimes
  [ "$status" -eq 64 ]
  run A organization add bad --priority 0
  [ "$status" -eq 64 ]
  run A organization add local
  [ "$status" -eq 64 ]
  # the words the ui keeps at the top of its URLs (anfs-ky0g6): /admin, /help, /new, ...
  run A organization add admin
  [ "$status" -eq 64 ]
  [[ "$output" == *"a word the ui keeps: about, admin, commands"* ]]
  run A organization add help
  [ "$status" -eq 64 ]
  [ "$(yq -r '.organizations | has("admin") or has("help")' "$LIST")" = false ]
  run A organization add 'a/b'
  [ "$status" -eq 64 ]
}

@test "add: an organisation that calls itself otherwise is refused, its entry taken off again" {
  # maxcole's organization.yml says name: roteoh
  run A organization add maxcole
  [ "$status" -ne 0 ]
  [[ "$output" == *"calls itself 'roteoh'"* ]]
  [ "$(yq -r '.organizations | has("maxcole")' "$LIST")" = false ]
  [ ! -e "$ODIR/maxcole.yml" ]
  # named as it names itself, it is added
  run A organization add roteoh maxcole
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.roteoh' "$LIST")" = '{"origin":"maxcole"}' ]
  [ -L "$ODIR/roteoh.yml" ]
  # with no name: its GitHub owner is its name; no organization.yml, nothing linked
  run A organization add other plain
  [ "$status" -ne 0 ]
  [[ "$output" == *"calls itself 'plain'"* ]]
  [ "$(yq -r '.organizations | has("other")' "$LIST")" = false ]
  run A organization add plain
  [ "$status" -eq 0 ]
  [ -d "$S/plain/anfs/.git" ]
  [ ! -e "$ODIR/plain.yml" ]
}

@test "add: one already there is refused, the tool's own too; one repository is one organisation" {
  A organization add acme >/dev/null
  run A organization add acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"on this machine's list already"* ]]
  run A organization add anfs
  [ "$status" -ne 0 ]
  [[ "$output" == *"the tool's own"* ]]
  [ "$(yq -r '.organizations | has("anfs")' "$LIST")" = false ]
  run A organization add other acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"one repository is one source"* ]]
}

# --- remove -------------------------------------------------------------------------------------

@test "remove: the entry and its link go, the checkouts are left; the tool's own stays, an override of it goes" {
  A organization add acme >/dev/null
  run A organization remove -y acme
  [ "$status" -eq 0 ]
  [ "$(yq -r '.organizations | has("acme")' "$LIST")" = false ]
  [ ! -e "$ODIR/acme.yml" ]
  [ -d "$S/acme/anfs/.git" ] && [ -d "$S/acme/tools/.git" ]
  run A organization remove -y acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"no organisation 'acme'"* ]]
  # the tool's own: not removable; this machine's override of it is
  run A organization remove -y anfs
  [ "$status" -ne 0 ]
  [[ "$output" == *"the tool's own"* ]]
  A organization set anfs priority 5 >/dev/null
  [ "$(yq -o json -I0 '.organizations.anfs' "$LIST")" = '{"priority":5}' ]
  run A organization remove -y anfs
  [ "$status" -eq 0 ]
  [[ "$output" == *"override"* ]]
  [ "$(yq -r '.organizations | has("anfs")' "$LIST")" = false ]
  [ "$(A organization list --json | yq -p json -r '.[0].organization')" = anfs ]
}

# --- list ---------------------------------------------------------------------------------------

@test "list: priority first, then the machine's order, the tool's own last; --json typed" {
  org zeta
  org beta priority=2
  org alpha
  org gamma priority=1 ui=true
  run A organization list
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | cut -f1)" = "$(printf 'gamma\nbeta\nzeta\nalpha\nanfs')" ]
  run A organization list --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[].organization] | join(" ")' <<< "$output")" = "gamma beta zeta alpha anfs" ]
  [ "$(yq -p json -o json -I0 '.[0] | [.priority, .ui, .resolve, .layer, .origin]' <<< "$output")" = '[1,true,"explicit","machine","gamma"]' ]
  [ "$(yq -p json -o json -I0 '.[4] | [.priority, .ui, .resolve, .layer, .origin, .sources]' <<< "$output")" = '[null,false,"auto","default","anfs-io",["anfs","kernel","extensions"]]' ]
  # the tool's own with a priority of this machine's goes ahead of the unnumbered; a tie goes to
  # the machine's own
  A organization set anfs priority 1 >/dev/null
  [ "$(A organization list --json | yq -p json -r '[.[].organization] | join(" ")')" = "gamma anfs beta zeta alpha" ]
}

@test "list: none is said; --json []" {
  export ANFS_MACHINE_DEFAULT=
  run A organization list
  [ "$status" -eq 0 ]
  [ "$output" = "No organisations" ]
  [ "$(A organization list --json)" = '[]' ]
}

# --- show ---------------------------------------------------------------------------------------

@test "show: the merged view as YAML, each value's layer in a comment; one or all; unknown 69" {
  A organization add acme --priority 3 >/dev/null
  A organization set anfs ui true >/dev/null
  run A organization show acme
  [ "$status" -eq 0 ]
  cat > "$T/want" <<'Y'
organizations:
  acme:
    origin: acme  # implied
    resolve: explicit  # implied
    priority: 3  # machine
    ui: false  # implied
    sources:
      anfs:
        origin: .anfs  # org
        clone: true  # implied
      tools:
        origin: tools  # implied
        clone: true  # implied
Y
  diff <(printf '%s\n' "$output") "$T/want"
  run A organization show
  [ "$status" -eq 0 ]
  [[ "$output" == *"  anfs:"* && "$output" == *"  acme:"* ]]
  [[ "$output" == *"    origin: anfs-io  # default"* ]]
  [[ "$output" == *"    resolve: auto  # default"* ]]
  [[ "$output" == *"    ui: true  # machine"* ]]
  [[ "$output" == *"        origin: system  # default"* ]]
  # it is YAML: the comments are comments
  [ "$(yq -r '.organizations.anfs.sources.kernel.origin' <<< "$output")" = system ]
  run A organization show nope
  [ "$status" -eq 69 ]
}

@test "show --json: the same values typed, no comments" {
  A organization add acme --priority 3 --resolve auto >/dev/null
  run A organization show acme --json
  [ "$status" -eq 0 ]
  [[ "$output" != *"#"* ]]
  [ "$(yq -p json -o json -I0 '.organizations.acme | [.origin, .resolve, .priority, .ui]' <<< "$output")" = '["acme","auto",3,false]' ]
  [ "$(yq -p json -o json -I0 '.organizations.acme.sources' <<< "$output")" = '{"anfs":{"origin":".anfs","clone":true},"tools":{"origin":"tools","clone":true}}' ]
  run A organization show --json
  [ "$(yq -p json -r '.organizations | keys | join(" ")' <<< "$output")" = "acme anfs" ]
}

# --- set ----------------------------------------------------------------------------------------

@test "set: origin, resolve, priority, ui each; an empty value takes the key off" {
  org acme
  run A organization set acme origin acme-io
  [ "$status" -eq 0 ]
  [ "$(yq -r '.organizations.acme.origin' "$LIST")" = acme-io ]
  A organization set acme resolve auto >/dev/null
  A organization set acme priority 4 >/dev/null
  A organization set acme ui true >/dev/null
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{"origin":"acme-io","resolve":"auto","priority":4,"ui":true}' ]
  # the key's default, or empty, takes it off
  A organization set acme origin acme >/dev/null
  A organization set acme ui false >/dev/null
  A organization set acme priority '' >/dev/null
  A organization set acme resolve '' >/dev/null
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
}

@test "set: a bad key or value is 64; no such organisation 69" {
  org acme
  run A organization set acme resolve sometimes
  [ "$status" -eq 64 ]
  run A organization set acme priority first
  [ "$status" -eq 64 ]
  run A organization set acme ui yes
  [ "$status" -eq 64 ]
  run A organization set acme origin 'a/b'
  [ "$status" -eq 64 ]
  run A organization set acme url x
  [ "$status" -eq 64 ]
  run A organization set acme resolve
  [ "$status" -eq 64 ]
  run A organization set nope resolve auto
  [ "$status" -eq 69 ]
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
}

@test "set: the tool's own gets an override entry, pruned when emptied" {
  run A organization set anfs resolve explicit
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.anfs' "$LIST")" = '{"resolve":"explicit"}' ]
  [ "$(A organization show anfs --json | yq -p json -r '.organizations.anfs.resolve')" = explicit ]
  run A organization show anfs
  [[ "$output" == *"resolve: explicit  # machine"* ]]
  A organization set anfs resolve '' >/dev/null
  [ "$(yq -r '.organizations | has("anfs")' "$LIST")" = false ]
  [ "$(A organization show anfs --json | yq -p json -r '.organizations.anfs.resolve')" = auto ]
}

@test "set: the list is edited in place, through a link, its comments kept" {
  mkdir -p "$T/dotfiles"
  printf '# mine, kept\norganizations:\n  acme: {}  # the work one\n' > "$T/dotfiles/machine.yml"
  ln -sfn "$T/dotfiles/machine.yml" "$LIST"
  A organization set acme priority 2 >/dev/null
  [ -L "$LIST" ]
  grep -q '^# mine, kept' "$T/dotfiles/machine.yml"
  grep -q 'the work one' "$T/dotfiles/machine.yml"
  [ "$(yq -r '.organizations.acme.priority' "$T/dotfiles/machine.yml")" = 2 ]
}

# --- events -------------------------------------------------------------------------------------

@test "events: organization.added, changed (changed=, <k>_was), removed with their fields" {
  # the first run records the view and logs nothing
  A organization list >/dev/null
  [ -f "$ST/anfs/sources.view" ]
  [ -z "$(evs | grep '^organization\.')" ]
  A organization add acme --priority 2 >/dev/null
  evs | grep -qx 'organization.added acme'
  [ "$(evdata organization.added acme)" = "$(printf 'origin=acme\nresolve=explicit\npriority=2\nui=false\nlayer=machine\nrank=1')" ]
  evs | grep -qx 'source.added acme/anfs'
  A organization set acme resolve auto >/dev/null
  A organization set acme ui true >/dev/null
  [ "$(evdata organization.changed acme)" = "$(printf 'changed=ui\nui=true\nui_was=false')" ]
  A organization set acme priority '' >/dev/null
  [ "$(evdata organization.changed acme)" = "$(printf 'changed=priority\npriority=\npriority_was=2')" ]
  A organization set anfs priority 1 >/dev/null
  [ "$(evdata organization.changed anfs)" = "$(printf 'changed=priority,rank\npriority=1\npriority_was=\nrank=1\nrank_was=2')" ]
  A organization remove -y acme >/dev/null
  evs | grep -qx 'organization.removed acme'
  [ "$(evdata organization.removed acme)" = "$(printf 'origin=acme\nresolve=auto\npriority=\nui=true\nlayer=machine')" ]
  evs | grep -qx 'source.removed acme/tools'
}

@test "events: a hand edit of the list is told at the next organization list; ANFS_EVENT_LOG=off logs nothing" {
  org acme
  A organization list >/dev/null
  yq -i '.organizations.acme.resolve = "auto"' "$LIST"
  A organization list >/dev/null
  [ "$(evdata organization.changed acme)" = "$(printf 'changed=resolve\nresolve=auto\nresolve_was=explicit')" ]
  n=$(evs | wc -l)
  yq -i '.organizations.acme.resolve = "explicit"' "$LIST"
  ANFS_EVENT_LOG=off A organization list >/dev/null
  [ "$(evs | wc -l)" -eq "$n" ]
}

# --- __own (anfs setup --repo's plumbing) --------------------------------------------------------

@test "__own: your organisation from its repo, resolve: auto, priority 1, cloned; its name printed; a rerun the same" {
  run A organization __own "$ANFS_GITHUB/lgat-io/.anfs" lgat
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = lgat ]
  [ "$(yq -r '.organizations.lgat | [.resolve, .priority] | join(" ")' "$LIST")" = "auto 1" ]
  [ -d "$S/lgat/anfs/.git" ]
  [ -L "$ODIR/lgat.yml" ]
  run A organization __own "$ANFS_GITHUB/lgat-io/.anfs"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]} - 1]}" = lgat ]
  [ "$(yq -r '.organizations | keys | join(" ")' "$LIST")" = lgat ]
  run A organization __own "$ANFS_GITHUB/lgat-io/.anfs" other
  [ "$status" -ne 0 ]
  [[ "$output" == *"organisation lgat's already"* ]]
}

# --- migrate ------------------------------------------------------------------------------------

# A machine from before the organisations: user.yml (an active GitHub .anfs; an inactive repo that
# is not .anfs; a local path; the tool's own .anfs by URL; core by name with a ref; stack by URL),
# system.yml, and flat checkouts sources/<label> with records, links and spaces into them
old_machine() {
  mkdir -p "$T/notes" "$HOME/.config/consumer" "$HOME/.config/lib" "$HOME/.local/share/anfs/spaces/mine" "$HOME/.agents/skills"
  cat > "$HOME/.config/anfs/user.yml" <<YML
# mine
sources:
  mine: {url: https://github.com/rjayroach/.anfs}
  lgat: {url: git@github.com:lgat-io/anfs.git, active: false}
  notes: {url: $T/notes}
  anfs-dev: {url: $ANFS_GITHUB/anfs-io/.anfs}
  core: {ref: v0.50.0}
  stack: {url: $ANFS_GITHUB/anfs-io/stack}
YML
  printf 'sources: {}\n' > "$HOME/.config/anfs/system.yml"
  printf 'organization.yml\tname: anfs\n' | checkout anfs-dev >/dev/null
  printf 'packages/consumer/home/.config/consumer/rc\tc\nskills/sk/SKILL.md\t# sk\n' | checkout core >/dev/null
  checkout stack < /dev/null >/dev/null
  printf 'organization.yml\tname: mine\npackages/lib/home/.config/lib/rc\tlib\nspaces/space.yml\tid: abcdefghij\n' | checkout mine >/dev/null
  ln -s "$T/notes" "$S/notes"
  # what ppm, psm, pmm and anfs recorded, as each writes it
  mkdir -p "$ST/ppm/installed/core" "$ST/ppm/installed/mine" "$ST/psm" "$ST/anfs/stacks/core" "$HOME/.cache/anfs/updated"
  printf 'version: 0.1.0\nby: [manual]\n' > "$ST/ppm/installed/core/consumer.yml"
  printf 'version: 0.1.0\nby: ["dep:core/consumer"]\nsource: %s/mine\n' "$S" > "$ST/ppm/installed/mine/lib.yml"
  printf 'stack: core/s\nversion: "0.1.0"\nresources:\n  - { kind: packages, resource: "core/consumer", from: "core/s" }\n' > "$ST/anfs/stacks/core/s.yml"
  printf 'skills:\n  - {address: core/sk, asked: [core/sk], name: sk, how: link, scope: user, dir: %s/core/skills/sk, by: [manual]}\n' "$S" > "$ST/psm/skills.yml"
  mkdir -p "$XDG_DATA_HOME/pmm/machines/m"
  printf 'image: core/deb\nsource: %s/core/machines/m\n' "$S" > "$XDG_DATA_HOME/pmm/machines/m/state.yml"
  ln -s ../../.local/share/anfs/sources/core/packages/consumer/home/.config/consumer/rc "$HOME/.config/consumer/rc"
  ln -s ../../.local/share/anfs/sources/mine/packages/lib/home/.config/lib/rc "$HOME/.config/lib/rc"
  ln -s ../../.local/share/anfs/sources/core/skills/sk "$HOME/.agents/skills/sk"
  ln -s ../../sources/mine/spaces/space.yml "$HOME/.local/share/anfs/spaces/mine/space.yml"
  date +%s > "$HOME/.cache/anfs/updated/core"
}

@test "migrate: user.yml's entries are organisations, in their order as priorities; the tool's own are its sources" {
  old_machine
  run A organization migrate
  [ "$status" -eq 0 ]
  cat > "$T/want" <<'Y'
{"mine":{"origin":"rjayroach","resolve":"auto","priority":1},"lgat":{"origin":"lgat-io","priority":2,"sources":{"anfs":{"origin":"anfs"}}},"notes":{"resolve":"auto","priority":3,"sources":{"anfs":{"origin":"NOTES"}}},"anfs":{"sources":{"kernel":{"ref":"v0.50.0"}}}}
Y
  sed -i.bak "s|NOTES|$T/notes|" "$T/want"
  [ "$(yq -o json -I0 '.organizations' "$LIST")" = "$(cat "$T/want")" ]
  # user.yml (a file) and system.yml kept under the state's migrated/
  [ ! -e "$HOME/.config/anfs/user.yml" ] && [ ! -e "$HOME/.config/anfs/system.yml" ]
  grep -q '^# mine' "$ST/anfs/migrated/user.yml"
  [ -f "$ST/anfs/migrated/system.yml" ]
  [[ "$output" == *"anfs-dev -> anfs/anfs"* ]]
  [[ "$output" == *"core -> anfs/kernel"* ]]
  [[ "$output" == *"stack -> anfs/extensions"* ]]
}

@test "migrate: the flat checkouts move to sources/<org>/<label>, every record and link after them" {
  old_machine
  run A organization migrate
  [ "$status" -eq 0 ]
  [ -d "$S/anfs/kernel/.git" ] && [ -d "$S/anfs/extensions/.git" ] && [ -d "$S/anfs/anfs/.git" ] && [ -d "$S/mine/anfs/.git" ]
  [ "$(readlink "$S/notes/anfs")" = "$T/notes" ]
  for d in core stack anfs-dev; do [ ! -e "$S/$d" ] && [ ! -L "$S/$d" ]; done
  [ ! -L "$S/mine" ] && [ ! -L "$S/notes" ]
  # the records: core/<x> is anfs/<x>; mine's stay mine's, their paths into the checkout follow
  [ -f "$ST/ppm/installed/anfs/consumer.yml" ] && [ ! -e "$ST/ppm/installed/core" ]
  [ "$(yq -r '.by[0]' "$ST/ppm/installed/mine/lib.yml")" = dep:anfs/consumer ]
  [ "$(yq -r '.source' "$ST/ppm/installed/mine/lib.yml")" = "$S/mine/anfs" ]
  [ "$(yq -r '.stack + " " + .resources[0].resource' "$ST/anfs/stacks/anfs/s.yml")" = "anfs/s anfs/consumer" ]
  [ "$(yq -r '.skills[0] | .address + " " + .dir' "$ST/psm/skills.yml")" = "anfs/sk $S/anfs/kernel/skills/sk" ]
  [ "$(yq -r '.image + " " + .source' "$XDG_DATA_HOME/pmm/machines/m/state.yml")" = "anfs/deb $S/anfs/kernel/machines/m" ]
  [ -f "$HOME/.cache/anfs/updated/anfs/kernel" ]
  # the links: relative still, and resolving into the new places
  [ "$(readlink "$HOME/.config/consumer/rc")" = ../../.local/share/anfs/sources/anfs/kernel/packages/consumer/home/.config/consumer/rc ]
  [ "$(readlink "$HOME/.config/lib/rc")" = ../../.local/share/anfs/sources/mine/anfs/packages/lib/home/.config/lib/rc ]
  [ "$(readlink "$HOME/.agents/skills/sk")" = ../../.local/share/anfs/sources/anfs/kernel/skills/sk ]
  [ -e "$HOME/.config/consumer/rc" ] && [ -e "$HOME/.config/lib/rc" ] && [ -e "$HOME/.local/share/anfs/spaces/mine/space.yml" ]
  [[ "$(readlink "$HOME/.local/share/anfs/spaces/mine/space.yml")" == */sources/mine/anfs/spaces/space.yml ]]
  # the organisations' organization.yml linked
  [ "$(readlink "$ODIR/anfs.yml")" = "$S/anfs/anfs/organization.yml" ]
  [ "$(readlink "$ODIR/mine.yml")" = "$S/mine/anfs/organization.yml" ]
}

# Everything under $HOME: each path, a link's text, a file's bytes (the event log and runs aside)
snapshot() {
  (cd "$HOME" && find . -path ./.local/state/anfs/events -prune -o -path ./.local/state/anfs/runs -prune -o -print | LC_ALL=C sort |
    while IFS= read -r p; do
      if [[ -L "$p" ]]; then echo "$p -> $(readlink "$p")"
      elif [[ -f "$p" ]]; then echo "$p: $(cksum < "$p")"
      else echo "$p"; fi
    done)
}

@test "migrate: a second run changes nothing; a checkout left flat is moved by it" {
  old_machine
  A organization migrate >/dev/null
  snapshot > "$T/before"
  run A organization migrate
  [ "$status" -eq 0 ]
  [[ "$output" == *"the lists are migrated"* ]]
  snapshot > "$T/after"
  diff "$T/before" "$T/after"
  # a flat checkout of a listed organisation (put back by hand, a stopped run): moved
  mv "$S/mine/anfs" "$T/mine-flat" && rmdir "$S/mine" && mv "$T/mine-flat" "$S/mine"
  run A organization migrate
  [ "$status" -eq 0 ]
  [ -d "$S/mine/anfs/.git" ] && [ ! -e "$S/mine/.git" ]
  [ -e "$HOME/.config/lib/rc" ]
}

@test "migrate: a user.yml that is a link is taken away; a machine's list with organisations refuses" {
  mkdir -p "$T/dotfiles"
  printf 'sources:\n  mine: {url: https://github.com/rjayroach/.anfs}\n' > "$T/dotfiles/user.yml"
  ln -s "$T/dotfiles/user.yml" "$HOME/.config/anfs/user.yml"
  run A organization migrate
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.config/anfs/user.yml" ] && [ -f "$T/dotfiles/user.yml" ]
  [ ! -e "$ST/anfs/migrated/user.yml" ]
  [ "$(yq -o json -I0 '.organizations.mine' "$LIST")" = '{"origin":"rjayroach","resolve":"auto","priority":1}' ]
  # once there are organisations, an old list is not migrated over them
  ln -s "$T/dotfiles/user.yml" "$HOME/.config/anfs/user.yml"
  run A organization migrate
  [ "$status" -ne 0 ]
  [[ "$output" == *"lists organisations already"* ]]
  [ -L "$HOME/.config/anfs/user.yml" ]
}

# --- an organisation whose origin is a local directory (a host's checkouts) -------------------

@test "add: a checkout already at sources/<name>/anfs (a host's, mounted) is used as it is: nothing cloned or pulled" {
  local url="$ANFS_GITHUB/acme/.anfs" w="$BATS_TEST_TMPDIR/remote-work/acme/.anfs" head
  _orgs_git clone -q "$url" "$S/acme/anfs"
  head=$(git -C "$S/acme/anfs" rev-parse HEAD)
  # the remote moves on: a pull would bring it; add does not pull (the mount is read-only)
  _orgs_git -C "$w" commit -q --allow-empty -m later
  _orgs_git -C "$w" push -q "$url" HEAD:main
  chmod -R a-w "$S/acme/anfs"
  run A organization add acme --resolve auto
  chmod -R u+w "$S/acme/anfs"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"there already: nothing cloned"* ]]
  [[ "$output" != *"Cloning: $url"* ]]
  [ "$(git -C "$S/acme/anfs" rev-parse HEAD)" = "$head" ]
  [ "$(readlink "$ODIR/acme.yml")" = "$S/acme/anfs/organization.yml" ]
  # the sources it declares that are missing are cloned
  [ -d "$S/acme/tools/.git" ]
  # source update uses it as it is too: a checkout this user cannot write is not pulled
  chmod -R a-w "$S/acme/anfs"
  run A source update acme
  chmod -R u+w "$S/acme/anfs"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"Using: acme/anfs (read-only at"* ]]
  [ "$(git -C "$S/acme/anfs" rev-parse HEAD)" = "$head" ]
}

@test "add, source update: a checkout there of another repo is said and left as it is" {
  local other; other=$(remote someone else < /dev/null)
  _orgs_git clone -q "$other" "$S/plain/anfs"
  run A organization add plain
  [[ "$output" == *"is a clone of $other"* ]]
  [ "$(git -C "$S/plain/anfs" remote get-url origin)" = "$other" ]
  run A source update plain/anfs
  [ "$status" -ne 0 ]
  [[ "$output" == *"Not updating plain/anfs"*"is a clone of $other"* ]]
  [ "$(git -C "$S/plain/anfs" remote get-url origin)" = "$other" ]
}

# --- -n: the plan, nothing changed (anfs-d955c) -------------------------------------------------

@test "add -n: the list's entry, the .anfs it clones, its declaration once cloned; nothing changed" {
  snapshot > "$T/before"
  run A organization add -n acme --priority 2
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "${lines[0]}" = "Plan for anfs organization add acme; nothing is changed (-n):" ]
  [[ "$output" == *"add      organisation acme (origin acme, priority: 2) on this machine's list"* ]]
  [[ "$output" == *"clone    $ANFS_GITHUB/acme/.anfs at ~/.local/share/anfs/sources/acme/anfs (acme/anfs is not cloned here)"* ]]
  [[ "$output" == *"later    acme: once cloned, its organization.yml linked and the sources it declares cloned in the same run"* ]]
  [[ "$output" == *"write    ~/.config/anfs/machine.yml (this machine's list), its lines:"*"+"*"acme: {priority: 2}"* ]]
  [ "${lines[${#lines[@]} - 1]}" = "Nothing is changed (-n)" ]
  snapshot > "$T/after"
  diff "$T/before" "$T/after"
  [ ! -e "$S/acme" ] && [ ! -e "$ODIR/acme.yml" ]
  # a refusal is the real run's
  A organization add acme >/dev/null
  run A organization add -n acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"on this machine's list already"* && "$output" != *"Nothing is changed"* ]]
}

@test "remove -n, set -n: the list's lines, the link that goes, the checkouts kept; nothing changed; remove without -y: the plan, then the question" {
  A organization add acme >/dev/null
  snapshot > "$T/before"
  run A organization remove -n acme
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"remove   organisation acme from this machine's list"* ]]
  [[ "$output" == *"keep     ~/.local/share/anfs/sources/acme (its checkouts are left as they are)"* ]]
  [[ "$output" == *"unlink   ~/.config/anfs/organizations/acme.yml (acme's declaration: it is off the list)"* ]]
  [[ "$output" == *"-"*"acme: {}"* ]]
  run A organization set -n acme priority 3
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"set      organisation acme: priority: 3 (in this machine's list)"* ]]
  [[ "$output" == *"+"*"acme: {priority: 3}"* ]]
  run A organization set --dry-run anfs priority 9
  [ "$status" -eq 0 ]
  [[ "$output" == *"set      organisation anfs: priority: 9 (in this machine's list, an override of the tool's own)"* ]]
  # no -y, no terminal: the plan, then the question (77)
  run A organization remove acme
  [ "$status" -eq 77 ]
  [[ "$output" == *"anfs organization remove acme will:"*"remove   organisation acme"* ]]
  snapshot > "$T/after"
  diff "$T/before" "$T/after"
}

@test "migrate -n: the organisations written, the old lists, each checkout's move with its records and links; nothing changed" {
  old_machine
  snapshot > "$T/before"
  run A organization migrate -n
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for anfs organization migrate; nothing is changed (-n):"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"rename   core -> anfs/kernel (a source of the tool's own organisation anfs)"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"migrate  mine -> organisation mine (github.com/rjayroach/.anfs), resolve: auto, priority 1"* ]]
  [[ "$output" == *"move     ~/.config/anfs/user.yml -> ~/.local/state/anfs/migrated/user.yml (the old list, kept)"* ]]
  [[ "$output" == *"move     ~/.config/anfs/system.yml -> ~/.local/state/anfs/migrated/system.yml (the old list, kept)"* ]]
  # the relocation's own -n (rename.sh): the checkout, the records, the links
  [[ "$output" == *"~/.local/share/anfs/sources/core"*"anfs/kernel"* ]]
  [[ "$output" == *"+"*"mine: {origin: rjayroach, resolve: auto, priority: 1}"* ]]
  [ "${lines[${#lines[@]} - 1]}" = "Nothing is changed (-n)" ]
  # the keepers it asks (psm, pmm __relocate -n) fill the caches any command fills, a read too
  # (the kinds register's, the list's for completion): no change of the machine's
  snapshot | grep -v -e '^\./\.cache/anfs/lists' -e '^\./\.local/state/anfs/kinds' > "$T/after"
  diff <(grep -v -e '^\./\.cache/anfs/lists' -e '^\./\.local/state/anfs/kinds' "$T/before") "$T/after"
  # and the real run still does it
  run A organization migrate
  [ "$status" -eq 0 ]
  [ -d "$S/anfs/kernel/.git" ]
}
