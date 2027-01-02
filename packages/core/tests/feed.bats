#!/usr/bin/env bats
# Feeds (rhino, nz6w7f3k91; lib/anfs/feed.sh, feed-fetch.sh): `anfs feed list|show|refresh|create|
# remove` through the real anfs in a temp HOME (every XDG directory in it). The sources are
# directories linked by `anfs source pull` (no clone, no network): acme's fixture feeds and schemas,
# and this checkout itself as anfs/kernel for the shipped ones (feeds/models-dev,
# feeds/huggingface-mlx, schemas/model, schemas/huggingface-model). A fetch reads fixture files or a
# fixture HTTP server on the loopback (fixtures/feed-server.py: ETags, 304, Link pages); nothing
# reaches the network.
# Run: bats packages/core/tests/feed.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

load not

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  KERNEL="$(cd -P "$packages/.." && pwd -P)"
  FIX="$BATS_TEST_DIRNAME/fixtures"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/home"
  export HOME=$(cd -P "$T/home" && pwd -P)
  export ANFS_LIB="$(cd -P "$packages/../distro/lib/anfs" && pwd -P)"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$tools"
  for t in bash git yq jq sqlite3 curl; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME _ANFS_SOURCES_DIR
  unset $(compgen -v | grep -E '^ANFS_[A-Z0-9_]+_HOME$') ANFS_FEED_MODELS_DEV_URL ANFS_FEED_HUGGINGFACE_MLX_URL
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run" ANFS_STATE_HOME="$HOME/.local/state/anfs"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv _ANFS_MACHINE_DEFAULT= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ANFS_GITHUB="file://$T/remotes"
  DB="$HOME/.cache/anfs/feeds.sqlite3"
  export FIX_DIR="$T/fix"
  mkdir -p "$FIX_DIR"
  printf 'organizations: {}\n' > "$HOME/.config/anfs/machine.yml"
}

teardown() { [ -z "${SRV_PID:-}" ] || kill "$SRV_PID" 2>/dev/null || true; }

# source <org>/<label> <dir>: a directory on the machine's list, linked (never cloned)
source_dir() {
  local o="${1%%/*}" l="${1#*/}"
  O="$o" L="$l" D="$2" yq -i '.organizations[strenv(O)].resolve = "auto" |
    .organizations[strenv(O)].sources[strenv(L)].origin = strenv(D)' "$HOME/.config/anfs/machine.yml"
  "$ANFS" source pull "$1" </dev/null >/dev/null 2>&1
}

# acme: a source of two schemas (thing; big-thing on it) and the feeds things (rows: $FIX_DIR's
# rows.jsonl, or $FIX_URL's body) and bigs (big-thing)
acme() {
  local s="$T/acme"
  mkdir -p "$s/schemas/thing" "$s/schemas/big-thing" "$s/feeds/things" "$s/feeds/bigs"
  printf 'name: thing\nversion: 1.2.0\ndescription: A thing.\ndepends: []\n' > "$s/schemas/thing/schema.yml"
  cat > "$s/schemas/thing/schema.json" <<'EOF'
{"$id": "acme/thing", "type": "object", "x-anfs-key": ["id"], "required": ["id"],
 "properties": {"id": {"type": "string", "minLength": 1}, "size": {"type": "integer"},
   "price": {"type": "number"}, "ok": {"type": "boolean"}, "tags": {"type": "array", "items": {"type": "string"}},
   "kind": {"type": "string", "enum": ["a", "b"]}}}
EOF
  printf 'name: big-thing\nversion: 1.0.0\ndescription: A big thing.\ndepends: [acme/thing]\n' > "$s/schemas/big-thing/schema.yml"
  printf '{"$id": "acme/big-thing", "type": "object", "allOf": [{"$ref": "acme/thing"}], "properties": {"weight": {"type": "integer"}}}\n' \
    > "$s/schemas/big-thing/schema.json"
  printf 'name: things\nversion: 1.0.0\ndescription: Some things.\nschema: acme/thing\n' > "$s/feeds/things/feed.yml"
  printf 'name: bigs\nversion: 1.0.0\ndescription: Big things.\nschema: acme/big-thing\n' > "$s/feeds/bigs/feed.yml"
  cat > "$s/feeds/things/fetch" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "$ANFS_FEED_LIB"
echo "run $ANFS_FEED etag=${ANFS_FEED_ETAG:--}" >> "$FIX_DIR/fetch.log"
if [ -f "$FIX_DIR/exit" ]; then echo "could not resolve host example.com" >&2; exit "$(cat "$FIX_DIR/exit")"; fi
if [ -n "${FIX_URL:-}" ]; then anfs_feed_get "$FIX_URL" || exit; cat "$REPLY"; else cat "$FIX_DIR/rows.jsonl"; fi
EOF
  cp "$s/feeds/things/fetch" "$s/feeds/bigs/fetch"
  chmod +x "$s/feeds/things/fetch" "$s/feeds/bigs/fetch"
  source_dir acme/anfs "$s"
}

