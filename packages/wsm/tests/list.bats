#!/usr/bin/env bats
# wsm ls: SPACE STATE HARNESS LEASE NEXT (the person's, 2026-12-24). STATE is one of ok, not
# installed, incomplete (something space.yml declares missing or wrong on disk), stale (what
# install records elsewhere differs: the coordinator's policy, wsm.anfs), invalid (space.yml does not
# validate), or not in the source; NEXT the command that fixes the row and why. --json keeps every
# old key (status, note, the counts) and adds state, harness, lease, next and reason. With no SPEC
# and ANFS_SCOPE=directory, the spaces at and below the current directory. HARNESS and LEASE are
# agm/tests/coordinator.bats'.
# Run: bats packages/wsm/tests/list.bats

load helper
bats_require_minimum_version 1.5.0

setup() {
  wsm_setup
  mksource acme >/dev/null
}

# <key> of space <id>'s row, as --json gives it (null: null)
field() { wsm ls "$1" --json 2>/dev/null | yq -p json -r ".[0].$2"; }

@test "the table is SPACE STATE HARNESS LEASE NEXT; --json keeps every old key and adds the new" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  _ANFS_TABLE=aligned run wsm ls acme
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" =~ ^SPACE\ +STATE\ +HARNESS\ +LEASE\ +NEXT$ ]] || { echo "$output"; false; }
  run wsm ls --json
  [ "$(yq -p json -r '.[0] | keys | join(" ")' <<< "$output")" = "space state harness lease_summary next_summary status coordinator_kind note dir missing wrong in_the_way leftover id coordinator coordinator_holder file lease next reason parent stamp sections sources version description" ]
}

# --- what other tools read of a space.yml, through wsm (anfs-860hm) -----------------------------

@test "--json: description, the space's line for a person choosing one (null for none); show says it" {
  space_def acme <<<'{}'
  mkdir -p "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing"
  printf 'id: acmemkt222\n---\ndescription: "Marketing:   the website\n  and campaigns"\nrepositories: []\n' > "$BATS_TEST_TMPDIR/srcs/acme/spaces/marketing/space.yml"
  run wsm ls --space acme --state='not installed' --json
  [ "$status" -eq 0 ]
  [ "$(jq -c 'map([.space, .description])' <<< "$output")" = '[["acme",null],["acme/marketing","Marketing: the website and campaigns"]]' ] || { echo "$output"; false; }
  [ "$(wsm show acme/marketing --json | jq -r .description)" = "Marketing: the website and campaigns" ]
  run wsm show acme/marketing
  [[ "$output" == *"Description"*"Marketing: the website and campaigns"* ]] || { echo "$output"; false; }
  # a key the schema knows: validate is clean of it
  run wsm validate acme/marketing
  [[ "$output" != *description* ]] || { echo "$output"; false; }
}

@test "--json: parent, null at a root; a subspace's the nearest space above it, installed or not" {
  space_def acme <<<'{}'
  space_def acme spikes <<<'{}'
  space_def acme spikes/deep/web <<<'{}'
  wsm install acme/spikes >/dev/null
  run wsm ls --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I=0 'map([.space, .parent])' <<< "$output")" = '[["acme",null],["acme/spikes","acme"],["acme/spikes/deep/web","acme/spikes"]]' ] || { echo "$output"; false; }
  [ "$(field acme parent)" = null ]
}

@test "--json: sections, the parts other tools read as written (documents merged); {} for none" {
  space_def acme <<<'{}'
  mkdir -p "$BATS_TEST_TMPDIR/srcs/acme/spaces/sub"
  printf 'id: acmesub222\n---\nrepositories: []\nwsm: {on_enter: ask}\ndsm: {stores: {docs: notes, register: reg}}\nagm:\n  hooks: {before-edit: {guard: block}}\nanfsd: {routes: [{on: x.y, wake: dev}]}\n---\ndsm: {notices: {demand: [acme]}}\n' > "$BATS_TEST_TMPDIR/srcs/acme/spaces/sub/space.yml"
  run wsm ls --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -o json -I=0 '.[] | select(.space == "acme/sub") | .sections' <<< "$output")" = '{"dsm":{"stores":{"docs":"notes","register":"reg"},"notices":{"demand":["acme"]}},"agm":{"hooks":{"before-edit":{"guard":"block"}}},"anfsd":{"routes":[{"on":"x.y","wake":"dev"}]}}' ] || { echo "$output"; false; }
  # wsm's own keys and block are not there; none: {}
  [ "$(yq -p json -o json -I=0 '.[] | select(.space == "acme") | .sections' <<< "$output")" = '{}' ]
  # a reader takes a section with jq, never the file
  [ "$(wsm ls acme/sub --json | jq -r '.[0].sections.dsm.stores.docs')" = notes ]
  # one space.yml that does not parse: the others still have theirs
  space_def acme bad <<<'dsm: {stores: [oops'
  [ "$(wsm ls --json 2>/dev/null | jq -c '[.[] | {(.space): .sections.dsm.stores}] | add')" = '{"acme":null,"acme/bad":null,"acme/sub":{"docs":"notes","register":"reg"}}' ]
}

