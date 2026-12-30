#!/usr/bin/env bats
# `anfs organization` (lib/anfs/sources.sh's gitsrc_org_*): machine.yml as add, remove, set
# write it, the merged view list and show read, the organization.* events. The real anfs in a temp
# HOME (every XDG directory in it); the tool's own list a temp one (_ANFS_MACHINE_DEFAULT) and
# GitHub a directory of bare repos named as the origins (ANFS_GITHUB).
# Run: bats packages/core/tests/organization.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR _ANFS_RECORD_HELD AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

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
  export ANFS_LIB="$(cd "$W/../distro/lib/anfs" && pwd)"
  for t in bash git yq perl; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON _ANFS_TABLE COLUMNS ANFS_PPM_STATE_HOME ANFS_PSM_STATE_HOME ANFS_PMM_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export _PMM_SOCK_DIR="$T/pmm-sock"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  LIST="$HOME/.config/anfs/machine.yml"
  ODIR="$HOME/.config/anfs/organizations"
  ST="$XDG_STATE_HOME"
  # the tool's own list, in the shipped one's shape; anfs-io's repos, as GitHub names them
  export _ANFS_MACHINE_DEFAULT="$T/default.yml"
  cat > "$_ANFS_MACHINE_DEFAULT" <<'YML'
organizations:
  anfs:
    origin: anfs-io
    resolve: auto
    sources:
      kernel: {origin: system}
      extensions: {origin: anfs-extensions}
YML
  export ORGS_REMOTES="$T/remotes"
  orgs_github
  printf 'organization.yml\tname: anfs\\nsources:\\n  anfs: {origin: .anfs}\\n  kernel: {origin: system}\\n  extensions: {origin: anfs-extensions}\n' |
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

@test "create: clones the .anfs at once, links its organization.yml, clones the sources it declares" {
  run A organization create acme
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

@test "create: <origin> written only when it differs; --resolve and --priority" {
  run A organization create lgat lgat-io --resolve auto --priority 2
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.lgat' "$LIST")" = '{"origin":"lgat-io","resolve":"auto","priority":2}' ]
  [ -d "$S/lgat/anfs/.git" ]
  [ -L "$ODIR/lgat.yml" ]
  run A organization create acme acme
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
  run A organization create bad --resolve sometimes
  [ "$status" -eq 64 ]
  run A organization create bad --priority 0
  [ "$status" -eq 64 ]
  run A organization create local
  [ "$status" -eq 64 ]
  # the words the ui keeps at the top of its URLs (anfs-ky0g6): /admin, /help, /new, ...
  run A organization create admin
  [ "$status" -eq 64 ]
  [[ "$output" == *"a reserved word, the ui's or a tool's: about, admin, commands"* ]]
  run A organization create help
  [ "$status" -eq 64 ]
  # a tool's keyword where a space is named (reserved-names' name lines: wsm's --space all)
  run A organization create all
  [ "$status" -eq 64 ]
  [[ "$output" == *", all"* ]]
  [ "$(yq -r '.organizations | has("admin") or has("help") or has("all")' "$LIST")" = false ]
  run A organization create 'a/b'
  [ "$status" -eq 64 ]
}

@test "create: an organisation that calls itself otherwise is refused, its entry taken off again" {
  # maxcole's organization.yml says name: roteoh
  run A organization create maxcole
  [ "$status" -ne 0 ]
  [[ "$output" == *"calls itself 'roteoh'"* ]]
  [ "$(yq -r '.organizations | has("maxcole")' "$LIST")" = false ]
  [ ! -e "$ODIR/maxcole.yml" ]
  # named as it names itself, it is added
  run A organization create roteoh maxcole
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.roteoh' "$LIST")" = '{"origin":"maxcole"}' ]
  [ -L "$ODIR/roteoh.yml" ]
  # with no name: its GitHub owner is its name; no organization.yml, nothing linked
  run A organization create other plain
  [ "$status" -ne 0 ]
  [[ "$output" == *"calls itself 'plain'"* ]]
  [ "$(yq -r '.organizations | has("other")' "$LIST")" = false ]
  run A organization create plain
  [ "$status" -eq 0 ]
  [ -d "$S/plain/anfs/.git" ]
  [ ! -e "$ODIR/plain.yml" ]
}

@test "create: one already there is refused, the tool's own too; one repository is one organisation" {
  A organization create acme >/dev/null
  run A organization create acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"on this machine's list already"* ]]
  run A organization create anfs
  [ "$status" -ne 0 ]
  [[ "$output" == *"the tool's own"* ]]
  [ "$(yq -r '.organizations | has("anfs")' "$LIST")" = false ]
  run A organization create other acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"one repository is one source"* ]]
}

