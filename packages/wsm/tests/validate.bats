#!/usr/bin/env bats
# space.yml's schema (packages/wsm/home/.local/share/anfs/tools/wsm/space.schema.yml, anfs-18cb, anfs-98gdy)
# and wsm validate: a space.yml checked against it, composed with each installed package's block
# schema (package.yml meta: section:; the kernel's from this checkout, declared through a stub
# ppm: kernel_blocks), each finding naming the field and the schema's description; what wsm's own
# readers check (the manifest's errors and the old shape, agm.coordinator, wsm.anfs, id:) is
# said with their messages, unchanged; a block whose package is not installed here is a warning.
# Run: bats packages/wsm/tests/validate.bats

load ../../core/tests/sections
load helper
setup() {
  wsm_setup
  sections_setup
  mksource acme >/dev/null
  SD="$BATS_TEST_TMPDIR/srcs/acme/spaces"
  SCHEMA="$BATS_TEST_DIRNAME/../home/.local/share/anfs/tools/wsm/space.schema.yml"
  KERNEL="$BATS_TEST_DIRNAME/../.."
}

@test "the schema: JSON Schema in YAML; the top and wsm:, every key titled and described; the old shape deprecated; the blocks' order" {
  [ "$(yq -r '.["$schema"]' "$SCHEMA")" = https://json-schema.org/draft/2020-12/schema ]
  [ "$(yq -r '.type' "$SCHEMA")" = object ]
  run yq -r '.properties | to_entries | .[] | select(.value.title == null or .value.description == null) | .key' "$SCHEMA"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  local k
  for k in id repositories sections wsm; do
    [ "$(yq -r ".properties.$k.deprecated // false" "$SCHEMA")" = false ]
  done
  [ "$(yq -r '.properties.wsm.properties | keys | join(" ")' "$SCHEMA")" = "on_enter anfs inherit_skills" ]
  [ "$(yq -r '.properties.wsm.properties.inherit_skills.deprecated' "$SCHEMA")" = true ]
  # every old top-level key is the old shape: deprecated, its description naming the new place
  for k in skills stores notices containers machines coordinator mcp agents anfs approvals access rules \
           post_merge dispatcher reports context people dispatch notify guard policy links depends files; do
    [ "$(yq -r ".properties.$k.deprecated" "$SCHEMA")" = true ] || { echo "$k"; false; }
  done
  [ "$(yq -r '.properties.repositories.items.properties.role.deprecated' "$SCHEMA")" = true ]
  [ "$(yq -r '.["x-wsm-blocks"] | join(" ")' "$SCHEMA")" = "wsm psm dsm pcm pmm agm anfsd telemetry rsm cxm hrm" ]
  # each kernel block's schema: an object, its title the block's one-line comment (one line,
  # lowercase start, no final full stop)
  for k in psm dsm pcm pmm agm anfsd rsm cxm hrm; do
    [ "$(yq -r '.type' "$KERNEL/$k/section.schema.yml")" = object ] || { echo "$k"; false; }
    [[ "$(yq -r '.title' "$KERNEL/$k/section.schema.yml")" =~ ^[a-z][^$'\n']*[^.]$ ]] || { echo "$k"; false; }
  done
}

@test "the help topic's keys are the schema's" {
  local k
  run wsm help spaces
  [ "$status" -eq 0 ]
  for k in repositories sections wsm psm; do [[ "$output" == *"  $k:"* ]] || { echo "$k"; false; }; done
  [ "$(yq -r '.properties.repositories.type' "$SCHEMA")" = array ]
  [ "$(yq -r '.properties.sections.type' "$SCHEMA")" = object ]
  for k in on_enter anfs; do
    [[ "$output" == *"    $k:"* ]] && [ "$(yq -r ".properties.wsm.properties.$k.type" "$SCHEMA")" = string ]
  done
  for k in skills inherit; do
    [[ "$output" == *"    $k:"* ]] && [ "$(yq -r ".properties.$k.title" "$KERNEL/psm/section.schema.yml")" != null ]
  done
}

@test "validate: a valid space is one ok row; every block known, each checked by its package's schema" {
  kernel_blocks psm dsm pcm pmm agm anfsd rsm cxm hrm
  space_def acme tech <<'E'
repositories:
  - url: git@example.com:you/thing
    path: repos/thing
sections: {psm: {skills: [acme/brand]}}

# wsm: the space's settings
wsm: {on_enter: ask, anfs: enabled}
psm:
  skills:
    - anfs/pmm-images
    - {repo: ./skills, skills: [a]}
  inherit: true
dsm: {stores: {docs: docs, register: docs}, notices: {demand: [acme]}}
pcm: {containers: [postgres, anfs/nats]}
pmm: {machines: [debian-13]}
agm:
  coordinator: {harness: claude, wake: [report.created, "run.*"], window: 5s, arm: hooks, model: sonnet, budget_usd: 2}
  hooks: {start: {read: [CONTEXT.md]}, before-edit: {guard: {level: block, except: [events]}}}
  mcp: [{name: crm, url: "https://crm.example/mcp"}]
anfsd:
  approvals: {merge: person}
  access: [{path: ~/x, mode: read}]
  routes: [{name: a, on: report.created, wake: coordinator, prompt: hi}]
  post_merge: {core: [tests/all]}
  dispatcher: anfsd
hrm: {people: [{role: CEO, person: jdoe, owner: true}]}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/tech\tok\t-\t-' ] || { echo "$output"; false; }
  # roles are retired: agm.agents is no key of agm's
  space_def acme tech <<<$'agm: {agents: {coordinator: {harness: claude}}}'
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tagm\thas no key agents'* ]] || { echo "$output"; false; }
}

@test "validate: the schema's findings name the field and its description; exit 1" {
  kernel_blocks psm
  space_def acme tech <<'E'
repositories:
  - path: repos/thing
  - url: git@example.com:you/other
    branch: main
psm: {skills: [anfs/x, 3, {skills: [a]}]}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\trepositories\tinvalid repository acme/tech/repos/thing: a url is needed, or a source: (an anfs source\'s id)'* ]]
  [[ "$output" == *$'acme/tech\terror\trepositories[1]\thas no key branch (it takes url, source, name, path, instances)'* ]] || { echo "$output"; false; }
  local d
  # its first sentence (wsm says that much)
  d=$(yq -r '.properties.skills.description' "$KERNEL/psm/section.schema.yml" | tr '\n' ' ' | sed 's/\. .*$//; s/ $//; s/\.$//')
  [[ "$output" == *$'acme/tech\terror\tpsm.skills[1]\tis a number: it takes a string or a map ('"$d"')'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\terror\tpsm.skills[2].repo\tis required'* ]]
  [[ "$output" != *"psm.skills[0]"* ]]
}

@test "validate: a wrong type, a key a closed map does not take, a block whose package is not here (a warning, kept)" {
  kernel_blocks dsm
  space_def acme tech <<'E'
repositories: {url: x}
wsm: {other: 1}
dsm: {stores: {docs: d}, colour: blue}
notes: {mine: 1}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\trepositories\tis a map: it takes a list (Git repositories cloned into the space\'s directory by wsm install)'* ]]
  [[ "$output" == *$'acme/tech\terror\twsm\thas no key other (it takes on_enter, anfs)'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\terror\tdsm\thas no key colour (it takes stores, notices)'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\twarning\tnotes\tthe notes package\'s block, and no package installed here declares it (notes not installed): not checked, kept'* ]]
  space_def acme tech <<'E'
notes: {mine: 1}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *$'warning\tnotes'* ]]
}

