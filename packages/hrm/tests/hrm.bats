#!/usr/bin/env bats
# hrm: the people/ type (records found across the sources by priority), list, show and add, run
# as a person runs them, in a temp HOME with every XDG directory inside it, on the made-up
# organisation in fixtures/acme.
#   timeout 300 bats packages/hrm/tests/hrm.bats </dev/null

load helper
setup() { hrm_setup; }

widest() { local l w=0; while IFS= read -r l; do (( ${#l} <= w )) || w=${#l}; done <<< "$output"; echo "$w"; }

@test "help: bare, -h and --help differ, within their sizes and 80 columns" {
  run hrm
  [ "$status" -eq 0 ]
  local bare="$output"
  (( ${#lines[@]} <= 15 )) && (( $(widest) <= 80 ))
  run hrm -h
  [ "$status" -eq 0 ]
  local short="$output"
  (( ${#lines[@]} <= 40 )) && (( $(widest) <= 80 ))
  run hrm --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 )) && (( $(widest) <= 80 ))
  [ "$bare" != "$short" ] && [ "$short" != "$output" ]
  run hrm frobnicate
  [ "$status" -eq 64 ]
  [ "${lines[-1]}" = "next: hrm -h" ]
}

@test "list: every record, its level (none: the lowest) and how many seats it fills" {
  run hrm ls
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'acme/asmith\tok\tAlex Smith\temployee\t1' ]
  [ "${lines[1]}" = $'acme/jdoe\tok\tJane Doe\temployee\t2' ]
  [ "${lines[2]}" = $'acme/kwells\tok\tKim Wells\tconsultant\t0' ]
  run hrm ls --level=consultant
  [ "$output" = $'acme/kwells\tok\tKim Wells\tconsultant\t0' ]
  _ANFS_TABLE=aligned run hrm ls
  [[ "${lines[0]}" == PERSON*STATUS*NAME*LEVEL*SEATS ]]
  (( $(widest) <= 80 ))
}

@test "list --json: the identities, the git emails a list, the path whole" {
  run hrm ls --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '.[1].handle')" = jdoe ]
  [ "$(jq_ '.[1].source')" = acme ]
  [ "$(jq_ '.[1].git | join(",")')" = "jane@example.com,jane.doe@example.org" ]
  [ "$(jq_ '.[1].github')" = JaneDoe ]
  [ "$(jq_ '.[1].seat_count')" = 2 ]
  [ "$(jq_ '.[1].path')" = "$HOME/.local/share/anfs/sources/acme/anfs/people/jdoe/person.yml" ]
  [ "$(jq_ '.[0].git | join(",")')" = alex@example.com ]   # one email, written as a string
  [ "$(jq_ '.[2].git | length')" = 0 ]
}

@test "priority: a handle in two sources is the higher one's; the lower is shadowed, reached by its full name" {
  local hi
  # the first source listed is the highest: put one above acme
  hi="$T/srcs/partner"
  mkdir -p "$hi"
  mkdir -p "$HOME/.local/share/anfs/sources/partner" && ln -sfn "$hi" "$HOME/.local/share/anfs/sources/partner/anfs"
  printf 'organizations:\n  partner: {resolve: auto, sources: {anfs: {origin: "%s"}}}\n%s\n' "$hi" "$(sed 1d "$HOME/.config/anfs/machine.yml")" > "$HOME/.config/anfs/machine.yml"
  person "$hi" jdoe <<< $'name: Jane Doe (partner)\nlevel: consultant'
  run hrm ls
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'partner/jdoe\tok\tJane Doe (partner)\tconsultant\t0' ]
  # acme's seats name acme's own jdoe (a bare handle in a seat: its space's source first)
  [[ "$output" == *$'acme/jdoe\tshadowed\tJane Doe\temployee\t2'* ]]
  run hrm show jdoe --json
  [ "$(jq_ '.person')" = partner/jdoe ]
  run hrm show acme/jdoe --json
  [ "$(jq_ '.status')" = shadowed ]
  [ "$(jq_ '.level')" = employee ]
}

@test "show: the record and the person's seats across spaces; --json the list's keys and more" {
  run hrm show jdoe
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: acme/jdoe" ]
  [ "${lines[1]}" = "Status: ok" ]
  [ "${lines[2]}" = "Full name: Jane Doe" ]
  [ "${lines[3]}" = "Level: employee" ]
  [[ "$output" == *$'Git:\n  - jane@example.com\n  - jane.doe@example.org'* ]]
  [[ "$output" == *$'Seats:\n  - acme  (CEO, owner)\n  - acme/ops  (COO, owner)'* ]]
  run hrm show kwells
  [[ "$output" == *"Level: consultant (the default)"* ]]
  run hrm show jdoe --json
  [ "$(jq_ '.seats[1].space')" = acme/ops ]
  [ "$(jq_ '.seats[1].role')" = COO ]
  [ "$(jq_ '.seats[1].owner')" = true ]
  local show row
  show=$(yq -p json -o json -I0 'del(.seats, .identity, .kind)' <<< "$output")
  run hrm ls --json
  row=$(yq -p json -o json -I0 '.[1]' <<< "$output")
  [ "$show" = "$row" ]
  run hrm show nobody
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "hrm: person 'nobody' not found" ]
}

@test "add: a record in the person's own source, the handle the GitHub login lowered; never twice" {
  run hrm create --github Robin-Vale --name "Robin Vale" --git robin@example.com --git rv@example.org --timezone UTC
  [ "$status" -eq 0 ]
  [ "$(yq -r '.name' "$ACME/people/robin-vale/person.yml")" = "Robin Vale" ]
  [ "$(yq -r '.identities.git | join(",")' "$ACME/people/robin-vale/person.yml")" = "robin@example.com,rv@example.org" ]
  [ "$(yq -r '.identities.github' "$ACME/people/robin-vale/person.yml")" = Robin-Vale ]
  [ "$(yq -r '.level' "$ACME/people/robin-vale/person.yml")" = consultant ]
  [ "$(yq -r '.timezone' "$ACME/people/robin-vale/person.yml")" = UTC ]
  run hrm show robin-vale --json
  [ "$(jq_ '.name')" = "Robin Vale" ]
  run hrm create robin-vale
  [ "$status" -eq 73 ]
  run hrm create --json lee --level employee --source acme
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r 'select(.result) | .result.person' <<< "$output")" = acme/lee ]
  [ "$(yq -r '.level' "$ACME/people/lee/person.yml")" = employee ]
  [ "$(yq -r '.name // "none"' "$ACME/people/lee/person.yml")" = none ]
}

@test "add --commit: the record committed in its source, and only it; without: where to commit it" {
  git config --global user.name Test && git config --global user.email t@example.com
  git -C "$ACME" init -q -b main && git -C "$ACME" add -A && git -C "$ACME" commit -q -m seed
  echo y > "$ACME/other"
  run hrm create --github Robin-Vale --commit
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"committed $(git -C "$ACME" rev-parse --short HEAD) in "* ]]
  [ "$(git -C "$ACME" log -1 --format=%s)" = "hrm create acme/robin-vale" ]
  [ "$(git -C "$ACME" show --name-only --format= HEAD)" = people/robin-vale/person.yml ]
  [ "$(git -C "$ACME" status --porcelain)" = "?? other" ]
  run hrm create lee
  [ "$status" -eq 0 ]
  [[ "$output" == *"next: commit it in "*"(--commit does it)"* ]]
  ANFS_COMMIT=auto run hrm create kim
  [ "$(git -C "$ACME" log -1 --format=%s)" = "hrm create acme/kim" ]
}

@test "add: refuses a bad handle, an unknown level, a bad email, an unknown source" {
  run hrm create Not_A_Handle
  [ "$status" -eq 64 ]
  run hrm create
  [ "$status" -eq 64 ]
  run hrm create lee --level root
  [ "$status" -eq 64 ]
  [[ "$output" == *"consultant employee trusted"* ]]
  run hrm create lee --git not-an-email
  [ "$status" -eq 64 ]
  run hrm create lee --source nowhere
  [ "$status" -eq 1 ]
  [ ! -e "$ACME/people/lee" ]
}

@test "ANFS_HRM_LEVELS: the levels are a setting, the first the default" {
  echo 'ANFS_HRM_LEVELS="guest staff"' > "$HOME/.config/anfs/tools/hrm/hrm.local.env"
  run hrm create lee
  [ "$status" -eq 0 ]
  [ "$(yq -r '.level' "$ACME/people/lee/person.yml")" = guest ]
  run hrm ls --json
  [ "$(jq_ '.[] | select(.handle == "kwells") | .level')" = guest ]
  run hrm config list
  [[ "$output" == *ANFS_HRM_LEVELS*"guest staff"* ]]
}

@test "another of the organisation's sources (acme/hr): its records are the organisation's (acme/<handle>); add --source writes there" {
  local hr="$T/srcs/acme-hr"
  mkdir -p "$hr" && ln -sfn "$hr" "$HOME/.local/share/anfs/sources/acme/hr"
  D="$hr" yq -i '.organizations.acme.sources.hr.origin = strenv(D)' "$HOME/.config/anfs/machine.yml"
  person "$hr" lwu <<< $'name: Lee Wu\nlevel: employee'
  run hrm ls --json
  [ "$status" -eq 0 ]
  [ "$(jq_ '[.[] | select(.handle == "lwu")][0].path')" = "$HOME/.local/share/anfs/sources/acme/hr/people/lwu/person.yml" ]
  run hrm show acme/lwu
  [ "$status" -eq 0 ]
  run hrm create --json mpark --source acme/hr
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r 'select(.result) | .result.person' <<< "$output")" = acme/mpark ]
  [ -f "$hr/people/mpark/person.yml" ]
}

@test "completion: <org>/<name> from sources/<org>/<source>/people, and the name; never the source's label" {
  [[ -s "$HOME/.config/anfs/machine.yml" ]] || { mkdir -p "$HOME/.config/anfs"; echo organizations: > "$HOME/.config/anfs/machine.yml"; }
  printf '  c: {resolve: auto, sources: {extra: {origin: "/nowhere"}}}\n' >> "$HOME/.config/anfs/machine.yml"
  mkdir -p "$HOME/.local/share/anfs/sources/c/extra/people/cdper"
  printf 'description: test\n' > "$HOME/.local/share/anfs/sources/c/extra/people/cdper/person.yml"
  run hrm __complete show ''
  [ "$status" -eq 0 ]
  [[ $'\n'"$output"$'\n' == *$'\n'cdper$'\n'c/cdper$'\n'* ]]
  [[ "$output" != *extra* ]]
}