# --- remove -------------------------------------------------------------------------------------

@test "remove: the entry and its link go, the checkouts are left; the tool's own stays, an override of it goes" {
  A organization create acme >/dev/null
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
  A organization update anfs priority=5 >/dev/null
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
  A organization update anfs priority=1 >/dev/null
  [ "$(A organization list --json | yq -p json -r '[.[].organization] | join(" ")')" = "gamma anfs beta zeta alpha" ]
}

@test "list: none is said; --json []" {
  export _ANFS_MACHINE_DEFAULT=
  run A organization list
  [ "$status" -eq 0 ]
  [ "$output" = "No organisations" ]
  [ "$(A organization list --json)" = '[]' ]
}

# --- show ---------------------------------------------------------------------------------------

@test "show: the merged view as YAML, each value's layer in a comment; one or all; unknown 69" {
  A organization create acme --priority 3 >/dev/null
  A organization update anfs ui=true >/dev/null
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
  A organization create acme --priority 3 --resolve auto >/dev/null
  run A organization show acme --json
  [ "$status" -eq 0 ]
  [[ "$output" != *"#"* ]]
  [ "$(yq -p json -o json -I0 '.organizations.acme | [.origin, .resolve, .priority, .ui]' <<< "$output")" = '["acme","auto",3,false]' ]
  [ "$(yq -p json -o json -I0 '.organizations.acme.sources' <<< "$output")" = '{"anfs":{"origin":".anfs","clone":true},"tools":{"origin":"tools","clone":true}}' ]
  run A organization show --json
  [ "$(yq -p json -r '.organizations | keys | join(" ")' <<< "$output")" = "acme anfs" ]
}

# --- set ----------------------------------------------------------------------------------------

@test "update: origin, resolve, priority, ui each; an empty value takes the key off" {
  org acme
  run A organization update acme origin=acme-io
  [ "$status" -eq 0 ]
  [ "$(yq -r '.organizations.acme.origin' "$LIST")" = acme-io ]
  A organization update acme resolve=auto >/dev/null
  A organization update acme priority=4 >/dev/null
  A organization update acme ui=true >/dev/null
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{"origin":"acme-io","resolve":"auto","priority":4,"ui":true}' ]
  # the key's default, or empty, takes it off
  A organization update acme origin=acme >/dev/null
  A organization update acme ui=false >/dev/null
  A organization update acme priority= >/dev/null
  A organization update acme resolve= >/dev/null
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
}

@test "update: a bad key or value is 64; no such organisation 69" {
  org acme
  run A organization update acme resolve=sometimes
  [ "$status" -eq 64 ]
  run A organization update acme priority=first
  [ "$status" -eq 64 ]
  run A organization update acme ui=yes
  [ "$status" -eq 64 ]
  run A organization update acme 'origin=a/b'
  [ "$status" -eq 64 ]
  run A organization update acme url=x
  [ "$status" -eq 64 ]
  run A organization update acme resolve
  [ "$status" -eq 64 ]
  run A organization update nope resolve=auto
  [ "$status" -eq 69 ]
  [ "$(yq -o json -I0 '.organizations.acme' "$LIST")" = '{}' ]
}

@test "update: the tool's own gets an override entry, pruned when emptied" {
  run A organization update anfs resolve=explicit
  [ "$status" -eq 0 ]
  [ "$(yq -o json -I0 '.organizations.anfs' "$LIST")" = '{"resolve":"explicit"}' ]
  [ "$(A organization show anfs --json | yq -p json -r '.organizations.anfs.resolve')" = explicit ]
  run A organization show anfs
  [[ "$output" == *"resolve: explicit  # machine"* ]]
  A organization update anfs resolve= >/dev/null
  [ "$(yq -r '.organizations | has("anfs")' "$LIST")" = false ]
  [ "$(A organization show anfs --json | yq -p json -r '.organizations.anfs.resolve')" = auto ]
}

