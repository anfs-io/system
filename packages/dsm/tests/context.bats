#!/usr/bin/env bats
# dsm context gather|show|update|render (beret, 1z8u88k7lm; cxm's cxm.bats moved): a space's
# context from fixture git repos (context-helper.bash's acme: its store, a code repo app, its
# space.yml in a source ~/src linked into the space): gather, the record, the schema's rules,
# the summary, CONTEXT.md, the events. No agent, no model, no network.
#   bats packages/dsm/tests/context.bats </dev/null

load context-helper
bats_require_minimum_version 1.5.0
setup() { context_setup; }

CTX() { cat "$HOME/src/spaces/acme/CONTEXT.md"; }
# the context records (records/<id>-<time>-<space>.md, FORMAT.md 1): their names, oldest first;
# recpath <name>: one's file
records() { local f; for f in "$HOME/spaces/acme/docs/records/"*-20*-acme.md; do [ -e "$f" ] && basename "$f" | cut -c12-; done | sort | tr '\n' ' '; }
recpath() { local f; for f in "$HOME/spaces/acme/docs/records/"*-"$1"; do [ -e "$f" ] && { printf '%s' "$f"; return 0; }; done; return 1; }

@test "help: the context group in dsm -h (at most 40 lines), each command within its sizes" {
  run dsm -h
  [ "$status" -eq 0 ]
  [[ "$output" == *"context      A space's context"* ]]
  (( ${#lines[@]} <= 40 ))
  local c
  for c in gather show update render; do
    run dsm context "$c" -h
    [ "$status" -eq 0 ]
    (( ${#lines[@]} <= 25 ))
    run dsm context "$c" --help
    (( ${#lines[@]} <= 60 ))
  done
}

@test "gather: a record of anfs/context in the store, committed there; CONTEXT.md is render's" {
  run dsm context gather --space acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme"*"written"* ]] || { echo "$output"; false; }
  [ "$(records)" = "2026-12-15t0600-acme.md " ]
  local rec; rec=$(recpath 2026-12-15t0600-acme.md)
  # a document of kind context: type and kind first, then the kind's fields in the schema's order
  [ "$(yq --front-matter=extract -r '.type + " " + .kind + " " + .space + " " + .store + " " + .window.from.at + " " + .generated.by' "$rec")" = "document context acme acme/docs 2026-12-01T06:00:00+08:00 dsm" ]
  [ "$(yq --front-matter=extract -r 'keys | join(" ")' "$rec")" = "type kind id title created_at generated description space_id window space store definition digest summary facts" ] ||
    { yq --front-matter=extract -r 'keys | join(" ")' "$rec"; false; }
  [[ "$(yq --front-matter=extract -r .digest "$rec")" == sha256:* ]]
  [ "$(yq --front-matter=extract -o=json -I=0 .definition "$rec")" = '{"since":"14d","repos":"all","events":[]}' ]
  # dsm reads it as a document of its kind, and its store stays valid
  [ "$(cd "$HOME/spaces/acme/docs" && dsm document list --kind context --json | jq -r '.[].path')" = "${rec#"$HOME/spaces/acme/docs/"}" ]
  (cd "$HOME/spaces/acme/docs" && dsm validate >/dev/null)
  [ "$(git -C "$HOME/spaces/acme/docs" log -1 --format=%s)" = "context: acme, 2026-12-15T06:00:00+08:00" ]
  [ -z "$(git -C "$HOME/spaces/acme/docs" status --porcelain)" ]
  # the facts: the window's, dsm fact list's (no --entry), the items open, the composition
  [ "$(yq --front-matter=extract -o=json -I=0 '.facts.store | [.open, .done, (.added | map(.id)), (.needs_person | map(.id))]' "$rec")" = '[2,["acme-d0n1","acme-n0ev"],["acme-0pen","acme-d0n1","acme-n0ev","acme-w41t"],["acme-w41t"]]' ] ||
    { yq --front-matter=extract -o=json -I=0 '.facts.store' "$rec"; false; }
  [ "$(yq --front-matter=extract -o=json -I=0 '.facts.activity.items | map("\(.id):\(.commits)")' "$rec")" = '["acme-d0n1:2","acme-0pen:1"]' ] ||
    { yq --front-matter=extract -o=json -I=0 '.facts.activity' "$rec"; false; }
  [ ! -e "$HOME/src/spaces/acme/CONTEXT.md" ]
}

@test "gather --json: what the routine's skill step reads; -n writes nothing; --since a duration" {
  run dsm context gather --space acme --since 2d -n --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.dry_run) \(.changed) \(.record) \(.window.from.at)"')" = "true true 2026-12-15t0600-acme.md 2026-12-13T06:00:00+08:00" ]
  [ "$(jf "$output" '.facts.store.open')" = 2 ]
  [ -z "$(records)" ]
  run dsm context gather --space acme --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.space) \(.changed) \(.record == (.path | split("/") | .[-2:] | join("/")))"')" = "acme true true" ]
  [ -f "$(jf "$output" .path)" ]
  run dsm context gather --space acme --json
  [ "$(jf "$output" .changed)" = false ]
  run dsm context gather --space acme --since yesterday
  [ "$status" -eq 64 ]
  [[ "$output" == *"--since yesterday: a duration"* ]]
}

@test "the reports: the store's documents of kind report, the latest of each entry (no record kind of their own)" {
  local d="$HOME/spaces/acme/docs/records" at
  for at in 2026-12-14T06:00:00+08:00 2026-12-15T06:00:00+08:00; do
    printf -- '---\ntype: document\nkind: report\nid: r%09d\ntitle: Weekly %s\nentry: weekly\nwindow_to_at: "%s"\ncoverage: 0.5\n---\n\n# Weekly\n' \
      "${at:8:2}" "${at:0:10}" "$at" > "$d/r0000000${at:8:2}-weekly.md"
  done
  run dsm context gather --space acme -n --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '.facts.reports | map("\(.entry) \(.id) \(.end) \(.coverage)") | join(",")')" = "weekly r000000015 2026-12-15T06:00:00+08:00 0.5" ] ||
    { jf "$output" .facts.reports; false; }
}

@test "the schema says what a record is: its kind dsm generates, its fields; a record breaking its rules is never written" {
  # a field the kind context has not: refused (70), nothing written
  context_schema_as schema.json '.properties.digest["x-anfs-kinds"] = ["release"]'
  run dsm context gather --space acme
  [ "$status" -eq 70 ]
  [[ "$output" == *"its record breaks the document kind context: "*"digest"* ]] || { echo "$output"; false; }
  [ -z "$(records)" ]
  # a field the kind requires that gather does not give: refused
  context_schema_as schema.json '.properties.audience = {"type": "string"} | .required += ["audience"]'
  run dsm context gather --space acme
  [ "$status" -eq 70 ]
  [[ "$output" == *"audience"* ]] || { echo "$output"; false; }
  [ -z "$(records)" ]
  # the kind context not one the schemas say dsm generates: 69, naming it
  context_schema_as schema.json '.'
  context_schema_as schema.yml '.capabilities.generated.by.context = "rsm"'
  run dsm context gather --space acme
  [ "$status" -eq 69 ]
  [[ "$output" == *"no kind context dsm generates"* ]] || { echo "$output"; false; }
  [ -z "$(records)" ]
}

@test "gather: unchanged facts write nothing; a change writes a new record" {
  dsm context gather --space acme
  local before
  before=$(git -C "$HOME/spaces/acme/docs" rev-parse HEAD)
  export _DSM_NOW=$(( _DSM_NOW + 600 ))
  run dsm context gather --space acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"unchanged"* ]]
  [ "$(records)" = "2026-12-15t0600-acme.md " ]
  [ "$(git -C "$HOME/spaces/acme/docs" rev-parse HEAD)" = "$before" ]
  commit_at spaces/acme/app 6600 "$(printf 'more api\n\nDsm-Item: acme-d0n1')" src/more.rb 'more\n'
  run dsm context gather --space acme
  [ "$status" -eq 0 ]
  [ "$(records)" = "2026-12-15t0600-acme.md 2026-12-15t0610-acme.md " ]
  dsm context render --space acme
  [[ "$(CTX)" == *"acme-d0n1: The API (3 commits)"* ]]
  [[ "$(CTX)" == *"from acme/docs:records/"*"-2026-12-15t0610-acme.md"* ]]
}

@test "render: CONTEXT.md beside space.yml (its source), from the latest record; --commit commits only it; unchanged is a no-op" {
  run dsm context render --space acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"no context record"* ]]
  dsm context gather --space acme
  echo staged > "$HOME/src/other"; git -C "$HOME/src" add other
  run dsm context render --space acme --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"written"* ]]
  [ "$(git -C "$HOME/src" show --name-only --format= HEAD)" = spaces/acme/CONTEXT.md ]
  [ "$(git -C "$HOME/src" log -1 --format=%s)" = "dsm: CONTEXT.md of acme" ]
  [ "$(git -C "$HOME/src" status --porcelain)" = "A  other" ]
  run CTX
  [[ "${lines[0]}" == "<!-- Written by dsm from acme/docs:records/"*"-2026-12-15t0600-acme.md (dsm context render)"* ]]
  [[ "$output" == *"# Context: acme"* ]]
  [[ "$output" == *"acme makes the API and the CLI"* ]]          # AGENTS.md's first paragraph
  [[ "$output" == *"- acme-d0n1: The API (2 commits)"* ]]
  [[ "$output" == *"Waiting on the person: acme-w41t."* ]]
  [[ "$output" == *"D1. One API (records/core.md)"* ]]
  [[ "$output" == *"Languages: ruby 100%."* ]]
  [[ "$output" == *"carries the trailer Dsm-Item: <id>"* ]]
  run dsm context render --space acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"unchanged"* ]]
  run dsm context render --space acme -n
  [[ "$output" == *"# Context: acme"* ]]
  # from the space's directory, no --space
  cd "$HOME/spaces/acme/app"
  run dsm context render -n
  [ "$status" -eq 0 ]
  [[ "$output" == *"# Context: acme"* ]]
}

