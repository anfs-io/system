#!/usr/bin/env bats
# cxm: a space's context from fixture git repos (helper.bash's acme: its store, a code repo app,
# its space.yml in a source ~/src linked into the space): the definition, gather, the record,
# CONTEXT.md, the schedule, the summary, the events. No agent, no model, no network.
#   bats packages/cxm/tests/cxm.bats </dev/null

load helper
setup() { cxm_setup; acme_context; }

CTX() { cat "$HOME/src/spaces/acme/CONTEXT.md"; }
# the context records (records/<id>-<time>-<space>.md, FORMAT.md 1): their names, oldest first;
# recpath <name>: one's file
records() { local f; for f in "$HOME/spaces/acme/docs/records/"*-20*-acme.md; do [ -e "$f" ] && basename "$f" | cut -c12-; done | sort | tr '\n' ' '; }
recpath() { local f; for f in "$HOME/spaces/acme/docs/records/"*-"$1"; do [ -e "$f" ] && { printf '%s' "$f"; return 0; }; done; return 1; }

@test "help: bare, -h and --help within their sizes; the topic; an unknown command" {
  run cxm
  [ "$status" -eq 0 ]
  [[ "$output" == *"the context manager"* ]]
  (( ${#lines[@]} <= 15 ))
  run cxm --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 ))
  run cxm help contexts
  [ "$status" -eq 0 ]
  [[ "$output" == *"schedule: daily 06:00"* ]]
  run cxm frobnicate
  [ "$status" -eq 64 ]
}

@test "context validate: the definition against what cxm reads, as rows; every space with one; a name none has" {
  run cxm validate acme
  [ "$status" -eq 0 ]
  [[ "$output" == $'acme\tcontext\tok\t'* ]] || { echo "$output"; false; }
  # the default kind; none named: every space with a cxm.context
  run cxm validate
  [ "$status" -eq 0 ]
  [[ "$output" == $'acme\tcontext\tok\t'* ]] || { echo "$output"; false; }
  run cxm validate nope
  [ "$status" -eq 1 ]
  [[ "$output" == $'nope\tcontext\tfail\tno installed space of that name'* ]]
  yq -i '.cxm.context = {"schedule": "hourly", "colour": "blue", "max_lines": 5}' "$HOME/src/spaces/acme/space.yml"
  run cxm validate acme --json
  [ "$status" -eq 1 ]
  [[ "$output" == *"cxm.context.colour: not a setting cxm reads"* ]]
  [[ "$output" == *"cxm.context.schedule: hourly"* ]]
  [[ "$output" == *"cxm.context.max_lines"* ]]
  [ "$(jq -c '[.[] | select(.status == "fail") | .field] | sort' <<< "$output")" = '["cxm.context.colour","cxm.context.max_lines","cxm.context.schedule"]' ] || { echo "$output"; false; }
  ANFS_RPC=1 run cxm validate acme
  [ "$status" -eq 0 ]
  run cxm gather acme
  [ "$status" -eq 1 ]
  [[ "$output" == *"cxm.context is wrong"* ]]
  [ -z "$(records)" ]
}

@test "gather: a record in the store, committed there; CONTEXT.md beside space.yml, from it" {
  run cxm gather acme
  [ "$status" -eq 0 ]
  [ "$(records)" = "2026-12-15t0600-acme.md " ]
  local rec; rec=$(recpath 2026-12-15t0600-acme.md)
  # a record of Quire's document type, its kind context: type and kind first, then the kind's
  # fields in Quire's schema's order
  [ "$(yq --front-matter=extract -r '.type + " " + .kind + " " + .space + " " + .store + " " + .window.from.at' "$rec")" = "document context acme acme/docs 2026-12-13T06:00:00+08:00" ]
  [ "$(yq --front-matter=extract -r 'keys | join(" ")' "$rec")" = "type kind id title description created_at generated space_id window space store definition digest summary facts" ]
  [[ "$(yq --front-matter=extract -r .digest "$rec")" == sha256:* ]]
  # dsm reads it as a document of its kind, and its store stays valid
  [ "$(cd "$HOME/spaces/acme/docs" && dsm doc list --kind context --json | jq -r '.[].path')" = "${rec#"$HOME/spaces/acme/docs/"}" ]
  (cd "$HOME/spaces/acme/docs" && dsm validate >/dev/null)
  [ "$(git -C "$HOME/spaces/acme/docs" log -1 --format=%s)" = "context: acme, 2026-12-15T06:00:00+08:00" ]
  [ -z "$(git -C "$HOME/spaces/acme/docs" status --porcelain)" ]
  run CTX
  [[ "${lines[0]}" == "<!-- Written by cxm from acme/docs:records/"*"-2026-12-15t0600-acme.md"* ]]
  [[ "$output" == *"# Context: acme"* ]]
  [[ "$output" == *"acme makes the API and the CLI"* ]]          # AGENTS.md's first paragraph
  [[ "$output" == *"- acme-d0n1: The API (2 commits)"* ]]
  [[ "$output" == *"Waiting on the person: acme-w41t."* ]]
  [[ "$output" == *"D1. One API (records/core.md)"* ]]
  [[ "$output" == *"Languages: ruby 100%."* ]]
  [[ "$output" == *"carries the trailer Dsm-Item: <id>"* ]]
  # linked into the space beside space.yml? no: it is in the source; not committed without --commit
  [ "$(git -C "$HOME/src" status --porcelain)" = "?? spaces/acme/CONTEXT.md" ]
}

# quire as the test says: the real one's JSON through the jq filter <filter> (Quire changed)
quire_as() {
  local real
  [[ -n "${QUIRE_REAL:-}" ]] || QUIRE_REAL=$(readlink "$HOME/.local/bin/quire")
  real="$QUIRE_REAL"
  rm -f "$HOME/.local/bin/quire"
  printf '#!/usr/bin/env bash\n%q "$@" | jq -c %q\n' "$real" "$1" > "$HOME/.local/bin/quire"
  chmod +x "$HOME/.local/bin/quire"
}

@test "Quire says what a record is: its kind cxm generates, its fields; a record breaking its rules is never written" {
  # a field Quire's kind context has not: refused (70), nothing written
  quire_as '.schema.properties.digest["x-quire-kinds"] = ["release"]'
  run cxm gather acme
  [ "$status" -eq 70 ]
  [[ "$output" == *"its record breaks Quire's document kind context: digest: kind context has none"* ]] || { echo "$output"; false; }
  [ -z "$(records)" ]
  # a field Quire requires that cxm does not give: refused
  quire_as '.schema.properties.audience["x-quire-kinds"] += ["context"] | .schema.properties.audience["x-quire-required"] = ["context"]'
  run cxm gather acme
  [ "$status" -eq 70 ]
  [[ "$output" == *"no audience"* ]] || { echo "$output"; false; }
  [ -z "$(records)" ]
  # no kind Quire says cxm generates: 69, naming it
  quire_as '.capabilities.generated.by.context = "rsm"'
  run cxm gather acme
  [ "$status" -eq 69 ]
  [[ "$output" == *"no kind cxm generates"* ]] || { echo "$output"; false; }
}

@test "record validate: each record by Quire's rules, a row a finding with its field; a file; a space with none" {
  run cxm record validate acme
  [ "$status" -eq 0 ]
  [[ "$output" == $'acme\trecord\tskip\tno record yet'* ]] || { echo "$output"; false; }
  cxm gather acme
  run cxm record validate acme
  [ "$status" -eq 0 ]
  [[ "$output" == "acme:"*$'-2026-12-15t0600-acme.md\trecord\tok\tby Quire\'s document kind context'* ]] || { echo "$output"; false; }
  run cxm record validate
  [ "$status" -eq 0 ]
  local rec; rec=$(recpath 2026-12-15t0600-acme.md)
  yq --front-matter=process -i '.colour = "blue" | .created_at = "yesterday"' "$rec"
  run cxm record validate acme --json
  [ "$status" -eq 1 ]
  [ "$(jq -c '[.[] | select(.status == "fail") | .field] | sort' <<< "$output")" = '["colour","created_at"]' ] || { echo "$output"; false; }
  run cxm record validate "$rec"
  [ "$status" -eq 1 ]
  [[ "$output" == *"created_at: a time"* ]] || { echo "$output"; false; }
}

@test "gather: unchanged facts write nothing; a change writes a new record and CONTEXT.md" {
  cxm gather acme
  local before
  before=$(git -C "$HOME/spaces/acme/docs" rev-parse HEAD)
  export _CXM_NOW=$(( _CXM_NOW + 600 ))
  run cxm gather acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"unchanged"* ]]
  [ "$(records)" = "2026-12-15t0600-acme.md " ]
  [ "$(git -C "$HOME/spaces/acme/docs" rev-parse HEAD)" = "$before" ]
  commit_at spaces/acme/app 6600 "$(printf 'more api\n\nDsm-Item: acme-d0n1')" src/more.rb 'more\n'
  run cxm gather acme
  [ "$status" -eq 0 ]
  [ "$(records)" = "2026-12-15t0600-acme.md 2026-12-15t0610-acme.md " ]
  [[ "$(CTX)" == *"acme-d0n1: The API (3 commits)"* ]]
  run cxm record list acme --json
  [ "$(jf "$output" 'map(.id) | join(" ")')" = "2026-12-15t0600-acme 2026-12-15t0610-acme" ]
  # Quire's fields of a context record (trinket, anfs-y3nnh): its summary as written, who wrote it
  [ "$(jf "$output" '.[0] | [.summary_by, (.summary | type), .kind, (.digest | length > 0)] | @tsv')" = $'cxm\tobject\tcontext\ttrue' ]
}