@test "--json: stamp, the space.yml's blob hash, changes when the file does" {
  space_def acme <<<'id: acmeroot22'
  local f="$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml" one two
  one=$(field acme stamp)
  [ "$one" = "$(git hash-object "$f")" ]
  [ "$(field acme stamp)" = "$one" ]
  printf 'dsm: {stores: {docs: notes}}
' >> "$f"
  two=$(field acme stamp)
  [ -n "$two" ] && [ "$two" != "$one" ] && [ "$two" = "$(git hash-object "$f")" ]
  [ "$(field acme sections.dsm.stores.docs)" = notes ]
}

@test "wsm show --json: parent, stamp and sections, as wsm ls --json gives them" {
  space_def acme <<<'{}'
  space_def acme sub <<<'dsm: {stores: {docs: notes}}'
  wsm install acme/sub >/dev/null
  run wsm show acme/sub --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.parent, .stamp, .sections]' <<< "$output")" = "$(wsm ls acme/sub --json | jq -c '.[0] | [.parent, .stamp, .sections]')" ]
  [ "$(jq -r '.parent + " " + .sections.dsm.stores.docs' <<< "$output")" = "acme notes" ]
  run wsm show acme --json
  [ "$(jq -c '[.parent, .sections]' <<< "$output")" = '[null,{}]' ]
  run wsm show acme/sub
  [[ "$output" == *"Parent: acme"* && "$output" == *$'Sections:
  dsm:
    stores:
      docs: notes'* ]] || { echo "$output"; false; }
}

@test "ok: installed as space.yml says; NEXT -" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  run wsm ls acme
  [ "$status" -eq 0 ] && [ "$output" = $'acme\tok\t-\t-\t-' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.state, .status, (.next | tag), (.reason | tag)] | join(" ")')" = 'ok ok !!null !!null' ]
}

@test "not installed: NEXT wsm install" {
  space_def acme <<<'id: acmeroot22'
  run wsm ls acme
  [ "$output" = $'acme\tnot installed\t-\t-\twsm install acme (to use it here)' ] || { echo "$output"; false; }
  [ "$(field acme next)" = "wsm install acme" ] && [ "$(field acme reason)" = "to use it here" ]
  [ "$(field acme status)" = "not installed" ]
}

@test "incomplete: a file missing, a leftover; NEXT wsm install, the counts its reason; STATUS and NOTE as before" {
  space_def acme <<<'id: acmeroot22'
  space_file acme gone.md
  wsm install acme >/dev/null
  rm "$BATS_TEST_TMPDIR/srcs/acme/spaces/gone.md"
  space_file acme new.md
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 missing, 1 leftover)' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.status, .note, .missing, .leftover, .next, .reason] | join("|")')" = 'partial|1 missing, 1 leftover|1|1|wsm install acme|1 missing, 1 leftover' ]
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "incomplete: a repository not cloned, a source's link not made; NEXT wsm install (N repos missing)" {
  local bare
  bare=$(mkbare app)
  mksource lib >/dev/null
  space_def acme <<EOF
id: acmeroot22
repositories:
  - {url: "file://$bare", path: app}
  - {source: lib, path: lib}
EOF
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ] || { wsm ls acme; false; }
  rm -rf "$ORGS/acme/spaces/app"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 repo missing)' ] || { echo "$output"; false; }
  rm "$ORGS/acme/spaces/lib"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (2 repos missing)' ] || { echo "$output"; false; }
  # the old NOTE counted the source's link as a missing link; it still does
  [ "$(field acme note)" = "1 missing" ]
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "incomplete: a path in the way; NEXT wsm install -f" {
  space_def acme <<<'id: acmeroot22'
  space_file acme a.md
  wsm install acme >/dev/null
  rm "$ORGS/acme/spaces/a.md"
  echo mine > "$ORGS/acme/spaces/a.md"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install -f acme (1 in the way)' ] || { echo "$output"; false; }
}