@test "update: the list is edited in place, through a link, its comments kept" {
  mkdir -p "$T/dotfiles"
  printf '# mine, kept\norganizations:\n  acme: {}  # the work one\n' > "$T/dotfiles/machine.yml"
  ln -sfn "$T/dotfiles/machine.yml" "$LIST"
  A organization update acme priority=2 >/dev/null
  [ -L "$LIST" ]
  grep -q '^# mine, kept' "$T/dotfiles/machine.yml"
  grep -q 'the work one' "$T/dotfiles/machine.yml"
  [ "$(yq -r '.organizations.acme.priority' "$T/dotfiles/machine.yml")" = 2 ]
}

# --- events -------------------------------------------------------------------------------------

@test "events: organization.created, changed (changed=, <k>_was), removed with their fields" {
  # the first run records the view and logs nothing
  A organization list >/dev/null
  [ -f "$ST/anfs/sources.view" ]
  [ -z "$(evs | grep '^organization\.')" ]
  A organization create acme --priority 2 >/dev/null
  evs | grep -qx 'organization.created acme'
  [ "$(evdata organization.created acme)" = "$(printf 'origin=acme\nresolve=explicit\npriority=2\nui=false\nlayer=machine\nrank=1')" ]
  evs | grep -qx 'source.created acme/anfs'
  A organization update acme resolve=auto >/dev/null
  A organization update acme ui=true >/dev/null
  [ "$(evdata organization.updated acme)" = "$(printf 'changed=ui\nui=true\nui_was=false')" ]
  A organization update acme priority= >/dev/null
  [ "$(evdata organization.updated acme)" = "$(printf 'changed=priority\npriority=\npriority_was=2')" ]
  A organization update anfs priority=1 >/dev/null
  [ "$(evdata organization.updated anfs)" = "$(printf 'changed=priority,rank\npriority=1\npriority_was=\nrank=1\nrank_was=2')" ]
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
  [ "$(evdata organization.updated acme)" = "$(printf 'changed=resolve\nresolve=auto\nresolve_was=explicit')" ]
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

# Everything under $HOME: each path, a link's text, a file's bytes (the event log and runs aside)
snapshot() {
  (cd "$HOME" && find . -path ./.local/state/anfs/events -prune -o -path ./.local/state/anfs/runs -prune -o -print | LC_ALL=C sort |
    while IFS= read -r p; do
      if [[ -L "$p" ]]; then echo "$p -> $(readlink "$p")"
      elif [[ -f "$p" ]]; then echo "$p: $(cksum < "$p")"
      else echo "$p"; fi
    done)
}

# --- an organisation whose origin is a local directory (a host's checkouts) -------------------

@test "create: a checkout already at sources/<name>/anfs (a host's, mounted) is used as it is: nothing cloned or pulled" {
  local url="$ANFS_GITHUB/acme/.anfs" w="$BATS_TEST_TMPDIR/remote-work/acme/.anfs" head
  _orgs_git clone -q "$url" "$S/acme/anfs"
  head=$(git -C "$S/acme/anfs" rev-parse HEAD)
  # the remote moves on: a pull would bring it; add does not pull (the mount is read-only)
  _orgs_git -C "$w" commit -q --allow-empty -m later
  _orgs_git -C "$w" push -q "$url" HEAD:main
  chmod -R a-w "$S/acme/anfs"
  run A organization create acme --resolve auto
  chmod -R u+w "$S/acme/anfs"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"there already: nothing cloned"* ]]
  [[ "$output" != *"Cloning: $url"* ]]
  [ "$(git -C "$S/acme/anfs" rev-parse HEAD)" = "$head" ]
  [ "$(readlink "$ODIR/acme.yml")" = "$S/acme/anfs/organization.yml" ]
  # the sources it declares that are missing are cloned
  [ -d "$S/acme/tools/.git" ]
  # source pull uses it as it is too: a checkout this user cannot write is not pulled
  chmod -R a-w "$S/acme/anfs"
  run A source pull acme
  chmod -R u+w "$S/acme/anfs"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"Using: acme/anfs (read-only at"* ]]
  [ "$(git -C "$S/acme/anfs" rev-parse HEAD)" = "$head" ]
}