rows() { printf '%s\n' "$@" > "$FIX_DIR/rows.jsonl"; }
sql() { sqlite3 "$DB" "$1"; }
json() { _ANFS_TABLE= "$ANFS" "$@" --json </dev/null; }

# the fixture server on the loopback, serving $FIX_DIR/www: SRV its URL
server() {
  command -v python3 >/dev/null || skip "no python3"
  mkdir -p "$FIX_DIR/www"
  python3 -u "$FIX/feed-server.py" "$FIX_DIR/www" > "$T/srv.out" 2>&1 </dev/null 3>&- &
  SRV_PID=$!
  local i port=""
  for i in $(seq 1 50); do
    port=$(sed -n 's/^port \([0-9]*\)$/\1/p' "$T/srv.out")
    [ -z "$port" ] || break
    sleep 0.1
  done
  [ -n "$port" ] || { cat "$T/srv.out" >&2; return 1; }
  SRV="http://127.0.0.1:$port"
}

@test "feed list: every feed of the sources, new until loaded; a name a higher source has is shadowed" {
  acme
  mkdir -p "$T/zeta/feeds/things"
  printf 'name: things\nschema: acme/thing\n' > "$T/zeta/feeds/things/feed.yml"
  source_dir zeta/anfs "$T/zeta"
  run --separate-stderr "$ANFS" feed list </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = $'acme/bigs\tnew\t-\t-\tacme/big-thing\nacme/things\tnew\t-\t-\tacme/thing\nzeta/things\tshadowed\t-\t-\tacme/thing' ]
  run --separate-stderr json feed list
  [ "$(jq -c '.[1] | [.feed, .table, .source, .description]' <<< "$output")" = '["acme/things","things","acme/anfs","Some things."]' ]
  # nothing loaded, no database made
  [ ! -e "$DB" ]
}

@test "feed show: its schema composed with what it depends on, each field and whether it is required" {
  acme
  run --separate-stderr json feed show bigs
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.feed, .status, .schema, .schema_version, .table, .rows]' <<< "$output")" = '["acme/bigs","new","acme/big-thing","1.0.0","bigs",null]' ]
  [ "$(jq -c '[.fields[] | [.name, .type, .required]]' <<< "$output")" = \
    '[["id","string",true],["size","integer",false],["price","number",false],["ok","boolean",false],["tags","array",false],["kind","string",false],["weight","integer",false]]' ]
  run --separate-stderr "$ANFS" feed show nope </dev/null
  [ "$status" -eq 69 ]
  [[ "$stderr" == *"no feed 'nope' in the sources"* ]]
}

@test "feed refresh: the rows checked and loaded, a column per field in its type, the key, _feeds' entry" {
  acme
  rows '{"id":"t1","size":3,"price":1.5,"ok":true,"tags":["x","y"],"kind":"a"}' '{"id":"t2","ok":false}'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/things"*"update"*"done"*"2 rows into things (acme/thing)"* ]]
  [ "$(sql "SELECT id, size, price, ok, tags, kind FROM things ORDER BY id")" = $'t1|3|1.5|1|["x","y"]|a\nt2|||0||' ]
  [ "$(sql "SELECT typeof(size), typeof(price), typeof(ok) FROM things WHERE id = 't1'")" = "integer|real|integer" ]
  [[ "$(sql "SELECT sql FROM sqlite_master WHERE name = 'things'")" == *'"id" TEXT NOT NULL'*'PRIMARY KEY("id")'* ]]
  [ "$(sql "SELECT name, table_name, schema, schema_version, source, rows, status, error IS NULL FROM _feeds")" = \
    "acme/things|things|acme/thing|1.2.0|acme/anfs|2|loaded|1" ]
  run --separate-stderr "$ANFS" feed list </dev/null
  [[ "${lines[1]}" == $'acme/things\tloaded\t2\t'????-??-??T??:??Z$'\tacme/thing' ]]
  # refresh again: the table made again, the rows as the fetch gives them now
  rows '{"id":"t3"}'
  run --separate-stderr "$ANFS" feed refresh acme/things </dev/null
  [ "$status" -eq 0 ]
  [ "$(sql "SELECT group_concat(id) FROM things")" = "t3" ]
}