@test "composition: the detectors' topics (Anchor.toml, anchor-lang), languages by extension" {
  commit_at spaces/acme/app 6000 "program" Anchor.toml '[programs]\n' programs/escrow/Cargo.toml '[dependencies]\nanchor-lang = "0.31"\n' programs/escrow/src/lib.rs 'fn main() {}\n'
  run dsm context gather --space acme
  [ "$status" -eq 0 ]
  run dsm context show --space acme --json
  [ "$(jf "$output" '.facts.composition.topics | join(" ")')" = "anchor rust solana" ]
  [ "$(jf "$output" '.facts.composition.manifests | join(" ")')" = "Anchor.toml Cargo.toml" ]
  [ "$(jf "$output" '.facts.composition.languages | keys | join(" ")')" = "ruby rust" ]
  dsm context render --space acme
  [[ "$(CTX)" == *"Topics: anchor, rust, solana."* ]]
}

@test "update --summary: an agent's (its session, the actor) or a person's, into the record; render puts it in CONTEXT.md" {
  run dsm context update --space acme --summary - <<< "too soon"
  [ "$status" -eq 1 ]
  dsm context gather --space acme
  printf 'acme ships an API; this week the CLI landed.\n' > "$BATS_TEST_TMPDIR/s.md"
  ANFS_ACTOR=acme-agent:5a52e0f1 run dsm context update --space acme --summary "$BATS_TEST_TMPDIR/s.md"
  [ "$status" -eq 0 ]
  [[ "$output" == *"dsm context render"* ]]
  run dsm context show --space acme --json
  [ "$(jf "$output" .summary.by)" = agent:acme-agent:5a52e0f1 ]
  [ "$(jf "$output" .summary.text)" = "acme ships an API; this week the CLI landed." ]
  [ "$(records)" = "2026-12-15t0600-acme.md " ]
  [ "$(git -C "$HOME/spaces/acme/docs" log -1 --format=%s)" = "context: acme, the summary (agent:acme-agent:5a52e0f1)" ]
  [ -z "$(git -C "$HOME/spaces/acme/docs" status --porcelain)" ]
  dsm context render --space acme
  [[ "$(CTX)" == *"this week the CLI landed"* ]]
  [[ "$(CTX)" != *"acme makes the API"* ]]
  # the summary kept through a later gather's unchanged facts
  run dsm context gather --space acme
  [[ "$output" == *"unchanged"* ]]
  run dsm context update --space acme --summary - <<< ""
  [ "$status" -eq 64 ]
  run dsm context update --space acme
  [ "$status" -eq 64 ]
}