@test "gather --commit: CONTEXT.md committed in the source, only it; render is a no-op when unchanged" {
  echo staged > "$HOME/src/other"; git -C "$HOME/src" add other
  run cxm gather acme --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"committed"* ]]
  [ "$(git -C "$HOME/src" show --name-only --format= HEAD)" = spaces/acme/CONTEXT.md ]
  [ "$(git -C "$HOME/src" status --porcelain)" = "A  other" ]
  run cxm render acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"unchanged"* ]]
  run cxm render acme -n
  [[ "$output" == *"# Context: acme"* ]]
}

@test "composition: the detectors' topics (Anchor.toml, anchor-lang), languages by extension" {
  commit_at spaces/acme/app 6000 "program" Anchor.toml '[programs]\n' programs/escrow/Cargo.toml '[dependencies]\nanchor-lang = "0.31"\n' programs/escrow/src/lib.rs 'fn main() {}\n'
  run cxm gather acme
  [ "$status" -eq 0 ]
  run cxm show acme --json
  [ "$(jf "$output" '.facts.composition.topics | join(" ")')" = "anchor rust solana" ]
  [ "$(jf "$output" '.facts.composition.manifests | join(" ")')" = "Anchor.toml Cargo.toml" ]
  [ "$(jf "$output" '.facts.composition.languages | keys | join(" ")')" = "ruby rust" ]
  [[ "$(CTX)" == *"Topics: anchor, rust, solana."* ]]
}

