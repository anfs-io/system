#!/usr/bin/env bats
# Space ids and wsm event ls: `id:` in space.yml, written once (wsm new, wsm id --new), never
# changed; wsm ls says when one is missing, malformed or shared; `wsm event ls` reads the log of
# the space around . or of the spaces a spec names (lib/anfs/events.sh). wsm move keeps an id:
# move.bats.
# Run: bats packages/wsm/tests/ids.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  space_def acme <<<'id: acmeroot22'
  space_def acme main/tech <<<$'id: acmetech22\nrepositories: []'
  NOID=1 space_def acme main/bare <<<'repositories: []'
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
}

@test "wsm new writes an id, after the header comment; wsm id prints it" {
  run wsm new acme/fresh
  [ "$status" -eq 0 ]
  run wsm id acme/fresh
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^[a-z2-7]{10}$ ]]
  [ "$(yq -r .id "$SD/fresh/space.yml")" = "$output" ]
  [[ "$(sed -n 1p "$SD/fresh/space.yml")" == "# acme/fresh:"* ]]
  [[ "$(sed -n 2p "$SD/fresh/space.yml")" == "id: $output "* ]]
}

@test "wsm id: an id spec, a prefix's SPACE STATUS ID rows (the list flags), the space around .; a space with none is 1" {
  run wsm id acme/main/tech
  [ "$status" -eq 0 ] && [ "$output" = acmetech22 ]
  run wsm id acme/main/
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/main/bare\tno id\t-\nacme/main/tech\tok\tacmetech22' ]
  run wsm id acme/main/ --status='no id'
  [ "$output" = $'acme/main/bare\tno id\t-' ]
  run wsm id acme/main/ --columns=space,id --json
  [ "$output" = '[{"space":"acme/main/bare","id":null},{"space":"acme/main/tech","id":"acmetech22"}]' ]
  wsm install acme/main/tech >/dev/null
  cd "$SPACES/acme/main/tech"
  run wsm id
  [ "$output" = acmetech22 ]
  cd "$SD/main/tech"
  run wsm id
  [ "$output" = acmetech22 ]
  run wsm id acme/main/bare
  [ "$status" -eq 1 ] && [[ "$output" == *"acme/main/bare has no id"$'\n'"next: wsm id --new acme/main/bare"* ]]
  cd "$BATS_TEST_TMPDIR"
  run wsm id
  [ "$status" -eq 1 ] && [[ "$output" == *"not inside a space"* ]]
}

@test "wsm id --new writes only a missing id, never changes one, and twice is the same id" {
  src_git acme
  before=$(cat "$SD/main/tech/space.yml")
  run wsm id --new acme/
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == $'acme\tkept\tacmeroot22' ]]
  [[ "${lines[1]}" =~ ^acme/main/bare$'\t'new$'\t'[a-z2-7]{10}$ ]]
  [[ "${lines[2]}" == $'acme/main/tech\tkept\tacmetech22' ]]
  [[ "$output" == *"next: commit it in "*"srcs/acme (--commit does it)"* ]]
  new=$(yq -r .id "$SD/main/bare/space.yml")
  [ "$(cat "$SD/main/tech/space.yml")" = "$before" ]
  [ "$(cat "$SD/main/bare/space.yml")" = "id: $new"$'\nrepositories: []' ]
  run wsm id --new acme/main/bare
  [ "$status" -eq 0 ] && [[ "$output" == *$'kept\t'"$new"* ]]
  [ "$(yq -r .id "$SD/main/bare/space.yml")" = "$new" ]
  run wsm id --new
  [ "$status" -eq 64 ]
}