@test "feed refresh: a fetch that fails, a wrong row, no rows, a line not JSON, a key twice: refused, the rows stand" {
  acme
  rows '{"id":"t1"}' '{"id":"t2"}'
  "$ANFS" feed refresh things </dev/null >/dev/null
  # offline: the fetch fails
  echo 1 > "$FIX_DIR/exit"
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"failed"*"its fetch failed (exit 1): could not resolve host example.com; the last load stands"* ]]
  [ "$(sql "SELECT count(*) FROM things")" = 2 ]
  [ "$(sql "SELECT status, rows FROM _feeds")" = "failed|2" ]
  run --separate-stderr "$ANFS" feed list </dev/null
  [[ "${lines[1]}" == $'acme/things\tfailed\t2\t'* ]]
  rm "$FIX_DIR/exit"
  # a value not its schema's: the row named by its key
  rows '{"id":"t1","size":"big"}' '{"id":"t2","kind":"z"}'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"2 of its values are not acme/thing's, the first: t1 size is a string: it takes a number; t2 kind z is not one of a, b; the last load stands"* ]]
  # a required field missing
  rows '{"size":1}'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"row 1 id is required"* ]]
  rows '{"id":"t1","size":null}'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"t1 size is empty (null)"* ]]
  : > "$FIX_DIR/rows.jsonl"
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [[ "$output" == *"its fetch printed no rows; the last load stands"* ]]
  rows '{"id":"t1"}' 'not json'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [[ "$output" == *"printed a line that is not a JSON object"* ]]
  rows '{"id":"t1"}' '{"id":"t1","size":2}'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"two of its rows are t1 (its key: id)"* ]]
  [ "$(sql "SELECT group_concat(id) FROM (SELECT id FROM things ORDER BY id)")" = "t1,t2" ]
  # and a good load clears the error
  rows '{"id":"t9"}'
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 0 ]
  [ "$(sql "SELECT status, rows, coalesce(error, '-') FROM _feeds")" = "loaded|1|-" ]
}

# anfs_feed_upsert <table> <schema> <rows> in a bash of its own, the libraries a tool sources
upsert() {
  printf '%s\n' "$2" > "$T/up.json"
  bash -c 'set -euo pipefail; source "$ANFS_LIB/paths.sh"; source "$ANFS_LIB/log.sh"; source "$ANFS_LIB/sources.sh"
    source "$ANFS_LIB/resolve.sh"; source "$ANFS_LIB/feed.sh"; anfs_gitsrc_env
    anfs_feed_upsert "$1" acme/thing "$2" || { echo "$FEED_WHY" >&2; exit 1; }' upsert "$1" "$T/up.json" </dev/null
}