@test "the schedule: list's DUE; gather --due -a runs what is due, once a day at 06:00" {
  run cxm list --json
  [ "$(jf "$output" '.[0] | "\(.space) \(.schedule) \(.due) \(.record)"')" = "acme daily 06:00 true -" ]
  run cxm gather --due -a
  [ "$status" -eq 0 ]
  [[ "$output" == *"written"* ]]
  export _CXM_NOW=$(( _CXM_NOW + 3600 ))
  run cxm gather --due -a
  [[ "$output" == *"nothing is due"* ]]
  run cxm list --json
  [ "$(jf "$output" '.[0].due')" = false ]
  export _CXM_NOW=$(( _CXM_NOW + 86400 ))
  run cxm list --json
  [ "$(jf "$output" '.[0].due')" = true ]
  yq -i '.cxm.context.schedule = "none"' "$HOME/src/spaces/acme/space.yml"
  run cxm gather --due -a
  [[ "$output" == *"nothing is due"* ]]
}

@test "summary set: an agent's (its session, the actor) or a person's, into the record and CONTEXT.md" {
  cxm gather acme
  printf 'acme ships an API; this week the CLI landed.\n' > "$BATS_TEST_TMPDIR/s.md"
  ANFS_ACTOR=acme-agent:5a52e0f1 run cxm summary update "$BATS_TEST_TMPDIR/s.md" acme
  [ "$status" -eq 0 ]
  run cxm summary show acme --json
  [ "$(jf "$output" .by)" = agent:acme-agent:5a52e0f1 ]
  [[ "$(CTX)" == *"this week the CLI landed"* ]]
  [[ "$(CTX)" != *"acme makes the API"* ]]
  [ "$(git -C "$HOME/spaces/acme/docs" log -1 --format=%s)" = "context: acme, the summary (agent:acme-agent:5a52e0f1)" ]
  run cxm summary update - acme <<< ""
  [ "$status" -eq 64 ]
}