@test "validate: the manifest's errors and the old shape, as wsm ls and install say them; once each, not again from the schema" {
  space_def acme tech <<'E'
depends: [x]
repositories:
  - {url: git@example.com:you/thing, ref: main}
  - {url: git@example.com:you/docs, role: docs}
containers: [postgres]
wsm: {inherit_skills: false}
links: [docs/]
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tdepends\tdepends: is gone (no space used it): install each space you need'* ]]
  [[ "$output" == *$'acme/tech\terror\trepositories\trepositories: git@example.com:you/thing: ref: is gone (no space used it): what is checked out is yours'* ]]
  [[ "$output" == *$'acme/tech\terror\trepositories\trepositories: git@example.com:you/docs: role: is the old shape: docs and register are dsm.stores'*"(wsm migrate)"* ]]
  [[ "$output" == *$'acme/tech\terror\tcontainers\tcontainers: is the old shape: pcm.containers now (wsm migrate)'* ]]
  [[ "$output" == *$'acme/tech\terror\twsm.inherit_skills\twsm.inherit_skills: is the old shape: psm.inherit now (wsm migrate)'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\terror\tlinks\tlinks: is gone: a source in the space is a repositories entry'* ]]
  [ "$(grep -c 'containers' <<< "$output")" -eq 1 ]
  [ "$(grep -c 'ref:' <<< "$output")" -eq 1 ]
  [ "$(grep -c 'role:' <<< "$output")" -eq 1 ]
  [ "$(grep -c 'inherit_skills' <<< "$output")" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tspace.yml\tnot in the tree: docs'* ]]
  # wsm ls's note is still the first of the manifest's
  run wsm ls acme/tech --columns=status,note </dev/null
  [[ "$output" == $'invalid\tnot in the tree: docs'* ]]
  run wsm ls acme/tech </dev/null
  [[ "$output" == $'acme/tech\tinvalid\t-\t-\twsm validate acme/tech (not in the tree: docs'* ]]
}

@test "validate: every old top-level key is an error naming its block and wsm migrate; wsm ls's NEXT is wsm migrate" {
  local k
  for k in skills:psm.skills stores:dsm.stores notices:dsm.notices machines:pmm.machines \
           coordinator:agm.coordinator mcp:agm.mcp agents:agm.coordinator anfs:wsm.anfs \
           approvals:anfsd.approvals access:anfsd.access rules:anfsd.routes post_merge:anfsd.post_merge \
           dispatcher:anfsd.dispatcher reports:rsm.reports context:cxm.context people:hrm.people \
           dispatch:anfsd.routes guard:agm.hooks.before-edit.guard; do
    space_def acme tech <<<"${k%%:*}: x"
    run wsm validate acme/tech </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *$'acme/tech\terror\t'"${k%%:*}"$'\t'"${k%%:*}: is the old shape: ${k#*:} now (wsm migrate)"* ]] || { echo "$k: $output"; false; }
  done
  space_def acme tech <<<'policy: {guard: warn}'
  run wsm validate acme/tech </dev/null
  [[ "$output" == *$'error\tpolicy\tpolicy: is the old shape: its guard agm.hooks.before-edit.guard'* ]]
  space_def acme tech <<<'notify: [approval.requested]'
  run wsm validate acme/tech </dev/null
  [[ "$output" == *$'error\tnotify\tnotify: is gone: a notification is a route, anfsd.routes'* ]]
  run wsm ls acme/tech </dev/null
  [[ "$output" == $'acme/tech\tinvalid\t-\t-\twsm validate acme/tech (notify: is gone'* ]]
  space_def acme tech <<<'stores: {docs: docs}'
  run wsm ls acme/tech </dev/null
  [ "$output" = $'acme/tech\tinvalid\t-\t-\twsm migrate acme/tech (stores: is the old shape: dsm.stores now (wsm migrate))' ] || { echo "$output"; false; }
}

@test "validate: agm.coordinator and wsm.anfs are warned about with today's words; an invalid id is an error" {
  space_def acme tech <<'E'
id: NOT-AN-ID
wsm: {anfs: maybe}
agm: {coordinator: {harness: claude, color: red}}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\twarning\tagm.coordinator\tagm.coordinator: has no key color (it takes harness wake window arm): treated as none'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\twarning\twsm.anfs\twsm.anfs: is enabled or none: treated as none'* ]]
  [[ "$output" == *$'acme/tech\terror\tid\tacme/tech has an invalid id: \'NOT-AN-ID\' (10 of a-z0-9)'* ]]
  [ "$(grep -c 'coordinator' <<< "$output")" -eq 1 ]
  [ "$(grep -c 'anfs' <<< "$output")" -eq 1 ]
}