@test "incomplete: no id; NEXT wsm id create, beside wsm install when both" {
  NOID=1 space_def acme <<<'{}'
  space_file acme a.md
  wsm install acme >/dev/null
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm id create acme (no id)' ] || { echo "$output"; false; }
  rm "$ORGS/acme/spaces/a.md"
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 missing); wsm id create acme (no id)' ] || { echo "$output"; false; }
  [ "$(field acme next)" = "wsm install acme; wsm id create acme" ] && [ "$(field acme reason)" = "1 missing; no id" ]
  wsm id create acme >/dev/null
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "stale: the coordinator's policy recorded at install differs; NEXT wsm install (coordinator setup changed)" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: none}}'
  run wsm ls acme
  [ "$output" = $'acme\tstale\t-\t-\twsm install acme (coordinator setup changed)' ] || { echo "$output"; false; }
  [ "$(wsm ls acme --json | yq -p json -r '.[0] | [.status, .note, .coordinator] | join("|")')" = 'partial|coordinator outdated|outdated' ]
  space_def acme <<<$'id: acmeroot22\nwsm: {anfs: none}\nagm: {coordinator: {harness: none}}'
  [ "$(field acme reason)" = "coordinator setup and wsm.anfs changed" ]
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: none}}'
  [ "$(field acme state) $(field acme reason)" = "stale wsm.anfs changed" ]
  wsm install acme >/dev/null
  [ "$(field acme state)" = ok ]
}

@test "incomplete and stale: incomplete, NEXT naming both" {
  space_def acme <<<'id: acmeroot22'
  space_file acme a.md
  wsm install acme >/dev/null
  rm "$ORGS/acme/spaces/a.md"
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: none}}'
  run wsm ls acme
  [ "$output" = $'acme\tincomplete\t-\t-\twsm install acme (1 missing, coordinator setup changed)' ] || { echo "$output"; false; }
}

@test "invalid: space.yml does not validate (the schema, a refused manifest, an invalid id), installed or not; NEXT wsm validate" {
  space_def acme <<<$'id: acmeroot22\nrepositories: {}'
  run wsm ls acme
  [[ "$output" == $'acme\tinvalid\t-\t-\twsm validate acme (repositories '* ]] || { echo "$output"; false; }
  [ "$(field acme next)" = "wsm validate acme" ]
  space_def acme <<<$'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\ndepends: [x]'
  run wsm ls acme
  [ "$(field acme state)" = invalid ] && [ "$(field acme status)" = invalid ] || { echo "$output"; false; }
  [[ "$(field acme reason)" == *depends* ]]
  space_def acme <<<$'id: NOTanID'
  run wsm ls acme
  [ "$output" = $'acme\tinvalid\t-\t-\twsm validate acme (invalid id)' ] || { echo "$output"; false; }
  # the old STATUS of an installed one: as its counts say, its note invalid id
  [ "$(field acme status) $(field acme note)" = "ok invalid id" ]
}

@test "not in the source: NEXT wsm remove" {
  space_def acme old <<<'{}'
  wsm install acme/old >/dev/null
  rm -r "$BATS_TEST_TMPDIR/srcs/acme/spaces/old"
  run wsm ls acme/old
  [ "$output" = $'acme/old\tnot in the source\t-\t-\twsm remove acme/old (its source no longer has it)' ] || { echo "$output"; false; }
  [ "$(field acme/old next)" = "wsm remove acme/old" ]
}

@test "wsm show: state, next and reason beside status and note" {
  space_def acme <<<'id: acmeroot22'
  wsm install acme >/dev/null
  space_def acme <<<$'id: acmeroot22\nagm: {coordinator: {harness: none}}'
  run wsm show acme --json
  [ "$(yq -p json -r '[.state, .status, .note, .next, .reason] | join("|")' <<< "$output")" = 'stale|partial|coordinator outdated|wsm install acme|coordinator setup changed' ]
}

# --- no SPEC: the current directory and below (ANFS_SCOPE=directory) ----------------------------

# acme: its root space; spikes, with spikes/web below it; next; technical/ a directory between
# spaces, with technical/frontend and technical/backend; another organisation, other
scoped() {
  export ANFS_SCOPE=directory
  space_def acme <<<'{}'
  space_def acme spikes <<<'{}'
  space_def acme spikes/web <<<'{}'
  space_def acme next <<<'{}'
  space_def acme technical/frontend <<<'{}'
  space_def acme technical/backend <<<'{}'
  mksource other >/dev/null
  space_def other <<<'{}'
  wsm install -y acme/ >/dev/null
  wsm install other >/dev/null
}