@test "add, source pull: a checkout there of another repo is said and left as it is" {
  local other; other=$(remote someone else < /dev/null)
  _orgs_git clone -q "$other" "$S/plain/anfs"
  run A organization create plain
  [[ "$output" == *"is a clone of $other"* ]]
  [ "$(git -C "$S/plain/anfs" remote get-url origin)" = "$other" ]
  run A source pull plain/anfs
  [ "$status" -ne 0 ]
  [[ "$output" == *"Not updating plain/anfs"*"is a clone of $other"* ]]
  [ "$(git -C "$S/plain/anfs" remote get-url origin)" = "$other" ]
}

# --- -n: the plan, nothing changed (anfs-d955c) -------------------------------------------------

@test "add -n: the list's entry, the .anfs it clones, its declaration once cloned; nothing changed" {
  snapshot > "$T/before"
  run A organization create -n acme --priority 2
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "${lines[0]}" = "Plan for anfs organization create acme; nothing is changed (-n):" ]
  [[ "$output" == *"add      organisation acme (origin acme, priority: 2) on this machine's list"* ]]
  [[ "$output" == *"clone    $ANFS_GITHUB/acme/.anfs at ~/.local/share/anfs/sources/acme/anfs (acme/anfs is not cloned here)"* ]]
  [[ "$output" == *"later    acme: once cloned, its organization.yml linked and the sources it declares cloned in the same run"* ]]
  [[ "$output" == *"write    ~/.config/anfs/machine.yml (this machine's list), its lines:"*"+"*"acme: {priority: 2}"* ]]
  [ "${lines[${#lines[@]} - 1]}" = "Nothing is changed (-n)" ]
  snapshot > "$T/after"
  diff "$T/before" "$T/after"
  [ ! -e "$S/acme" ] && [ ! -e "$ODIR/acme.yml" ]
  # a refusal is the real run's
  A organization create acme >/dev/null
  run A organization create -n acme
  [ "$status" -ne 0 ]
  [[ "$output" == *"on this machine's list already"* && "$output" != *"Nothing is changed"* ]]
}

@test "remove -n, set -n: the list's lines, the link that goes, the checkouts kept; nothing changed; remove without -y: the plan, then the question" {
  A organization create acme >/dev/null
  snapshot > "$T/before"
  run A organization remove -n acme
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"remove   organisation acme from this machine's list"* ]]
  [[ "$output" == *"keep     ~/.local/share/anfs/sources/acme (its checkouts are left as they are)"* ]]
  [[ "$output" == *"unlink   ~/.config/anfs/organizations/acme.yml (acme's declaration: it is off the list)"* ]]
  [[ "$output" == *"-"*"acme: {}"* ]]
  run A organization update -n acme priority=3
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"set      organisation acme: priority: 3 (in this machine's list)"* ]]
  [[ "$output" == *"+"*"acme: {priority: 3}"* ]]
  run A organization update --dry-run anfs priority=9
  [ "$status" -eq 0 ]
  [[ "$output" == *"set      organisation anfs: priority: 9 (in this machine's list, an override of the tool's own)"* ]]
  # no -y, no terminal: the plan, then the question (77)
  run A organization remove acme
  [ "$status" -eq 77 ]
  [[ "$output" == *"anfs organization remove acme will:"*"remove   organisation acme"* ]]
  snapshot > "$T/after"
  diff "$T/before" "$T/after"
}


# --- path and cd (anfs-glxb9) ------------------------------------------------------------------

@test "organization path: what an organisation runs here, the root with none; cd's line; path cd's resolver is path show" {
  run A organization path
  [ "$status" -eq 69 ]
  mkdir -p "$HOME/.local/share/anfs/organizations/anfs"
  run A organization path
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/.local/share/anfs/organizations" ]
  run A organization path anfs
  [ "$status" -eq 0 ] && [ "$output" = "$HOME/.local/share/anfs/organizations/anfs" ]
  run A organization path nope
  [ "$status" -eq 1 ] && [[ "$output" == *"no organisation 'nope'"* ]]
  run A organization cd anfs
  [ "$status" -eq 69 ] && [[ "$output" == *'cd "$(anfs organization path anfs)"'* ]]
  run A path cd organization anfs
  [ "$status" -eq 69 ] && [[ "$output" == *'cd "$(anfs path show organization anfs)"'* ]]
  run A __complete organization cd ""
  [[ "$output" == *anfs* ]]
  run A __complete path cd organization ""
  [[ "$output" == *anfs* ]]
}