@test "validate: anfsd's block is anfsd's schema's to check: a warning when anfsd is not here, its errors when it is" {
  space_def acme tech <<'E'
anfsd:
  dispatcher: sometimes
  routes: {not: a list}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/tech\twarning\tanfsd\tthe anfsd package\'s block, and no package installed here declares it (anfsd not installed): not checked, kept' ] || { echo "$output"; false; }
  kernel_blocks anfsd
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tanfsd.dispatcher\tsometimes is not one of anfsd, none'* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\terror\tanfsd.routes\tis a map: it takes a list'* ]]
}

@test "validate: a retired block left (rsm:, cxm:) is a warning each, naming its routines and the commands that move it (beret)" {
  space_def acme tech <<'E'
rsm:
  reports:
    - {name: weekly, report: weekly-summary, schedule: "weekly mon 06:00"}
cxm:
  context: {schedule: every 6h}
E
  run wsm validate acme/tech </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\twarning\trsm\trsm: is retired: its reports: entries are routines now (each definition the routine anfs/<definition>, its schedule and audience kept), in agm.routines: agm routine migrate -n prints them; then wsm section set acme/tech agm'*"and wsm section set acme/tech rsm --value null"* ]] || { echo "$output"; false; }
  [[ "$output" == *$'acme/tech\twarning\tcxm\tcxm: is retired: its context: is the routine anfs/context now (its schedule kept)'*"wsm section set acme/tech cxm --value null"* ]] || { echo "$output"; false; }
  # none left: no such row
  space_def acme tech <<'E'
agm: {routines: [{routine: anfs/weekly-summary, schedule: "weekly mon 06:00"}]}
E
  run wsm validate acme/tech </dev/null
  [[ "$output" != *"is retired"* ]] || { echo "$output"; false; }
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
  kernel_blocks psm
  space_def acme a <<<'repositories: []'
  space_def acme b <<<'wsm: {anfs: [x]}'
  run wsm validate acme/ </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *$'acme/a\tok'* ]]
  [[ "$output" == *$'acme/b\twarning\twsm.anfs'* ]]
  cd "$SD/a"
  run wsm validate </dev/null
  [ "$status" -eq 0 ] && [ "$output" = $'acme/a\tok\t-\t-' ]
  space_def acme c <<<'psm: {skills: [7]}'
  run wsm validate acme/c --json </dev/null
  [ "$status" -eq 1 ]
  [ "$(yq -p json -r '.[0].field' <<< "$output")" = 'psm.skills[0]' ]
  [ "$(yq -p json -r '.[0].description' <<< "$output")" = "$(yq -r '.properties.skills.description' "$KERNEL/psm/section.schema.yml")" ]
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

@test "validate: the reader's enum, pattern and minLength (a schema of its own, _WSM_SCHEMA)" {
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
  _WSM_SCHEMA="$BATS_TEST_TMPDIR/s.yml" run wsm validate acme/tech </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/tech\terror\tmode\tmedium is not one of fast, slow (How it runs)'* ]]
  [[ "$output" == *$'acme/tech\terror\tname\t\'Bad1\' is not valid (Its name)'* ]]
  [[ "$output" == *$'acme/tech\terror\ttags[0]\tis empty (A tag)'* ]]
  [[ "$output" == *$'acme/tech\terror\ttags[2]\tis true or false: it takes a string or a number (Tags)'* ]]
  [[ "$output" != *"tags[1]"* ]]
  # a top-level key the schema does not know is a block whose package is not here
  [[ "$output" == *$'acme/tech\twarning\tid\tthe id package\'s block'* ]]
}