@test "max_lines cuts CONTEXT.md and says so" {
  yq -i '.cxm.context.max_lines = 12' "$HOME/src/spaces/acme/space.yml"
  cxm gather acme
  run CTX
  (( ${#lines[@]} <= 13 ))
  [[ "$output" == *"(cut at 12 lines: cxm show acme has the rest)"* ]]
}

@test "new: its cxm: block added at the end of space.yml (the source), the rest as it was; once; the AGENTS.md line said, not written" {
  local f="$HOME/src/spaces/acme/space.yml" before
  # the schema's title is the comment cxm writes above the block
  [ "$(yq -r '.meta.section.schema' "$CPKG/package.yml")" = section.schema.yml ]
  [ "$(yq -r '.title' "$CPKG/section.schema.yml")" = "what the space's context gathers" ]
  [ "$(yq -r '.properties | keys | join(",")' "$CPKG/section.schema.yml")" = context ]
  printf 'id: acmeid0001\nrepositories: []\n\n# dsm: the docs\ndsm:\n  stores:\n    docs: docs   # its own\n' > "$f"
  git -C "$HOME/src" commit -qam "no context"
  before=$(cat "$f")
  run cxm validate acme
  [ "$status" -eq 0 ]
  [[ "$output" == $'acme\tcontext\tskip\tno cxm.context in its space.yml'* ]] || { echo "$output"; false; }
  run cxm create acme --schedule "every 6h" --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"Read CONTEXT.md"* ]]
  [ "$(cat "$f")" = "$before"$'\n\n# cxm: what the space\'s context gathers\ncxm:\n  context:\n    schedule: every 6h\n    since: 14d' ]
  [ "$(yq -r .cxm.context.schedule "$f")" = "every 6h" ]
  [ "$(git -C "$HOME/src" log -1 --format=%s)" = "cxm create acme" ]
  [ "$(grep -c CONTEXT "$HOME/src/spaces/acme/AGENTS.md")" = 0 ]
  run cxm create acme
  [ "$status" -eq 73 ]
  run cxm create acme --schedule sometimes
  [ "$status" -eq 64 ] || [ "$status" -eq 73 ]
}

@test "new: into the cxm: block space.yml has, the blocks after it as they were" {
  local f="$HOME/src/spaces/acme/space.yml"
  printf '%s\n' $'id: acmeid0001\ndsm: {stores: {docs: docs}}\n\n# cxm: what the space\'s context gathers\ncxm:\n  other: 1\n\n# hrm: seats\nhrm:\n  people: []   # none yet' > "$f"
  git -C "$HOME/src" commit -qam "a cxm block, no context"
  run cxm create acme
  [ "$status" -eq 0 ]
  [ "$(cat "$f")" = $'id: acmeid0001\ndsm: {stores: {docs: docs}}\n\n# cxm: what the space\'s context gathers\ncxm:\n  other: 1\n  context:\n    schedule: none\n    since: 14d\n\n# hrm: seats\nhrm:\n  people: []   # none yet' ]
}

@test "events: every run is context.gathered (changed true, then false); a render context.rendered" {
  export ANFS_EVENT_LOG=on
  cxm gather acme
  export _CXM_NOW=$(( _CXM_NOW + 60 ))
  cxm gather acme
  local log
  log=$(find "$HOME" -name '*.jsonl' -path '*acmeid0001*' | head -n 1)
  [ -n "$log" ]
  [ "$(jq -r 'select(.type == "io.anfs.context.gathered") | .data.changed' "$log" | tr '\n' ' ')" = "true false " ]
  [ "$(jq -r 'select(.type == "io.anfs.context.rendered") | .subject' "$log")" = acme ]
}

@test "path, show: CONTEXT.md's path and the record's; show --json is what an agent reads" {
  run cxm path acme --record
  [ "$status" -eq 1 ]
  cxm gather acme
  run cxm path acme
  [ "$output" = "$HOME/src/spaces/acme/CONTEXT.md" ]
  run cxm path acme --record
  [ "$output" = "$(recpath 2026-12-15t0600-acme.md)" ]
  run cxm show acme --json
  [ "$(jf "$output" '"\(.space) \(.declared) \(.definition.since) \(.summary.by) \(.facts.store.open)"')" = "acme true 2d cxm 2" ]
  run cxm show acme
  [ "$status" -eq 0 ]
  [[ "$output" == *"daily 06:00"* ]]
  cd "$HOME/spaces/acme/app"
  run cxm path
  [ "$output" = "$HOME/src/spaces/acme/CONTEXT.md" ]
  run cxm show nope
  [ "$status" -eq 1 ]
}

@test "anfsd's job (package.yml meta.schedule): cxm gather --due -a --commit, every 15m; nothing due is exit 0" {
  [ "$(yq -o=json -I=0 '.meta.schedule' "$CPKG/package.yml")" = '{"name":"context","every":"15m","run":["cxm","gather","--due","-a","--commit"],"timeout":"10m"}' ]
  run cxm $(yq -r '.meta.schedule.run[1:] | join(" ")' "$CPKG/package.yml")
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme"*"written"* ]]
  [ "$(git -C "$HOME/src" log -1 --format=%s)" = "cxm: CONTEXT.md of acme" ]
  run cxm gather --due -a --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing is due"* ]]
  yq -i '.cxm.context.schedule = "none"' "$HOME/src/spaces/acme/space.yml"
  export _CXM_NOW=$(( _CXM_NOW + 7 * 86400 ))
  run cxm gather --due -a --commit
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing is due"* ]]
}
