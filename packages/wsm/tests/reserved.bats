#!/usr/bin/env bats
# A space may not be named as one of a space's resources in the anfs ui's URLs (anfs-r569a): a path
# is /<org>/<space path>/<resource>, read segment by segment, and a resource's name (items, docs,
# containers, ...) ends the space path. The names are the kinds register's (core's
# distro/lib/anfs/kinds, then the installed packages' declarations: wim's items, dsm's docs and
# register here, as its cache holds them) and the kernel's reserved-names' `resource` lines (the ui's pages
# of no kind: events); wsm create refuses one at any level of the path, wsm validate says it of a
# space already there.
# Run: bats packages/wsm/tests/reserved.bats

load helper
load ../../core/tests/kinds
bats_require_minimum_version 1.5.0
setup() {
  wsm_setup
  mksource acme >/dev/null
  mkdir -p "$ANFS_STATE_HOME/kinds"
  printf '%s\n' "items record item wim - store=dsm package=anfs/wim" "docs record document dsm - package=anfs/dsm" \
    "register record notice dsm - package=anfs/dsm" > "$ANFS_STATE_HOME/kinds/declared"
  # the kinds pcm, pmm, psm, wsm and iso declare, as if installed (anfs-k61py: core names none)
  seed_kinds pcm pmm psm wsm iso
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
}

@test "wsm create: a resource's name is refused, naming the clash; nothing is written" {
  run wsm create acme/items </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'items' cannot be a space's name: /acme/.../items is wim's items page in the anfs ui"* ]]
  [[ "$output" == *"anfs kind list"* ]]
  [ ! -e "$SD/items" ]
  # a field error (anfs-sbfx0): under --json stderr's last line names the field and its code
  run --separate-stderr wsm create acme/items --json </dev/null
  [ "$status" -eq 64 ]
  [ "$(printf '%s\n' "$stderr" | tail -n 1 | jq -r '"\(.field) \(.code)"')" = "space reserved" ]
  run wsm create acme/containers </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'containers' cannot be a space's name: /acme/.../containers is pcm's containers page"* ]]
  # every kind of the register, core's (stacks) as much as a package's (machines: pmm's, anfs-k61py), and the ui's events
  run wsm create acme/machines </dev/null
  [ "$status" -eq 64 ]
  run wsm create acme/stacks </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"/acme/.../stacks is the ui's stacks page"* ]]
  run wsm create acme/events </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"/acme/.../events is the ui's events page"* ]]
  # a store's records on the ui's generic pages (beret T047): dsm's, a line of reserved-names
  run wsm create acme/records </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'records' cannot be a space's name: /acme/.../records is dsm's records page"* ]]
}

@test "wsm create: refused at any level of the path; a name that only contains one is not" {
  space_def acme clients <<<'{}'
  run wsm create acme/clients/docs </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'docs' cannot be a space's name"* ]]
  [ ! -e "$SD/clients/docs" ]
  run wsm create acme/clients/acme-docs </dev/null
  [ "$status" -eq 0 ]
  [ -f "$SD/clients/acme-docs/space.yml" ]
  # the top's words (admin, help) are an organisation's, not a space's: free here
  run wsm create acme/admin </dev/null
  [ "$status" -eq 0 ]
}

@test "wsm validate: a space already named as a resource is an error on its id" {
  space_def acme register <<<'{}'
  space_def acme fine <<<'{}'
  run wsm validate acme/register </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == "acme/register"$'\t'"error"$'\t'"id"$'\t'"'register' cannot be a space's name"* ]]
  run wsm validate acme/fine </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/fine\tok\t-\t-' ]
}

@test "the reserved-names file: every resource line names whose page it is, every name line whose keyword; the top's words stay one a line for anfs organization create" {
  local file="$BATS_TEST_DIRNAME/../../../distro/lib/anfs/reserved-names" word where whose n=0
  while read -r word where whose; do
    [[ -z "$word" || "$word" == \#* ]] && continue
    case "$where" in
      top) [ -z "$whose" ] ;;
      resource) [ -n "$whose" ]; n=$((n + 1)) ;;
      name) [ -n "$whose" ] ;;
      *) echo "bad line: $word $where $whose"; return 1 ;;
    esac
  done < "$file"
  [ "$n" -gt 0 ]
}
