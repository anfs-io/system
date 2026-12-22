#!/usr/bin/env bats
# A space may not be named as one of a space's resources in the anfs ui's URLs (anfs-r569a): a path
# is /<org>/<space path>/<resource>, read segment by segment, and a resource's name (items, docs,
# containers, ...) ends the space path. The names are the kernel's reserved-names' `resource`
# lines (distro/lib/anfs/reserved-names, which the ui reads too); wsm new refuses one at any level
# of the path, wsm validate says it of a space already there.
# Run: bats packages/wsm/tests/reserved.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
}

@test "wsm new: a resource's name is refused, naming the clash; nothing is written" {
  run wsm new acme/items </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'items' cannot be a space's name: /acme/.../items is dsm's items page in the anfs ui"* ]]
  [[ "$output" == *"reserved-names"* ]]
  [ ! -e "$SD/items" ]
  run wsm new acme/containers </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'containers' cannot be a space's name: /acme/.../containers is the ui's containers page"* ]]
}

@test "wsm new: refused at any level of the path; a name that only contains one is not" {
  space_def acme clients <<<'{}'
  run wsm new acme/clients/docs </dev/null
  [ "$status" -eq 64 ]
  [[ "$output" == *"'docs' cannot be a space's name"* ]]
  [ ! -e "$SD/clients/docs" ]
  run wsm new acme/clients/acme-docs </dev/null
  [ "$status" -eq 0 ]
  [ -f "$SD/clients/acme-docs/space.yml" ]
  # the top's words (admin, help) are an organisation's, not a space's: free here
  run wsm new acme/admin </dev/null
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

@test "the reserved-names file: every resource line names whose page it is; the top's words stay one a line for anfs organization add" {
  local file="$BATS_TEST_DIRNAME/../../../distro/lib/anfs/reserved-names" word where whose n=0
  while read -r word where whose; do
    [[ -z "$word" || "$word" == \#* ]] && continue
    case "$where" in
      top) [ -z "$whose" ] ;;
      resource) [ -n "$whose" ]; n=$((n + 1)) ;;
      *) echo "bad line: $word $where $whose"; return 1 ;;
    esac
  done < "$file"
  [ "$n" -gt 0 ]
}