@test "wsm id --new records an installed space's coordinator policy (as install does): not outdated; an uninstalled one gets none" {
  NOID=1 space_def acme main/late <<<'agm: {agents: {coordinator: {harness: claude, arm: task}}}'
  wsm install acme/main/late acme/main/bare >/dev/null 2>&1
  [ "$(ls_field acme/main/late coordinator)" = null ]
  NOID=1 space_def acme main/cold <<<'repositories: []'
  run wsm id --new acme/main/
  [ "$status" -eq 0 ]
  local late bare cold
  late=$(yq -r .id "$SD/main/late/space.yml") bare=$(yq -r .id "$SD/main/bare/space.yml") cold=$(yq -r .id "$SD/main/cold/space.yml")
  [ "$(cat "$ANFS_STATE_HOME/leases/$late/coordinator.policy")" = "claude task" ]
  [ "$(cat "$ANFS_STATE_HOME/leases/$bare/coordinator.policy")" = "claude hooks" ]
  [ ! -e "$ANFS_STATE_HOME/leases/$cold" ]
  [[ "$output" == *"acme/main/late: coordinator: claude task"* ]]
  [ "$(ls_field acme/main/late coordinator)" = ok ]
  [ "$(ls_field acme/main/bare coordinator)" = ok ]
  [[ "$(ls_field acme/main/late note)" != *"coordinator outdated"* ]]
  # --json: the rows only
  NOID=1 space_def acme main/json <<<'repositories: []'
  wsm install acme/main/json >/dev/null 2>&1
  run wsm --json id --new acme/main/json
  [ "$status" -eq 0 ]
  [[ "$output" == '[{"space":"acme/main/json","status":"new","id":"'*'"}]' ]]
  [ "$(cat "$ANFS_STATE_HOME/leases/$(yq -r .id "$SD/main/json/space.yml")/coordinator.policy")" = "claude hooks" ]
}

@test "wsm id --new: a {} file becomes the id alone; a malformed id is left, and 1" {
  NOID=1 space_def acme empty <<<'{}'
  printf 'id: Not-An-Id\n' > "$SD/main/bare/space.yml"
  run wsm id --new acme/empty
  [ "$status" -eq 0 ]
  [[ "$(cat "$SD/empty/space.yml")" =~ ^id:\ [a-z2-7]{10}$ ]]
  run wsm id --new acme/main/bare
  [ "$status" -eq 1 ] && [[ "$output" == *"invalid id"* ]]
  [ "$(cat "$SD/main/bare/space.yml")" = "id: Not-An-Id" ]
}

@test "wsm ls: NOTE says no id, invalid id and duplicate id (STATUS unchanged); STATE incomplete, NEXT wsm id --new; --json has id" {
  space_def acme dup <<<'id: acmetech22'
  wsm install acme/main/tech acme/main/bare >/dev/null
  run wsm ls --columns=space,status,note
  [[ "$output" == *$'acme/main/bare\tok\tno id'* ]]
  [[ "$output" == *$'acme/main/tech\tok\tduplicate id (also acme/dup)'* ]]
  [[ "$output" == *$'acme/dup\tnot installed\tduplicate id (also acme/main/tech)'* ]]
  [[ "$output" == *$'acme\tnot installed\t-'* ]]
  run wsm ls
  [[ "$output" == *$'acme/main/bare\tincomplete\t-\t-\twsm id --new acme/main/bare (no id)'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/main/tech\tincomplete\t-\t-\twsm id --new acme/main/tech (duplicate id (also acme/dup): delete one\'s id: line first)'* ]] || { echo "$output"; false; }
  [ "$(ls_field acme/main/tech id)" = acmetech22 ]
  [ "$(ls_field acme/main/bare id)" = null ]
}

@test "wsm ls: a space not installed says not installed, HARNESS -, and no 'no id' (an installed space's problem only)" {
  run wsm ls acme/main/bare
  [ "$status" -eq 0 ] && [ "$output" = $'acme/main/bare\tnot installed\t-\t-\twsm install acme/main/bare (to use it here)' ]
  run wsm ls acme/main/bare --json
  [ "$(yq -p json -r '.[0] | [.status, (.dir | tag), (.note | tag), (.id | tag)] | join(" ")' <<< "$output")" = "not installed !!null !!null !!null" ]
  run wsm ls --status='not installed' --columns=space
  [ "$output" = $'acme\nacme/main/bare\nacme/main/tech' ]
  run wsm show acme/main/bare --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.status, (.dir | tag), (.note | tag)] | join(" ")' <<< "$output")" = "not installed !!null !!null" ]
  run wsm show acme/main/bare
  [[ "$output" == *"not installed"* && "$output" != *"no id"* ]]
  wsm install acme/main/bare >/dev/null
  [ "$(ls_field acme/main/bare status) $(ls_field acme/main/bare note) $(ls_field acme/main/bare state)" = "ok no id incomplete" ]
}