@test "no SPEC in a space: it and its subspaces, said on stderr" {
  scoped
  cd "$ORGS/acme/spaces/spikes"
  run --separate-stderr wsm ls --columns=space
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/spikes\nacme/spikes/web' ] || { echo "$output"; false; }
  [ "$stderr" = "acme/spikes and below (from the current directory); --space all for every space" ]
  # in a directory of its own with no space below it (a clone's): that space
  mkdir -p "$ORGS/acme/spaces/next/docs"
  cd "$ORGS/acme/spaces/next/docs"
  [ "$(wsm ls --columns=space 2>/dev/null)" = acme/next ]
  # SPEC and --space all as before
  [ "$(wsm ls acme/next --columns=space 2>/dev/null)" = acme/next ]
  [ "$(wsm ls --space all --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 7 ]
}

@test "no SPEC in a directory between spaces: the spaces under it" {
  scoped
  cd "$ORGS/acme/spaces/technical"
  run --separate-stderr wsm ls --columns=space
  [ "$output" = $'acme/technical/backend\nacme/technical/frontend' ] || [ "$output" = $'acme/technical/frontend\nacme/technical/backend' ] || { echo "$output"; false; }
  [ "$stderr" = "acme/technical and below (from the current directory); --space all for every space" ]
}

@test "no SPEC in an organisation's root space: the organisation; outside every organisation: all" {
  scoped
  cd "$ORGS/acme/spaces"
  run --separate-stderr wsm ls --columns=space
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 6 ] && [[ "$output" != *other* ]] || { echo "$output"; false; }
  [ "$stderr" = "acme and below (from the current directory); --space all for every space" ]
  # --json and -q: no line
  run --separate-stderr wsm ls --json
  [ -z "$stderr" ]
  cd "$SPACES"
  run --separate-stderr wsm ls --columns=space
  [ "$(wc -l <<< "$output" | tr -d ' ')" = 7 ] && [ -z "$stderr" ] || { echo "$output"; false; }
  cd "$HOME"
  [ "$(wsm ls --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 7 ]
}

@test "a directory as SPEC (., .., ../x, an absolute path), resolved logically from \$PWD, whatever ANFS_SCOPE says" {
  scoped
  export ANFS_SCOPE=all
  cd "$ORGS/acme/spaces/spikes/web"
  run --separate-stderr wsm ls .. --columns=space
  [ "$status" -eq 0 ] && [ "$output" = $'acme/spikes\nacme/spikes/web' ] || { echo "$output"; false; }
  [ "$stderr" = "acme/spikes and below (from ..); --space all for every space" ]
  [ "$(wsm ls . --columns=space 2>/dev/null)" = acme/spikes/web ]
  [ "$(wsm ls ../../next --columns=space 2>/dev/null)" = acme/next ]
  [ "$(wsm ls "$ORGS/acme/spaces/technical" --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 2 ]
  # logically: acme/technical/next is a link to acme/next; its .. is acme/technical, not acme
  ln -s "$ORGS/acme/spaces/next" "$ORGS/acme/spaces/technical/next"
  cd "$ORGS/acme/spaces/technical/next"
  run --separate-stderr wsm ls .. --columns=space
  [[ "$output" == *acme/technical/backend* && "$output" != *acme/next* ]] || { echo "$output"; false; }
  # outside every organisation: all; a directory that is not there: 1
  [ "$(wsm ls "$HOME" --columns=space 2>/dev/null | wc -l | tr -d ' ')" = 7 ]
  run wsm ls ./nope
  [ "$status" -eq 1 ] && [[ "$output" == *"no directory ./nope"* ]]
}

@test "help: wsm ls --help says each STATE and column; wsm help spaces what causes each and its fix" {
  run wsm ls --help
  [ "$status" -eq 0 ]
  local w
  for w in HARNESS LEASE NEXT STATE ok "not installed" incomplete stale invalid "not in the source" "at and below"; do
    [[ "$output" == *"$w"* ]] || { echo "no $w"; false; }
  done
  run wsm help spaces
  for w in "not installed" incomplete stale invalid "not in the source" "wsm install -f" "wsm id create" "wsm validate" "wsm remove" "live, 2m ago" "expired 3h ago" dead; do
    [[ "$output" == *"$w"* ]] || { echo "no $w"; false; }
  done
}

@test "version: a space's space.yml's blob, in ls --json and show --json (anfs-sbfx0)" {
  space_def acme <<<'id: acmeroot22'
  space_def acme sub <<<'{}'
  wsm install acme >/dev/null
  local blob
  blob=$(git hash-object "$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml")
  [ "$(field acme version)" = "$blob" ]
  [ "$(wsm ls --json 2>/dev/null | yq -p json -r '.[] | select(.space == "acme/sub") | .version')" = "$(git hash-object "$BATS_TEST_TMPDIR/srcs/acme/spaces/sub/space.yml")" ]
  run --separate-stderr wsm show acme --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r .version <<< "$output")" = "$blob" ]
  echo "# changed" >> "$BATS_TEST_TMPDIR/srcs/acme/spaces/space.yml"
  [ "$(field acme version)" != "$blob" ]
}