@test "anfs_feed_upsert: a tool's own table, each row put in by its key, a field left out kept; a wrong row none; a feed's table refused" {
  acme
  run --separate-stderr upsert mine '[{"id":"t1","size":3,"tags":["x"]},{"id":"t2"}]'
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(sql "SELECT id, size, tags FROM mine ORDER BY id")" = $'t1|3|["x"]\nt2||' ]
  [[ "$(sql "SELECT sql FROM sqlite_master WHERE name = 'mine'")" == *'PRIMARY KEY("id")'* ]]
  # again: t1's size and tags stay, its price is new; t3 added; no feed's entry
  run --separate-stderr upsert mine '[{"id":"t1","price":2.5},{"id":"t3","ok":true}]'
  [ "$status" -eq 0 ]
  [ "$(sql "SELECT id, size, price, tags, ok FROM mine ORDER BY id")" = $'t1|3|2.5|["x"]|\nt2||||\nt3||||1' ]
  [ "$(sql "SELECT count(*) FROM _feeds")" = 0 ]
  # one row not the schema's: none put in
  run --separate-stderr upsert mine '[{"id":"t4"},{"id":"t5","size":"big"}]'
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"a row is not acme/thing's: t5 size is a string"* ]] || { echo "$stderr"; false; }
  [ "$(sql "SELECT count(*) FROM mine")" = 3 ]
  # a refresh leaves it alone; a feed's table is refused
  rows '{"id":"f1"}'
  "$ANFS" feed refresh things </dev/null >/dev/null
  [ "$(sql "SELECT count(*) FROM mine")" = 3 ]
  run --separate-stderr upsert things '[{"id":"t1"}]'
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"the table things is the feed acme/things's"* ]]
  [ "$(sql "SELECT group_concat(id) FROM things")" = f1 ]
  # its columns not the schema's any more: made again
  sql "DROP TABLE mine; CREATE TABLE mine(id TEXT PRIMARY KEY, old TEXT)"
  run --separate-stderr upsert mine '[{"id":"t9"}]'
  [ "$status" -eq 0 ]
  [ "$(sql "SELECT id FROM mine")" = t9 ]
  [[ "$(sql "SELECT sql FROM sqlite_master WHERE name = 'mine'")" == *'"kind" TEXT'* ]]
}

@test "feed refresh: If-None-Match with the last load's ETag; a 304 loads nothing; a 503 keeps the rows" {
  acme
  server
  printf '{"id":"s1"}\n{"id":"s2"}\n' > "$FIX_DIR/www/things.jsonl"
  export FIX_URL="$SRV/things.jsonl"
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 0 ]
  etag=$(sql "SELECT etag FROM _feeds")
  [[ "$etag" == '"'*'"' ]]
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/things"*"keep"*"done"*"not changed since its last load"* ]]
  [ "$(tail -n 1 "$FIX_DIR/www/requests.log")" = "/things.jsonl $etag" ]
  [ "$(head -n 1 "$FIX_DIR/www/requests.log")" = "/things.jsonl -" ]
  [ "$(sql "SELECT status, rows FROM _feeds")" = "unchanged|2" ]
  run --separate-stderr "$ANFS" feed list </dev/null
  [[ "${lines[1]}" == $'acme/things\tloaded\t2\t'* ]]
  # changed: loaded, its new ETag kept
  printf '{"id":"s3"}\n' > "$FIX_DIR/www/things.jsonl"
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$(sql "SELECT rows FROM _feeds")" = 1 ]
  [ "$(sql "SELECT etag FROM _feeds")" != "$etag" ]
  # the server down: refused, the rows and the ETag stand
  etag=$(sql "SELECT etag FROM _feeds")
  echo 503 > "$FIX_DIR/www/status"
  run --separate-stderr "$ANFS" feed refresh things </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"answered 503; the last load stands"* ]]
  [ "$(sql "SELECT rows, etag = '$etag' FROM _feeds")" = "1|1" ]
  [ "$(sql "SELECT id FROM things")" = "s3" ]
}

@test "feed-fetch.sh: anfs_feed_pages follows the Link header's rel=next, the first page alone conditional" {
  server
  printf '[1]\n' > "$FIX_DIR/www/list.1"; printf '[2]\n' > "$FIX_DIR/www/list.2"; printf '[3]\n' > "$FIX_DIR/www/list.3"
  mkdir -p "$T/work"
  run bash -c 'source "$1/feed-fetch.sh"; ANFS_FEED_WORK="$2" ANFS_FEED_ETAG="\"old\""; anfs_feed_pages "$3/list?page=1"; echo "rc $?"; cat "$REPLY"/*.json; cat "$2/etag"' \
    _ "$ANFS_LIB" "$T/work" "$SRV"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "rc 0" ]
  [ "${lines[*]:1:3}" = "[1] [2] [3]" ]
  [[ "${lines[4]}" == '"'*'"' ]]
  [ "$(cut -d' ' -f2 "$FIX_DIR/www/requests.log" | paste -sd' ' -)" = '"old" - -' ]
  # at most ANFS_FEED_MAX_PAGES
  run bash -c 'source "$1/feed-fetch.sh"; ANFS_FEED_MAX_PAGES=2 ANFS_FEED_WORK="$2"; anfs_feed_pages "$3/list?page=1" "$2/p2"' _ "$ANFS_LIB" "$T/work" "$SRV"
  [ "$status" -eq 1 ]
  [[ "$output" == *"more than 2 pages"* ]]
}

