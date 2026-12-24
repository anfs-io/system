#!/usr/bin/env bats
# space.yml's schema (packages/wsm/home/.local/share/wsm/space.schema.yml, anfs-18cb) and wsm
# validate: a space.yml checked against it, each finding naming the field and the schema's
# description; what wsm's own readers check (the manifest's errors, coordinator:, anfs:, id:) is
# said with their messages, unchanged; anfsd's keys are anfsd's to check.
# Run: bats packages/wsm/tests/validate.bats

load helper
setup() {
  wsm_setup
  mksource acme >/dev/null
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  SCHEMA="$BATS_TEST_DIRNAME/../home/.local/share/wsm/space.schema.yml"
}

@test "the schema: JSON Schema in YAML; every key has a title and a description; anfsd's keys are marked anfsd's" {
  [ "$(yq -r '.["$schema"]' "$SCHEMA")" = https://json-schema.org/draft/2020-12/schema ]
  [ "$(yq -r '.type' "$SCHEMA")" = object ]
  run yq -r '.properties | to_entries | .[] | select(.value.title == null or .value.description == null) | .key' "$SCHEMA"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  for k in id repositories skills links containers machines coordinator anfs; do
    [ "$(yq -r ".properties.$k.title" "$SCHEMA")" != null ]
    [ "$(yq -r ".properties.$k[\"x-anfs-owner\"]" "$SCHEMA")" = null ]
  done
  # each top-level key is a resource, read by one tool (anfs-pvkbg): another tool's is marked
  for k in access agents rules approvals dispatcher notify post_merge; do
    [ "$(yq -r ".properties.$k[\"x-anfs-owner\"]" "$SCHEMA")" = anfsd ]
  done
  for k in stores notices; do [ "$(yq -r ".properties.$k[\"x-anfs-owner\"]" "$SCHEMA")" = dsm ]; done
  [ "$(yq -r '.properties.agents.properties.hooks["x-anfs-owner"]' "$SCHEMA")" = agm ]
  [ "$(yq -r '.properties.guard["x-wsm-check"]' "$SCHEMA")" = old ]
  [ "$(yq -r '.properties.reports["x-anfs-owner"]' "$SCHEMA")" = rsm ]
  [ "$(yq -r '.properties.people["x-anfs-owner"]' "$SCHEMA")" = hrm ]
  # the old shape, still read: wsm validate warns about it (wsm migrate)
  for k in policy dispatch; do [ "$(yq -r ".properties.$k[\"x-wsm-check\"]" "$SCHEMA")" = old ]; done
  [ "$(yq -r '.properties.repositories.items.properties.role["x-wsm-check"]' "$SCHEMA")" = old ]
  for k in depends files; do
    [ "$(yq -r ".properties.$k.deprecated" "$SCHEMA")" = true ]
  done
}

@test "the schema's reference pattern is the one wsm's manifest read refuses with" {
  local p
  p=$(yq -r '.properties.containers.items.pattern' "$SCHEMA")
  [ "$p" = "$(yq -r '.properties.machines.items.pattern' "$SCHEMA")" ]
  [ "$(grep -c -F "test(\"$p\")" "$WSM")" -eq 2 ]
}

@test "the help topic's keys are the schema's" {
  local k
  run wsm help spaces
  [ "$status" -eq 0 ]
  for k in repositories skills containers machines; do
    [[ "$output" == *"  $k:"* ]]
    [ "$(yq -r ".properties.$k.type" "$SCHEMA")" = array ]
  done
}

@test "validate: a valid space is one ok row; every key, anfsd's too, is known" {
  space_def acme tech <<'E'
repositories:
  - url: git@example.com:you/thing
    path: repos/thing
skills:
  - anfs/pmm-images
  - {repo: ./skills, skills: [a]}
containers: [postgres, anfs/nats]
machines: [debian-13]
coordinator: {harness: claude, wake: [report.created, "run.*"], window: 5s, arm: hooks}
anfs: enabled
dispatcher: anfsd
stores: {docs: docs, register: docs}
notices: {demand: [acme]}
approvals: {merge: person}
access: [{path: ~/x, mode: read}]
agents: {maintainer: {harness: acme-agent}, hooks: {start: {read: [CONTEXT.md]}, before-edit: {guard: {level: block, except: [events]}}}}
rules: [{name: a, on: report.created, wake: maintainer, prompt: hi}]
notify: [approval.requested]
post_merge: {core: [tests/all]}
people: [{role: CEO, person: jdoe, owner: true}]
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/tech\tok\t-\t-' ]
}

@test "validate: the schema's findings name the field and its description; exit 1" {
  space_def acme tech <<'E'
repositories:
  - path: repos/thing
  - url: git@example.com:you/other
    branch: main
skills: [anfs/x, 3, {skills: [a]}]
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\trepositories\tinvalid repository acme/tech/repos/thing: a url is needed, or a source: (an anfs source\'s id)'* ]]
  [[ "$output" == *$'acme/tech\terror\trepositories[1]\thas no key branch (it takes url, source, name, path, role)'* ]]
  [[ "$output" == *$'acme/tech\terror\tskills[1]\tis a number: it takes a string or a map (Agent skills installed into the space\'s directory (wsm skill install), and into each subspace\'s that inherits them (wsm.inherit_skills))'* ]]
  [[ "$output" == *$'acme/tech\terror\tskills[2].repo\tis required'* ]]
  [[ "$output" != *"skills[0]"* ]]
}

@test "validate: a wrong type, an enum, a key the schema does not know (a warning, kept)" {
  space_def acme tech <<'E'
repositories: {url: x}
notes: mine
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\trepositories\tis a map: it takes a list (Git repositories cloned into the space\'s directory by wsm install)'* ]]
  [[ "$output" == *$'acme/tech\twarning\tnotes\tnot a key of space.yml: kept, wsm does not read it'* ]]
  space_def acme tech <<'E'
notes: mine
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *$'warning\tnotes'* ]]
}

@test "validate: the manifest's errors, as wsm ls and install say them; once each, not again from the schema" {
  space_def acme tech <<'E'
depends: [x]
repositories:
  - {url: git@example.com:you/thing, ref: main}
containers: [Bad_Name]
links: [docs/]
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tdepends\tdepends: is gone (no space used it): install each space you need'* ]]
  [[ "$output" == *$'acme/tech\terror\trepositories\trepositories: git@example.com:you/thing: ref: is gone (no space used it): what is checked out is yours'* ]]
  [[ "$output" == *$'acme/tech\terror\tcontainers\tcontainers: an entry is a name or source/name (a reference: the resource is pcm\'s)'* ]]
  [[ "$output" == *$'acme/tech\terror\tlinks\tlinks: is gone: a source in the space is a repositories entry'* ]]
  [ "$(grep -c 'containers' <<< "$output")" -eq 1 ]
  [ "$(grep -c 'ref:' <<< "$output")" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tspace.yml\tnot in the tree: docs'* ]]
  # wsm ls's note is still the first of the manifest's
  run wsm ls acme/tech --columns=status,note </dev/null
  [[ "$output" == $'invalid\tnot in the tree: docs'* ]]
  run wsm ls acme/tech </dev/null
  [[ "$output" == $'acme/tech\tinvalid\t-\t-\twsm validate acme/tech (not in the tree: docs'* ]]
}

@test "validate: coordinator: and anfs: are warned about with today's words; an invalid id is an error" {
  space_def acme tech <<'E'
id: NOT-AN-ID
coordinator: {harness: claude, color: red}
anfs: maybe
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\twarning\tcoordinator\tcoordinator: has no key color (it takes harness wake window arm): treated as none'* ]]
  [[ "$output" == *$'acme/tech\twarning\tanfs\tanfs: is enabled or none: treated as none'* ]]
  [[ "$output" == *$'acme/tech\terror\tid\tacme/tech has an invalid id: \'NOT-AN-ID\' (10 of a-z0-9)'* ]]
  [ "$(grep -c 'coordinator' <<< "$output")" -eq 1 ]
}

@test "validate: anfsd's keys are not checked by wsm" {
  space_def acme tech <<'E'
dispatcher: sometimes
rules: {not: a list}
approvals: {merge: maybe, other: x}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/tech\tok\t-\t-' ]
}

@test "validate: a repository path that leaves the space, as install says it" {
  space_def acme tech <<'E'
repositories:
  - {url: git@example.com:you/thing, path: ../out}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\trepositories\tinvalid repository acme/tech/../out: a path inside the space is needed'* ]]
}

@test "validate: a prefix is a row per space; no SPEC is the space at .; --json carries the description" {
  space_def acme a <<<'repositories: []'
  space_def acme b <<<'anfs: [x]'
  run wsm validate acme/ </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *$'acme/a\tok'* ]]
  [[ "$output" == *$'acme/b\twarning\tanfs'* ]]
  cd "$SD/a"
  run wsm validate </dev/null
  [ "$status" -eq 0 ] && [ "$output" = $'acme/a\tok\t-\t-' ]
  space_def acme c <<<'skills: [7]'
  run wsm validate acme/c --json </dev/null
  [ "$status" -eq 1 ]
  [ "$(yq -p json -r '.[0].field' <<< "$output")" = 'skills[0]' ]
  [ "$(yq -p json -r '.[0].description' <<< "$output")" = "Agent skills installed into the space's directory (wsm skill install), and into each subspace's that inherits them (wsm.inherit_skills)." ]
  cd "$BATS_TEST_TMPDIR"
  run wsm validate </dev/null
  [ "$status" -eq 64 ]
}

@test "validate: an empty space.yml and one that is not a map" {
  NOID=1 space_def acme e <<<''
  run wsm validate acme/e </dev/null
  [ "$status" -eq 0 ]
  printf -- '- a\n' > "$SD/e/space.yml"
  run wsm validate acme/e </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/e\terror\tspace.yml\tis a list: it takes a map'* ]]
}

@test "validate: the reader's enum, pattern and minLength (a schema of its own, WSM_SCHEMA)" {
  cat > "$BATS_TEST_TMPDIR/s.yml" <<'E'
type: object
properties:
  mode: {description: How it runs. More text., type: string, enum: [fast, slow]}
  name: {description: Its name., type: string, pattern: "^[a-z]+$"}
  tags:
    description: Tags.
    type: array
    items:
      oneOf:
        - {description: A tag., type: string, minLength: 1}
        - {type: integer}
E
  space_def acme tech <<'E'
mode: medium
name: Bad1
tags: ["", 3, true]
E
  WSM_SCHEMA="$BATS_TEST_TMPDIR/s.yml" run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tmode\tmedium is not one of fast, slow (How it runs)'* ]]
  [[ "$output" == *$'acme/tech\terror\tname\t\'Bad1\' is not valid (Its name)'* ]]
  [[ "$output" == *$'acme/tech\terror\ttags[0]\tis empty (A tag)'* ]]
  [[ "$output" == *$'acme/tech\terror\ttags[2]\tis true or false: it takes a string or a number (Tags)'* ]]
  [[ "$output" != *"tags[1]"* ]]
  [[ "$output" == *$'acme/tech\twarning\tid\tnot a key of space.yml'* ]]
}
