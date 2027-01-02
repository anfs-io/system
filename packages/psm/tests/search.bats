#!/usr/bin/env bats
# psm search (herring, anfs-bk802): skills.sh's search asked directly (one anonymous GET, no npx),
# its rows put in the feeds database's table skills_sh by the schema anfs/skill-listing
# (lib/anfs/feed.sh's anfs_feed_upsert), --audit each row's audits, --cached the table alone. A temp
# HOME with every XDG directory in it; this checkout linked as the source anfs/kernel (its
# schemas/); skills.sh is fixtures/skills-server.py on the loopback, and curl a shim that refuses
# any other host: nothing reaches the network.
# Run: timeout 300 /opt/homebrew/bin/bats packages/psm/tests/search.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

bats_require_minimum_version 1.5.0

setup() {
  local kernel real
  PSM="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/home/.local/bin/psm"
  kernel="$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  FIX="$BATS_TEST_DIRNAME/fixtures"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  HOME="$T/home"
  XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME _ANFS_SOURCES_DIR ANFS_JSON COLUMNS
  unset $(compgen -v | grep -E '^ANFS_[A-Z0-9_]+_HOME$')
  export HOME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  export XDG_RUNTIME_DIR="$T/run" ANFS_STATE_HOME="$HOME/.local/state/anfs"
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv _ANFS_MACHINE_DEFAULT=
  [[ "$HOME" == "$T"/* ]] || return 1
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/share/anfs/sources/anfs" "$T/bin" "$T/www/search" "$T/www/audit"
  export ANFS_LIB="$kernel/distro/lib/anfs"
  # the kernel's schemas: this checkout, the source anfs/kernel (linked, as anfs source pull does)
  ln -s "$kernel" "$HOME/.local/share/anfs/sources/anfs/kernel"
  printf 'organizations:\n  anfs: {resolve: auto, sources: {kernel: {origin: "%s"}}}\n' "$kernel" > "$HOME/.config/anfs/machine.yml"
  # curl: the real one for the loopback only; any other URL refused and written down
  real=$(command -v curl)
  cat > "$T/bin/curl" <<SH
#!/usr/bin/env bash
for a in "\$@"; do
  case "\$a" in
    http://127.0.0.1:*) ;;
    *://*) echo "\$a" >> "$T/escaped"; exit 7 ;;
  esac
done
exec "$real" "\$@"
SH
  chmod +x "$T/bin/curl"
  export PATH="$T/bin:$PATH"
  [ "$(command -v curl)" = "$T/bin/curl" ]
  DB="$HOME/.cache/anfs/feeds.sqlite3"
  LOG="$T/www/requests.log"
}

teardown() {
  [ -z "${SRV_PID:-}" ] || kill "$SRV_PID" 2>/dev/null || true
  # nothing asked of another host
  [ ! -e "$T/escaped" ] || { cat "$T/escaped" >&2; return 1; }
}

psm() { "$PSM" "$@" </dev/null; }
json() { _ANFS_TABLE= "$PSM" "$@" --json </dev/null; }
sql() { sqlite3 "$DB" "$1"; }

# the fixture server: _ANFS_PSM_SKILLS_URL its URL
server() {
  local py=/usr/bin/python3
  [ -x "$py" ] || py=$(command -v python3) || skip "no python3"
  "$py" -u "$FIX/skills-server.py" "$T/www" > "$T/srv.out" 2>&1 </dev/null 3>&- &
  SRV_PID=$!
  local i port=""
  for i in $(seq 1 50); do
    port=$(sed -n 's/^port \([0-9]*\)$/\1/p' "$T/srv.out")
    [ -z "$port" ] || break
    sleep 0.1
  done
  [ -n "$port" ] || { cat "$T/srv.out" >&2; return 1; }
  export _ANFS_PSM_SKILLS_URL="http://127.0.0.1:$port"
}

# skills.sh's answer to a search for <name> (search/<name>.json): the skills after it, each
# source/skill:installs[:dup]
answer() {
  local name="$1" s src sk n d list=""
  shift
  for s in "$@"; do
    IFS=: read -r src n d <<< "$s"
    sk="${src##*/}" src="${src%/*}"
    list+="${list:+,}{\"id\":\"$src/$sk\",\"source\":\"$src\",\"skillId\":\"$sk\",\"name\":\"$sk\",\"installs\":$n${d:+,\"isDuplicate\":true}}"
  done
  printf '{"query":"%s","searchType":"fuzzy","skills":[%s]}\n' "$name" "$list" > "$T/www/search/$name.json"
}

# skills.sh's audits of <source>/<skill>: the statuses after it, each provider:status[:risk]
audits() {
  local id="$1" a p st r list=""
  shift
  for a in "$@"; do
    IFS=: read -r p st r <<< "$a"
    list+="${list:+,}{\"provider\":\"$p\",\"slug\":\"${p,,}\",\"status\":\"$st\",\"summary\":\"said $st\",\"auditedAt\":\"2027-01-02T06:26:52Z\"${r:+,\"riskLevel\":\"$r\"},\"categories\":[\"COMMAND_EXECUTION\"]}"
  done
  printf '{"id":"%s","audits":[%s]}\n' "$id" "$list" > "$T/www/audit/${id//\//_}.json"
}

@test "search: one anonymous GET of skills.sh's search; SKILL INSTALLS AUDIT, the most installed first; the rows kept with when" {
  server
  answer pdf_tools acme/skills/pdf:261455 other/kit/react-pdf:2579 copy/cat/pdf:14722:dup
  run --separate-stderr psm search pdf tools
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$output" = $'acme/skills:pdf\t261455\t-\ncopy/cat:pdf\t14722\t-\nother/kit:react-pdf\t2579\t-' ] || { echo "$output"; false; }
  # one request: the words as one q, nothing of who asks (curl's own agent, no cookie, no token)
  [ "$(wc -l < "$LOG")" -eq 1 ]
  [[ "$(cat "$LOG")" =~ ^/api/search\?q=pdf%20tools\ ua=curl/[0-9.]+\ cookie=-\ auth=-$ ]] || { cat "$LOG"; false; }
  # the table skills_sh of the feeds database, by anfs/skill-listing, each row with when it was fetched
  [ "$(sql "SELECT id, source, skill_id, installs, duplicate FROM skills_sh ORDER BY id")" = $'acme/skills/pdf|acme/skills|pdf|261455|0\ncopy/cat/pdf|copy/cat|pdf|14722|1\nother/kit/react-pdf|other/kit|react-pdf|2579|0' ]
  [[ "$(sql "SELECT DISTINCT fetched_at FROM skills_sh")" =~ ^20[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$ ]]
  # no feed's: anfs feed's own table of feeds names none
  [ -z "$(sql "SELECT name FROM _feeds" 2>/dev/null)" ]
  run --separate-stderr json search pdf tools
  [ "$status" -eq 0 ]
  [ "$(jq -c '.[1] | [.skill, .installs, .verdict, .name, .source, .skill_id, .id, .duplicate]' <<< "$output")" = '["copy/cat:pdf",14722,null,"pdf","copy/cat","pdf","copy/cat/pdf",true]' ]
  [ "$(jq -c '.[0] | [.duplicate, .audits, (.fetched_at | test("Z$"))]' <<< "$output")" = '[false,null,true]' ]
}

@test "search: a value of the wrong type is left out, a row with no id dropped, control characters taken out of the text" {
  server
  printf '%s\n' '{"skills":[{"id":"acme/skills/pdf","source":"acme/skills","skillId":"pdf","name":"p\u001b[31mdf","installs":"many"},{"source":"x/y","skillId":"z"},"junk"]}' \
    > "$T/www/search/pdf.json"
  run --separate-stderr json search pdf
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$(jq -c 'map([.id, .name, .installs])' <<< "$output")" = '[["acme/skills/pdf","p[31mdf",null]]' ] || { echo "$output"; false; }
}

@test "search --owner: skills.sh asked for that owner's alone; an owner that is no GitHub name is refused, nothing asked" {
  server
  answer pdf@acme acme/skills/pdf:5
  run --separate-stderr psm search pdf --owner Acme
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/skills:pdf\t5\t-' ]
  grep -q '^/api/search?q=pdf&owner=acme ' "$LOG"
  run --separate-stderr psm search pdf --owner 'a/b'
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"a GitHub owner is letters, digits and -"* ]]
  [ "$(wc -l < "$LOG")" -eq 1 ]
  run --separate-stderr psm search
  [ "$status" -eq 64 ]
}

@test "search --audit: each row's audits, one request each; AUDIT the worst verdict and its count; none listed is none" {
  server
  answer pdf acme/skills/pdf:9 other/kit/doc:3
  audits acme/skills/pdf Socket:pass Snyk:fail:HIGH "Gen Agent Trust Hub:warn:LOW"
  # other/kit/doc: no audits (404)
  run --separate-stderr psm search pdf --audit
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [ "$output" = $'acme/skills:pdf\t9\tfail 1/3\nother/kit:doc\t3\tnone' ] || { echo "$output"; false; }
  grep -q '^/api/v1/skills/audit/acme/skills/pdf ' "$LOG"
  grep -q '^/api/v1/skills/audit/other/kit/doc ' "$LOG"
  [ "$(sql "SELECT json_extract(audits, '\$[1].provider'), json_extract(audits, '\$[1].risk'), json_extract(audits, '\$[1].categories[0]') FROM skills_sh WHERE id = 'acme/skills/pdf'")" = 'Snyk|HIGH|COMMAND_EXECUTION' ]
  # asked again within the day: no audit asked again; a search without --audit keeps what it had
  : > "$LOG"
  run --separate-stderr psm search pdf --audit
  [ "$output" = $'acme/skills:pdf\t9\tfail 1/3\nother/kit:doc\t3\tnone' ]
  [ "$(wc -l < "$LOG")" -eq 1 ]
  answer pdf acme/skills/pdf:12 other/kit/doc:3
  run --separate-stderr json search pdf
  [ "$(jq -c 'map([.skill, .installs, .verdict, (.audits | length)])' <<< "$output")" = '[["acme/skills:pdf",12,"fail 1/3",3],["other/kit:doc",3,"none",0]]' ]
  # all passed: pass 2/2
  sql "UPDATE skills_sh SET audited_at = '2020-01-01T00:00:00Z'"
  audits acme/skills/pdf Socket:pass Snyk:pass
  run --separate-stderr psm search pdf --audit
  [ "$(head -n 1 <<< "$output")" = $'acme/skills:pdf\t12\tpass 2/2' ]
}

@test "search --audit: a 429 stops the audits there, the rows still listed; --audit with --cached is refused" {
  server
  answer pdf acme/skills/pdf:9 other/kit/doc:3
  echo 429 > "$T/www/status-audit"
  run --separate-stderr psm search pdf --audit
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/skills:pdf\t9\t-\nother/kit:doc\t3\t-' ]
  [[ "$stderr" == *"skills.sh asked to slow down (429) after 1 audit request(s)"* ]] || { echo "$stderr"; false; }
  [ "$(grep -c '^/api/v1/skills/audit/' "$LOG")" -eq 1 ]
  run --separate-stderr psm search pdf --audit --cached
  [ "$status" -eq 64 ]
}

@test "search --cached: the kept rows only, no request: every word in the name or the address; skills.sh down, a search says so" {
  run --separate-stderr psm search --cached pdf
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  server
  answer pdf acme/skills/pdf:9 other/kit/react-pdf:3 other/kit/doc-pdf:1
  psm search pdf >/dev/null
  echo 503 > "$T/www/status"
  : > "$LOG"
  run --separate-stderr psm search --cached react
  [ "$status" -eq 0 ]
  [ "$output" = $'other/kit:react-pdf\t3\t-' ]
  run --separate-stderr psm search --cached kit pdf
  [ "$output" = $'other/kit:react-pdf\t3\t-\nother/kit:doc-pdf\t1\t-' ]
  run --separate-stderr psm search --cached pdf --owner acme
  [ "$output" = $'acme/skills:pdf\t9\t-' ]
  # a LIKE's own characters are only themselves
  run --separate-stderr psm search --cached '%'
  [ -z "$output" ]
  [ ! -s "$LOG" ]
  run --separate-stderr psm search pdf
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"skills.sh answered 503"* && "$stderr" == *"psm search --cached pdf"* ]] || { echo "$stderr"; false; }
}

@test "search: skills.sh's cut at 100 rows is said" {
  server
  local i list=()
  for i in $(seq 1 100); do list+=("acme/skills/s$i:$i"); done
  answer pdf "${list[@]}"
  run --separate-stderr psm search pdf
  [ "$status" -eq 0 ]
  [ "$(wc -l <<< "$output")" -eq 100 ]
  [[ "$stderr" == *"skills.sh gives at most 100 rows a search"* ]]
}