@test "feed refresh -n: the plan, no fetch run, no database; every feed when none is named" {
  acme
  rows '{"id":"t1"}'
  run --separate-stderr "$ANFS" feed refresh -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"acme/bigs"*"plan"*"run its fetch, check its rows against acme/big-thing, load the table bigs"* ]]
  [[ "$output" == *"acme/things"*"plan"* ]]
  [[ "$output" == *"Would refresh 2 feed(s); nothing is changed (-n)"* ]]
  [ ! -e "$FIX_DIR/fetch.log" ]
  [ ! -e "$DB" ]
  run --separate-stderr "$ANFS" feed refresh </dev/null
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$FIX_DIR/fetch.log" | tr -d ' ')" = 2 ]
  [ "$(sql "SELECT group_concat(name) FROM (SELECT name FROM _feeds ORDER BY name)")" = "acme/bigs,acme/things" ]
}

@test "the schema rule: a field redefined by a schema that depends on its schema is refused" {
  acme
  printf '{"$id": "acme/big-thing", "type": "object", "properties": {"size": {"type": "string"}}}\n' > "$T/acme/schemas/big-thing/schema.json"
  rows '{"id":"t1"}'
  run --separate-stderr "$ANFS" feed refresh bigs </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"acme/big-thing: its field size is a field of what it depends on: a schema adds fields, never changes one"* ]]
  [ ! -e "$FIX_DIR/fetch.log" ]
}

@test "feed create: feed.yml and a fetch in the source; -n writes nothing; there already 73; a schema no source has 1" {
  acme
  run --separate-stderr "$ANFS" feed create widgets --schema acme/thing --source acme -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"feeds/widgets/feed.yml"*"create"*"plan"* ]]
  [ ! -e "$T/acme/feeds/widgets" ]
  run --separate-stderr "$ANFS" feed create widgets --schema acme/thing --source acme </dev/null
  [ "$status" -eq 0 ]
  [ "$(yq -r '[.name, .schema] | join(" ")' "$T/acme/feeds/widgets/feed.yml")" = "widgets acme/thing" ]
  [ -x "$T/acme/feeds/widgets/fetch" ]
  bash -n "$T/acme/feeds/widgets/fetch"
  run --separate-stderr "$ANFS" feed list </dev/null
  [[ "$output" == *$'acme/widgets\tnew'* ]]
  run --separate-stderr "$ANFS" feed create widgets --schema acme/thing --source acme </dev/null
  [ "$status" -eq 73 ]
  run --separate-stderr "$ANFS" feed create gadgets --schema acme/nope --source acme </dev/null
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"--schema: no schema 'acme/nope' in the sources"* ]]
  run --separate-stderr "$ANFS" feed create gadgets --source acme </dev/null
  [ "$status" -eq 64 ]
}

@test "feed remove: asks, -n the plan; -y its directory from the source, its table and entry dropped" {
  acme
  rows '{"id":"t1"}'
  "$ANFS" feed refresh things </dev/null >/dev/null
  run --separate-stderr "$ANFS" feed remove things -n </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"feeds/things"*"remove"*"plan"* ]]
  [ -d "$T/acme/feeds/things" ]
  run --separate-stderr "$ANFS" feed remove things </dev/null
  [ "$status" -eq 77 ]
  [ -d "$T/acme/feeds/things" ]
  run --separate-stderr "$ANFS" feed remove things -y </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$T/acme/feeds/things" ]
  [ "$(sql "SELECT count(*) FROM sqlite_master WHERE name = 'things'")" = 0 ]
  [ "$(sql "SELECT count(*) FROM _feeds")" = 0 ]
}