@test "render --max-lines cuts CONTEXT.md and says so" {
  dsm context gather --space acme
  dsm context render --space acme --max-lines 12
  run CTX
  (( ${#lines[@]} <= 13 ))
  [[ "$output" == *"(cut at 12 lines: dsm context show --space acme has the rest)"* ]]
  run dsm context render --space acme --max-lines 5
  [ "$status" -eq 64 ]
}

@test "events: every gather is context.gathered (changed true, then false); a render context.rendered" {
  export ANFS_EVENT_LOG=on
  dsm context gather --space acme
  export _DSM_NOW=$(( _DSM_NOW + 60 ))
  dsm context gather --space acme
  dsm context render --space acme
  local log
  log=$(find "$HOME" -name '*.jsonl' -path '*acmeid0001*' | head -n 1)
  [ -n "$log" ]
  [ "$(jq -r 'select(.type == "io.anfs.context.gathered") | .data.changed' "$log" | tr '\n' ' ')" = "true false " ]
  [ "$(jq -r 'select(.type == "io.anfs.context.rendered") | .subject' "$log")" = acme ]
}

@test "show: the latest record; --json is what the context keeper reads; a space with none, or no such space" {
  run dsm context show --space acme
  [ "$status" -eq 1 ]
  dsm context gather --space acme
  run dsm context show --space acme --json
  [ "$status" -eq 0 ]
  [ "$(jf "$output" '"\(.space) \(.definition.since) \(.summary.by) \(.facts.store.open) \(.context)"')" = "acme 14d dsm 2 $HOME/src/spaces/acme/CONTEXT.md" ]
  [ "$(jf "$output" .path)" = "$(recpath 2026-12-15t0600-acme.md)" ]
  run dsm context show --space acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"2026-12-15t0600-acme.md"* ]]
  cd "$HOME/spaces/acme/app"
  run dsm context show --json
  [ "$(jf "$output" .space)" = acme ]
  run dsm context show --space nope
  [ "$status" -eq 1 ]
}

@test "the kinds: contexts is dsm's (meta.kinds), no other package's" {
  [ "$(yq -r '.meta.kinds[] | select(.name == "contexts") | .noun' "$PKG/package.yml")" = context ]
  local p
  for p in "$PKG"/../*/package.yml; do
    [ "$p" -ef "$PKG/package.yml" ] && continue
    [ -z "$(yq -r '.meta.kinds // [] | .[] | select(.name == "contexts") | .name' "$p")" ] || { echo "$p"; false; }
  done
  [ "$(yq -r '.capabilities.generated.by.context' "$CORE/schemas/context/schema.yml")" = dsm ]
}

@test "the routine: routines/context gathers, runs the context keeper's skill, renders" {
  local r="$CORE/routines/context/routine.yml"
  [ "$(yq -o=json -I=0 '[.steps[] | .run // .skill]' "$r")" = '[["dsm","context","gather","--since","${inputs.since}","--json"],"anfs/context-keeper",["dsm","context","render","--max-lines","${inputs.max_lines}","--commit"]]' ] ||
    { yq -o=json -I=0 '[.steps[] | .run // .skill]' "$r"; false; }
  [ "$(yq -r '.schemas | join(" ")' "$CORE/skills/context-keeper/skill.yml")" = anfs/context ]
  [ "$(yq -r '.name' "$CORE/skills/context-keeper/SKILL.md" --front-matter=extract)" = context-keeper ]
}

@test "a schema in a worktree of its source's clone (a job's) keeps its address: the context schema's pre-commit" {
  dsm schema create meeting --source mine/anfs --on anfs/document
  git -C "$HOME/mine" init -q -b main
  git -C "$HOME/mine" add -A
  git -C "$HOME/mine" commit -q -m schemas
  git -C "$HOME/mine" worktree add -q "$HOME/wt" -b job
  run dsm schema validate "$HOME/wt/schemas/meeting" --json
  [ "$(jf "$output" '[.[] | select(.rule == "id")] | length')" = 0 ] || { echo "$output"; false; }
  [ "$(jf "$output" '.[0].thing')" = mine/meeting ]
}