# --- wsm event ls --------------------------------------------------------------------------

# An event through the library, filed in <dir>'s space
emit_at() {
  ANFS_EVENT_LOG=on bash -c 'source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB_DIR/log.sh"; source "$ANFS_LIB_DIR/events.sh"; anfs_event_log --at "$@"' _ "$@"
}

@test "wsm event ls: the space around ., an id spec, a prefix; a space with no id warns" {
  emit_at "$SD/main/tech" report.created r-1
  emit_at "$SD" space.made acme
  emit_at "$BATS_TEST_TMPDIR" other.thing h
  cd "$SD/main/tech"
  run wsm event ls
  [ "$status" -eq 0 ] && [ "${#lines[@]}" -eq 1 ] && [[ "$output" == *$'report.created\tr-1\tacme/main/tech\t'* ]]
  run wsm event ls acme
  [ "${#lines[@]}" -eq 1 ] && [[ "$output" == *space.made* ]]
  run wsm event ls acme/
  [ "$status" -eq 0 ]
  [[ "$output" == *"warning: acme/main/bare has no id, so no events (wsm id --new acme/main/bare)"* ]]
  [[ "$output" == *space.made* && "$output" == *report.created* && "$output" != *other.thing* ]]
  run wsm event ls acme/main/bare
  [ "$status" -eq 1 ]
  run wsm event ls acme/nope
  [ "$status" -eq 1 ]
  cd "$SD/main/bare"
  run wsm event ls
  [ "$status" -eq 1 ] && [[ "$output" == *"has no id, so no events"* ]]
  run wsm __event_spaces acme/main/
  [ "$output" = $'wsm: warning: acme/main/bare has no id, so no events (wsm id --new acme/main/bare)\nacmetech22' ]
}

@test "wsm event ls -f --once ends when the space's event is appended" {
  cd "$SD/main/tech"
  ( exec "$WSM" event ls -f --once --type report.closed --subject r-2 ) > "$BATS_TEST_TMPDIR/bg" 2>&1 3>&- &
  bgpid=$!
  sleep 1.5
  kill -0 "$bgpid"
  emit_at "$SD/main/tech" report.closed r-2 commit=abc
  for _ in $(seq 50); do kill -0 "$bgpid" 2>/dev/null || break; sleep 0.1; done
  ! kill -0 "$bgpid" 2>/dev/null || { kill "$bgpid"; false; }
  wait "$bgpid"
  [[ "$(cat "$BATS_TEST_TMPDIR/bg")" == *$'report.closed\tr-2\tacme/main/tech'* ]]
}

@test "wsm id --new: a file that starts with --- stays one YAML document, the id after it (anfs-a14pw)" {
  NOID=1 space_def acme dashed <<<$'---\nrepositories: []'
  run wsm id --new acme/dashed
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$SD/dashed/space.yml")" = "---" ]
  [[ "$(sed -n 2p "$SD/dashed/space.yml")" =~ ^id:\ [a-z2-7]{10} ]]
  [ "$(yq ea '[.] | length' "$SD/dashed/space.yml" | tail -1)" = 1 ]
  [ "$(yq -r '.repositories | length' "$SD/dashed/space.yml")" = 0 ]
}