@test "the shipped feeds: models-dev's rows from models.dev's shape, a wrong type left out; anfs/model's columns" {
  source_dir anfs/kernel "$KERNEL"
  export ANFS_FEED_MODELS_DEV_URL="file://$FIX/feeds/models-dev.json"
  run --separate-stderr "$ANFS" feed refresh models-dev </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"3 rows into models_dev (anfs/model)"* ]]
  [ "$(sql "SELECT provider, id, context, output, price_input, price_cache_read, reasoning, efforts, modalities_in, knowledge, open_weights FROM models_dev WHERE id = 'lab-large-5'")" = \
    'anthropic|lab-large-5|1000000|128000|4.0|0.2|1|["low","medium","high","xhigh","max"]|["text","image","pdf"]|2026-10|0' ]
  # a price given as a string, an output of 0 and a null knowledge: left out
  [ "$(sql "SELECT coalesce(price_input, '-'), coalesce(output, '-'), coalesce(knowledge, '-') FROM models_dev WHERE provider = 'openrouter'")" = "-|-|-" ]
  [ "$(sql "SELECT status FROM models_dev WHERE id = 'lab-small-5'")" = beta ]
  run --separate-stderr json feed show models-dev
  [ "$(jq -c '[.source, .schema, (.fields | map(.name) | .[0:6])]' <<< "$output")" = \
    '["anfs/kernel","anfs/model",["provider","id","name","family","context","output"]]' ]
}

@test "the shipped feeds: huggingface-mlx's pages as anfs/huggingface-model rows, anfs/model's fields and its own" {
  source_dir anfs/kernel "$KERNEL"
  server
  cp "$FIX"/feeds/hf.json.* "$FIX_DIR/www/"
  export ANFS_FEED_HUGGINGFACE_MLX_URL="$SRV/hf.json?page=1"
  run --separate-stderr "$ANFS" feed refresh huggingface-mlx </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"4 rows into huggingface_mlx (anfs/huggingface-model)"* ]]
  [ "$(sql "SELECT provider, id, name, author, downloads, quantization, base_model, modalities_in, gated, release_date FROM huggingface_mlx WHERE id LIKE '%Qwen3%'")" = \
    'huggingface|mlx-community/Qwen3-8B-4bit|Qwen3-8B-4bit|mlx-community|1200|4-bit|Qwen/Qwen3-8B|["text"]|0|2026-05-01' ]
  [ "$(sql "SELECT gated, quantization, modalities_in FROM huggingface_mlx WHERE id LIKE '%gemma%'")" = '1|8-bit|["text","image"]' ]
  [ "$(sql "SELECT author, last_updated FROM huggingface_mlx WHERE id = 'someone/last-mlx'")" = "someone|2026-12-30" ]
}

@test "the paths register: the feeds' database at the cache's root, a file root's variable" {
  run bash -c 'source "$1/paths.sh"; anfs_path_reply feeds cache; echo "$REPLY $ANFS_PATH_ROOT"; anfs_root_env "$ANFS_PATH_ROOT"; echo "$REPLY"' _ "$ANFS_LIB"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$HOME/.cache/anfs/feeds.sqlite3 cache.feeds.sqlite3" ]
  [ "${lines[1]}" = "ANFS_CACHE_FEEDS_SQLITE3_HOME" ]
  acme
  rows '{"id":"t1"}'
  ANFS_CACHE_FEEDS_SQLITE3_HOME="$T/elsewhere/f.sqlite3" "$ANFS" feed refresh things </dev/null >/dev/null
  [ -f "$T/elsewhere/f.sqlite3" ]
  [ ! -e "$DB" ]
}

@test "feed validate: each feed's manifest, schema and fetch; the shipped feeds are clean" {
  acme
  mkdir -p "$T/acme/feeds/broken"
  printf 'name: other\nversion: one\nschema: acme/nope\n' > "$T/acme/feeds/broken/feed.yml"
  run --separate-stderr "$ANFS" feed validate </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *$'acme/broken\tname\tfail\tname: \'other\' is not its directory\'s (broken)'* ]]
  [[ "$output" == *$'acme/broken\tversion\tfail'* ]]
  [[ "$output" == *$'acme/broken\tdescription\tfail'* ]]
  [[ "$output" == *$'acme/broken\tschema\tfail\tno schema \'acme/nope\' in the sources'* ]]
  [[ "$output" == *$'acme/broken\tfetch\tfail'* ]]
  source_dir anfs/kernel "$KERNEL"
  run --separate-stderr "$ANFS" feed validate anfs/models-dev anfs/huggingface-mlx -a </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *$'anfs/huggingface-mlx\tschema\tok\tanfs/huggingface-model, 29 fields'* ]]
  [ "$(grep -c $'\tok\t' <<< "$output")" = 10 ]
}
