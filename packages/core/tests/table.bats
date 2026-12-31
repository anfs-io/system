#!/usr/bin/env bats
# lib/anfs/table.sh: one list, three forms (a terminal, a pipe, --json); and --json as an option
# cli.sh gives every tool.
# Run: bats packages/core/tests/

load not

bats_require_minimum_version 1.5.0

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  unset ANFS_JSON _ANFS_TABLE NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_QUIET
  export ANFS_LOG=off
  # shellcheck source=/dev/null
  source "$LIB/log.sh"   # anfs_color_on: every tool sources it before table.sh
  # shellcheck source=/dev/null
  source "$LIB/table.sh"
  # A tool the way the real ones are built
  TOOL="$BATS_TEST_TMPDIR/demo"
  cat > "$TOOL" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
CLI_TOOL=demo
cli_cmd ls "List" --arg "[state]"
cmd_ls() {
  { anfs_row one "\$HOME/a" ok; anfs_row two "" "\${1:-}"; } | anfs_table "NAME DIR STATE" "name dir state"
}
cli_cmd args "Print the arguments" --passthrough --arg "[word...]"
cmd_args() { printf '<%s>' "\$@"; echo; anfs_json_on && echo json || echo plain; }
cli_cmd did "Do something"
cmd_did() { anfs_json_on || echo "done it"; anfs_result what it count# 2; }
cli_dispatch "\$@"
SH
  chmod +x "$TOOL"
}

rows() {
  anfs_row alpha "$HOME/spaces/a" ""
  anfs_row "a longer name" "" 'say "hi"'
  anfs_row c /etc "tab	in it"
}

@test "on a terminal: headers, then rows, columns aligned, the last one unpadded" {
  _ANFS_TABLE=aligned run anfs_table "NAME DIR NOTE" "name dir note" < <(rows)
  [ "${lines[0]}" = "NAME           DIR         NOTE" ]
  [ "${lines[1]}" = "alpha          ~/spaces/a  -" ]
  [ "${lines[2]}" = 'a longer name  -           say "hi"' ]
  [ "${#lines[@]}" -eq 4 ]
}

@test "color: a STATUS cell needing attention, on a terminal only, the columns still aligned" {
  status_rows() { anfs_row a dirty x; anfs_row "a longer" unpushed y; anfs_row b "no upstream" z; anfs_row c clean w; }
  local red=$'\033[31m' yellow=$'\033[33m' off=$'\033[0m'
  CLICOLOR_FORCE=1 _ANFS_TABLE=aligned run anfs_table "NAME STATUS NOTE" "name status note" < <(status_rows)
  [ "${lines[0]}" = "NAME      STATUS       NOTE" ]
  [ "${lines[1]}" = "a         ${red}dirty${off}        x" ]
  [ "${lines[2]}" = "a longer  ${yellow}unpushed${off}     y" ]
  [ "${lines[3]}" = "b         ${yellow}no upstream${off}  z" ]
  [ "${lines[4]}" = "c         clean        w" ]
  CLICOLOR_FORCE=1 _ANFS_TABLE=aligned run anfs_table "NAME STATUS" "name status" < <(anfs_row a "dirty, unpushed")
  [ "${lines[1]}" = "a     ${red}dirty, unpushed${off}" ]
  NO_COLOR=1 CLICOLOR_FORCE=1 _ANFS_TABLE=aligned run anfs_table "NAME STATUS" "name status" < <(status_rows)
  [[ "$output" != *$'\033'* ]]
  CLICOLOR_FORCE=1 run anfs_table "NAME STATUS" "name status" < <(status_rows)
  [[ "$output" != *$'\033'* ]]
  CLICOLOR_FORCE=1 ANFS_JSON=true run anfs_table "NAME STATUS" "name status" < <(status_rows)
  [[ "$output" != *$'\033'* ]]
  CLICOLOR_FORCE=1 _ANFS_TABLE=aligned run anfs_table "NAME STATE" "name state" < <(status_rows)
  [[ "$output" != *$'\033'* ]]
}

@test "piped: the same cells, tab-separated, no header" {
  run anfs_table "NAME DIR NOTE" "name dir note" < <(rows)
  [ "${lines[0]}" = "alpha"$'\t'"~/spaces/a"$'\t'"-" ]
  [ "${lines[1]}" = "a longer name"$'\t'"-"$'\t'"say \"hi\"" ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "json: raw values, null for an empty field, strings escaped" {
  ANFS_JSON=true run anfs_table "NAME DIR NOTE" "name dir note" < <(rows)
  [ "${#lines[@]}" -eq 1 ]
  local json="$output"
  run yq -p json -r '.[0] | .name + "|" + .dir + "|" + (.note | tag)' <<< "$json"
  [ "$output" = "alpha|$HOME/spaces/a|!!null" ]
  run yq -p json -r '.[1] | (.dir | tag) + "|" + .note' <<< "$json"
  [ "$output" = '!!null|say "hi"' ]
  run yq -p json -r '.[2].note' <<< "$json"
  [ "$output" = "tab	in it" ]
}

@test "an empty field keeps its place wherever it is" {
  run anfs_table "A B C D" "a b c d" < <(anfs_row "" x "" ""; anfs_row "" "" "" y)
  [ "${lines[0]}" = "-"$'\t'"x"$'\t'"-"$'\t'"-" ]
  [ "${lines[1]}" = "-"$'\t'"-"$'\t'"-"$'\t'"y" ]
}

@test "home itself is ~, and a path that only starts like home is left alone" {
  run anfs_table "P" "p" < <(anfs_row "$HOME"; anfs_row "${HOME}x/y")
  [ "${lines[0]}" = "~" ]
  [ "${lines[1]}" = "${HOME}x/y" ]
}

@test "no rows: nothing as a table, [] as json" {
  run anfs_table "A" "a" < /dev/null
  [ -z "$output" ]
  _ANFS_TABLE=aligned run anfs_table "A" "a" < /dev/null
  [ -z "$output" ]
  ANFS_JSON=true run anfs_table "A" "a" < /dev/null
  [ "$output" = "[]" ]
}

@test "a value that looks like a number or a boolean is still a string" {
  ANFS_JSON=1 run anfs_table "A B C" "a b c" < <(anfs_row 2345672345 true null)
  [ "$output" = '[{"a":"2345672345","b":"true","c":"null"}]' ]
}

@test "anfs_result: one line {\"result\":{...}} with --json, nothing without" {
  run anfs_result id abc path "/x y"
  [ -z "$output" ]
  ANFS_JSON=true run anfs_result id abc path "/x y"
  [ "$output" = '{"result":{"id":"abc","path":"/x y"}}' ]
  ANFS_JSON=true run anfs_result
  [ "$output" = '{"result":{}}' ]
}

@test "anfs_result: typed by the key's end (? a boolean, # a number, [] a list); empty is null" {
  ANFS_JSON=true run anfs_result id 0042 noted? yes gone? false n# 3 x# -1.5 tags[] $'a\nb c' none[] "" commit ""
  [ "$output" = '{"result":{"id":"0042","noted":true,"gone":false,"n":3,"x":-1.5,"tags":["a","b c"],"none":[],"commit":null}}' ]
  ANFS_JSON=true run anfs_result maybe? ""
  [ "$output" = '{"result":{"maybe":null}}' ]
  # a wrong value is the tool's bug: 70
  ANFS_JSON=true run anfs_result n# 2x
  [ "$status" -eq 70 ]
  ANFS_JSON=true run anfs_result ok? perhaps
  [ "$status" -eq 70 ]
}

@test "--json is taken before the command and after it" {
  run "$TOOL" ls
  [ "${lines[0]}" = "one"$'\t'"~/a"$'\t'"ok" ]
  run "$TOOL" --json ls
  [[ "$output" == '[{"name":"one","dir":"'"$HOME"'/a","state":"ok"},{"name":"two","dir":null,"state":null}]' ]]
  run "$TOOL" ls --json
  [[ "$output" == '[{"name":"one"'* ]]
  run "$TOOL" -d --json ls
  [[ "$output" == '[{"name":"one"'* ]]
}

@test "--json is stripped from the arguments, but not after --" {
  run "$TOOL" args a --json b
  [ "${lines[0]}" = "<a><b>" ]
  [ "${lines[1]}" = "json" ]
  run "$TOOL" args a -- --json b
  [ "${lines[0]}" = "<a><--><--json><b>" ]
  [ "${lines[1]}" = "plain" ]
}

@test "--json is not passed on to a tool this one runs" {
  sed -i.bak 's|^cli_dispatch.*|cli_cmd child "What a child sees"\ncmd_child() { bash -c "echo child=\\${ANFS_JSON:-unset}"; }\ncli_dispatch "$@"|' "$TOOL"
  run "$TOOL" child --json
  [ "$output" = "child=unset" ]
}

@test "a command that changes something answers with an object under --json" {
  run "$TOOL" did
  [ "$output" = "done it" ]
  run "$TOOL" did --json
  [ "$output" = '{"result":{"what":"it","count":2}}' ]
}

@test "--json is listed in help" {
  run "$TOOL" help
  [[ "$output" == *"--json"* ]]
}

# --- a list declared once (cli_cmd --table): anfs_table with no arguments -----------------------

# cli.sh and table.sh in this shell, a --table command running, as cli_dispatch leaves them
declared() {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  # shellcheck source=/dev/null
  source "$LIB/cli.sh"
  # shellcheck source=/dev/null
  source "$LIB/table.sh"
  CLI_TOOL=t
  cli_cmd ls "List" --table "NAME:name STATUS:status PATHS:paths[] :id"
  CLI_COMMAND=ls CLI_PATTERNS=() CLI_SORT="" CLI_COLUMNS=""
  CLI_FILTER=()
}
drows() {
  anfs_row core/web9 running "$HOME/a /b" i9
  anfs_row core/web10 Stopped "" i10
  anfs_row db running "/c" i1
}

@test "a bare anfs_table: the running command's declaration; none is an error" {
  declared
  _ANFS_TABLE=aligned run anfs_table < <(drows)
  [ "${lines[0]}" = "NAME        STATUS   PATHS" ]
  [ "${lines[1]}" = "core/web9   running  ~/a /b" ]
  _ANFS_TABLE=json run anfs_table < <(drows)
  [[ "$output" == '[{"name":"core/web9","status":"running","paths":["'"$HOME"'/a","/b"],"id":"i9"},'* ]]
  CLI_COMMAND=other run anfs_table < <(drows)
  [ "$status" -eq 70 ]
  [[ "$output" == *"anfs_table: other declares no --table"* ]]
}

@test "typed keys: # a number and ? a boolean in --json only; named without the mark everywhere else" {
  declared
  cli_cmd tl "Typed" --table "NAME:name AHEAD:ahead# OK:ok? :n#"
  CLI_COMMAND=tl
  trows() { anfs_row a 2 yes 1.5; anfs_row b "" no ""; anfs_row c 10 "" 0; }
  _ANFS_TABLE=json run anfs_table < <(trows)
  [ "$status" -eq 0 ]
  [ "$output" = '[{"name":"a","ahead":2,"ok":true,"n":1.5},{"name":"b","ahead":null,"ok":false,"n":null},{"name":"c","ahead":10,"ok":null,"n":0}]' ]
  # the text as given
  _ANFS_TABLE=tsv run anfs_table < <(trows)
  [ "${lines[0]}" = $'a\t2\tyes' ]
  # the key's name in filters, --sort (numeric) and --columns
  [ "${CLI_TABLE_KEYS[tl]}" = "name ahead ok n" ]
  CLI_SORT=-ahead
  _ANFS_TABLE=tsv run anfs_table < <(trows)
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "c a b" ]
  CLI_SORT="" CLI_COLUMNS=ahead,name CLI_FILTER[ok]=yes
  _ANFS_TABLE=json run anfs_table < <(trows)
  [ "$output" = '[{"ahead":2,"name":"a"}]' ]
  # a value that is not its type: the tool's bug, 70
  CLI_COLUMNS="" CLI_FILTER=()
  _ANFS_TABLE=json run anfs_table < <(anfs_row x two yes 1)
  [ "$status" -eq 70 ]
  [[ "$output" == *"ahead# is a number, not 'two'"* ]]
  _ANFS_TABLE=json run anfs_table < <(anfs_row x 1 maybe 1)
  [ "$status" -eq 70 ]
  # named columns take the marks too
  _ANFS_TABLE=json run anfs_table "A B" "a# b?" < <(anfs_row 3 1)
  [ "$output" = '[{"a":3,"b":true}]' ]
  # a mark that is no type is refused at load
  run cli_cmd bad "Bad" --table "A:a!"
  [ "$status" -ne 0 ]
}

@test "anfs_table with its columns named takes no list flags: a screen of several tables" {
  declared
  CLI_FILTER[status]=nothing CLI_SORT=-name
  run anfs_table "NAME STATUS" "name status" < <(drows)
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == core/web9* ]]
}

@test "the list flags in the table: patterns, filters, sort, columns, applied in that order" {
  declared
  CLI_PATTERNS=('web*' db)
  run anfs_table < <(drows)
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "core/web9 core/web10 db" ]
  CLI_PATTERNS=() CLI_FILTER[status]=running
  run anfs_table < <(drows)
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "core/web9 db" ]
  CLI_FILTER[status]='STOPPED' CLI_FILTER[paths]=-
  run anfs_table < <(drows)
  [ "$output" = $'core/web10\tStopped\t-' ]
  # no NOT: a leading ^ is a character of the glob, which no status has
  CLI_FILTER=() CLI_FILTER[status]='^running'
  run anfs_table < <(drows)
  [ -z "$output" ]
  CLI_FILTER=() CLI_FILTER[paths]='~/*'
  run anfs_table < <(drows)
  [ "$(cut -f1 <<< "$output")" = core/web9 ]
  CLI_FILTER=() CLI_SORT=name
  run anfs_table < <(drows)
  [ "$(cut -f1 <<< "$output" | paste -sd' ' -)" = "core/web9 core/web10 db" ]
  CLI_SORT=-status,name CLI_COLUMNS=id,name
  run anfs_table < <(drows)
  [ "$output" = $'i10\tcore/web10\ni9\tcore/web9\ni1\tdb' ]
  _ANFS_TABLE=json run anfs_table < <(drows)
  [ "$output" = '[{"id":"i10","name":"core/web10"},{"id":"i9","name":"core/web9"},{"id":"i1","name":"db"}]' ]
}

# rows for paging: 7, by name, two of each status but one
prows() {
  local k st
  for k in 1 2 3 4 5 6 7; do
    st=running
    (( k % 2 )) || st=stopped
    anfs_row "n$k" "$st" "/p$k" "i$k"
  done
}

@test "pages (anfs-2osq0): all rows unless --limit; --after a page's next_cursor; {rows, next_cursor} in --json" {
  declared
  CLI_LIMIT="" CLI_AFTER=""
  _ANFS_TABLE=json run anfs_table < <(prows)
  [[ "$output" == '[{"name":"n1",'* ]] && [ "$(jq length <<< "$output")" = 7 ]
  # page by page in the command's order (no key: the cursor's row found by its first column)
  local got="" cur="" n=0 out
  while :; do
    CLI_LIMIT=3 CLI_AFTER="$cur"
    out=$(_ANFS_TABLE=json anfs_table < <(prows))
    got+="$(jq -r '[.rows[].name] | join(",")' <<< "$out"),"
    cur=$(jq -r '.next_cursor // empty' <<< "$out")
    n=$(( n + 1 ))
    [[ -n "$cur" ]] || break
  done
  [ "$n" = 3 ] && [ "${got%,}" = "n1,n2,n3,n4,n5,n6,n7" ]
  # the filters first, then the page
  CLI_FILTER[status]=stopped CLI_LIMIT=2 CLI_AFTER=""
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  [ "$(jq -c '[.rows[].name]' <<< "$out")" = '["n2","n4"]' ]
  CLI_AFTER=$(jq -r .next_cursor <<< "$out") CLI_LIMIT=""
  [ "$(_ANFS_TABLE=json anfs_table < <(prows) | jq -c '[.rows[].name]')" = '["n6"]' ]
  # --sort: its order, a tie broken by the first column; its cursor refused in another order
  CLI_FILTER=() CLI_SORT=-status CLI_LIMIT=4 CLI_AFTER=""
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  [ "$(jq -c '[.rows[].name]' <<< "$out")" = '["n2","n4","n6","n1"]' ]
  CLI_AFTER=$(jq -r .next_cursor <<< "$out")
  [ "$(_ANFS_TABLE=json anfs_table < <(prows) | jq -c '[.rows[].name]')" = '["n3","n5","n7"]' ]
  CLI_SORT=""
  run anfs_table < <(prows)
  [ "$status" -eq 64 ] && [[ "$output" == *"not a cursor of this list in this order"* ]]
  # _ANFS_LIST_ORDER: the rows in a key's order (an index's ORDER BY): after the cursor's key and id,
  # so a row gone before it or after it moves nothing
  _ANFS_LIST_ORDER=paths CLI_LIMIT=3 CLI_AFTER=""
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  CLI_AFTER=$(jq -r .next_cursor <<< "$out")
  [ "$(_ANFS_TABLE=json anfs_table < <(prows | grep -v -e '^n2' -e '^n4') | jq -c '[.rows[].name]')" = '["n5","n6","n7"]' ]
  # the cursor's row gone, in the command's order: a usage error
  _ANFS_LIST_ORDER="" CLI_AFTER=""
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  CLI_AFTER=$(jq -r .next_cursor <<< "$out")
  run anfs_table < <(prows | grep -v '^n3')
  [ "$status" -eq 64 ] && [[ "$output" == *"no longer in the list"* ]]
  # piped: the page, and the next page's flag on stderr; an empty page's JSON
  CLI_AFTER=""
  run --separate-stderr anfs_table < <(prows)
  [ "${#lines[@]}" -eq 3 ] && [[ "$stderr" == "next: t ls … --after "* ]]
  CLI_FILTER[status]=none
  [ "$(_ANFS_TABLE=json anfs_table < <(prows))" = '{"rows":[],"total":0,"offset":0}' ]
}

@test "pages by --offset (anfs-gptfs Q18): the rows after the first N, the total the filters match, the offset in --json" {
  declared
  CLI_LIMIT=3 CLI_AFTER="" CLI_OFFSET=""
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  [ "$(jq -c '[[.rows[].name], .total, .offset, (.next_cursor | length > 0)]' <<< "$out")" = '[["n1","n2","n3"],7,0,true]' ]
  CLI_OFFSET=3
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  [ "$(jq -c '[[.rows[].name], .total, .offset]' <<< "$out")" = '[["n4","n5","n6"],7,3]' ]
  # the next_cursor of an offset page is the one --after takes
  local cur
  cur=$(jq -r .next_cursor <<< "$out")
  CLI_OFFSET="" CLI_AFTER="$cur"
  out=$(_ANFS_TABLE=json anfs_table < <(prows))
  [ "$(jq -c '[[.rows[].name], .total, has("offset")]' <<< "$out")" = '[["n7"],7,false]' ]
  # the last page has no next_cursor; past the end, no rows (the total still says how many)
  CLI_AFTER="" CLI_OFFSET=6
  [ "$(_ANFS_TABLE=json anfs_table < <(prows) | jq -c '[[.rows[].name], .total, has("next_cursor")]')" = '[["n7"],7,false]' ]
  CLI_OFFSET=40
  [ "$(_ANFS_TABLE=json anfs_table < <(prows))" = '{"rows":[],"total":7,"offset":40}' ]
  # after the filters and the sort; --offset alone: every row after the first N
  CLI_FILTER[status]=stopped CLI_SORT=-name CLI_OFFSET=1 CLI_LIMIT=""
  [ "$(_ANFS_TABLE=json anfs_table < <(prows) | jq -c '[[.rows[].name], .total]')" = '[["n4","n2"],3]' ]
  # piped: the next page's flag is the next offset
  CLI_FILTER=() CLI_SORT="" CLI_OFFSET=2 CLI_LIMIT=2
  run --separate-stderr anfs_table < <(prows)
  [ "${#lines[@]}" -eq 2 ] && [[ "$stderr" == "next: t ls … --offset 4"* ]]
  # a command that paged itself gives its total
  anfs_list_paged abcd 12
  [ "$(anfs_list_page_json '[1,2]')" = '{"rows":[1,2],"total":12,"offset":2,"next_cursor":"abcd"}' ]
}

@test "anfs_list_paged and anfs_list_filtered: what a command did itself is not done again; anfs_list_page_json; anfs_list_filters" {
  declared
  CLI_FILTER[status]=stopped CLI_LIMIT=2 CLI_AFTER=""
  # filtered by the command: anfs_table pages what it was given
  anfs_list_filtered
  [ "$(_ANFS_TABLE=json anfs_table < <(prows) | jq -c '[.rows[].name]')" = '["n1","n2"]' ]
  # paged by the command: printed as given, with its next cursor
  anfs_list_paged abcd
  [ "$(_ANFS_TABLE=json anfs_table < <(prows) | jq -c '[(.rows | length), .next_cursor]')" = '[7,"abcd"]' ]
  [ "$(anfs_list_page_json '[1,2]')" = '{"rows":[1,2],"offset":0,"next_cursor":"abcd"}' ]
  CLI_LIMIT=""
  [ "$(anfs_list_page_json '[1,2]')" = '[1,2]' ]
  unset _AL_FILTERED _AL_PAGED _AL_NEXT _AL_TOTAL
  # the parsed filters, for a command's own query: key, column, list or not, values (no NOT: a ^ is
  # a character of the glob)
  CLI_PATTERNS=('web*') CLI_FILTER=() CLI_FILTER[paths]='/a,/b' CLI_FILTER[status]='^run*'
  anfs_list_filters
  [ "${#ANFS_LF_KEY[@]}" = 3 ] && [ "${ANFS_LF_KEY[0]}" = name ] && [ "${ANFS_LF_VALUES[0]}" = 'web*' ]
  local i
  for i in 1 2; do
    case "${ANFS_LF_KEY[$i]}" in
      paths) [ "${ANFS_LF_IDX[$i]} ${ANFS_LF_LIST[$i]}" = "2 true" ] && [ "${ANFS_LF_VALUES[$i]}" = "/a${ANFS_US}/b" ] ;;
      status) [ "${ANFS_LF_IDX[$i]} ${ANFS_LF_LIST[$i]}" = "1 false" ] && [ "${ANFS_LF_VALUES[$i]}" = '^run*' ] && [ -z "${ANFS_LF_NEG+set}" ] ;;
      *) false ;;
    esac
  done
  # a cursor names its tool, command and order
  CLI_FILTER=() CLI_PATTERNS=()
  anfs_list_cursor "x" && CLI_AFTER="$REPLY"
  anfs_list_cursor_read
  [ "${ANFS_CURSOR[*]}" = x ]
  CLI_COMMAND=other
  cli_cmd other "Other" --table "NAME:name"
  run anfs_list_cursor_read
  [ "$status" -eq 64 ]
}

@test "the list flags on the line: --<field> <values> (a declared column, else a usage error naming them), --limit N, --after" {
  cat > "$BATS_TEST_TMPDIR/pager" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
CLI_TOOL=pager
cli_cmd ls "List" --table "NAME:name STATUS:status"
cmd_ls() { for k in 1 2 3 4 5; do anfs_row "n\$k" "\$( (( k % 2 )) && echo up || echo down )"; done | anfs_table; }
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/pager"
  local P="$BATS_TEST_TMPDIR/pager"
  run "$P" ls --status up,down --limit 2 --json
  [ "$status" -eq 0 ] && [ "$(jq -c '[.rows[].name]' <<< "$output")" = '["n1","n2"]' ]
  run "$P" ls --status=up --limit=1 --after "$(jq -r .next_cursor <<< "$output")" --json
  [ "$status" -eq 64 ]
  run "$P" ls --status up --limit 1 --json
  run "$P" ls --status up --after "$(jq -r .next_cursor <<< "$output")" --json
  [ "$(jq -c '[.rows[].name]' <<< "$output")" = '["n3","n5"]' ]
  run "$P" ls --colour red
  [ "$status" -eq 64 ] && [[ "$output" == *"--<key> of its columns, name, status;"* ]]
  run "$P" ls --limit 0
  [ "$status" -eq 64 ] && [[ "$output" == *"--limit takes a number of rows from 1"* ]]
  run "$P" ls --limit 1 --limit 2
  [ "$status" -eq 64 ]
  # --offset N (from 0), not with --after
  run "$P" ls --limit 2 --offset 2 --json
  [ "$status" -eq 0 ] && [ "$(jq -c '[[.rows[].name], .total, .offset]' <<< "$output")" = '[["n3","n4"],5,2]' ]
  run "$P" ls --offset=0 --json
  [ "$status" -eq 0 ] && [ "$(jq -c '[(.rows | length), .total, .offset]' <<< "$output")" = '[5,5,0]' ]
  run "$P" ls --offset -1
  [ "$status" -eq 64 ]
  run "$P" ls --offset x
  [ "$status" -eq 64 ] && [[ "$output" == *"--offset takes a number of rows from 0"* ]]
  run "$P" ls --limit 1 --json
  run "$P" ls --offset 1 --after "$(jq -r .next_cursor <<< "$output")"
  [ "$status" -eq 64 ] && [[ "$output" == *"--after or --offset"* ]]
  run "$P" ls --help
  [[ "$output" == *"--limit=<N>"*"--after=<CURSOR>"* ]]
}

@test "anfs_list_match: a row through the running list's patterns and filters; anfs_list_filtering" {
  declared
  not anfs_list_filtering
  anfs_list_match "$(anfs_row x y)"
  CLI_FILTER[status]='run*'
  anfs_list_filtering
  anfs_list_match "$(anfs_row core/web9 running)"
  not anfs_list_match "$(anfs_row core/web9 stopped)"
  # a glob with no / is a source/name's name too; nocasematch is left as it was
  CLI_FILTER=() CLI_PATTERNS=('WEB?')
  _AL_FOR=""
  anfs_list_match "$(anfs_row core/web9 x)"
  not anfs_list_match "$(anfs_row core/web10 x)"
  not shopt -q nocasematch
}

@test "anfs_list_completing: true only while completion runs the list" {
  declared
  not anfs_list_completing
  _ANFS_LIST_COMPLETING=1 anfs_list_completing
}

# --- A list's settings (anfs-0dy7o): <PREFIX>_<COMMAND>_SORT and _COLUMNS -----------------------

# A tool with settings (paths.sh loads its local.env), a list under a group: `lst thing list`
settings_tool() {
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  mkdir -p "$XDG_CONFIG_HOME/anfs/tools/lst"
  echo '#ANFS_LST_X=1' > "$XDG_CONFIG_HOME/anfs/tools/lst/lst.env"
  L="$BATS_TEST_TMPDIR/lst"
  cat > "$L" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/bash.sh"
source "$LIB/paths.sh"
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
anfs_tool_paths lst
CLI_TOOL=lst
cli_group thing "Things"
cli_cmd "thing list" "The things" --table "NAME:name STATUS:status N:n# :extra"
cmd_thing_list() { for k in 3 1 4 2; do anfs_row "n\$k" "\$(( k % 2 ))" "\$k" "x\$k"; done | anfs_table; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$L"
  LOCAL="$XDG_CONFIG_HOME/anfs/tools/lst/lst.local.env"
}
names() { cut -f1 <<< "$output" | paste -sd' ' -; }

@test "a list's sort setting: local.env sorts it, the environment beats it, --sort both, --sort= the command's own" {
  settings_tool
  run "$L" thing ls
  [ "$(names)" = "n3 n1 n4 n2" ]
  echo 'ANFS_LST_THING_LIST_SORT=-n' > "$LOCAL"
  run "$L" thing ls
  [ "$status" -eq 0 ] && [ "$(names)" = "n4 n3 n2 n1" ]
  # keys as --sort's: case-insensitive, comma-separated, -key descending
  ANFS_LST_THING_LIST_SORT=STATUS,-name run "$L" thing ls
  [ "$(names)" = "n4 n2 n3 n1" ]
  run "$L" thing ls --sort=name
  [ "$(names)" = "n1 n2 n3 n4" ]
  ANFS_LST_THING_LIST_SORT=status run "$L" thing ls --sort -name
  [ "$(names)" = "n4 n3 n2 n1" ]
  run "$L" thing ls --sort=
  [ "$(names)" = "n3 n1 n4 n2" ]
  # set and empty in the environment: no setting's order (the environment wins over the file)
  ANFS_LST_THING_LIST_SORT= run "$L" thing ls
  [ "$(names)" = "n3 n1 n4 n2" ]
  # every form: --json and tsv the same rows, sorted; the filters still apply
  run "$L" thing ls --json
  [ "$(jq -c '[.[].name]' <<< "$output")" = '["n4","n3","n2","n1"]' ]
  _ANFS_TABLE=tsv run "$L" thing ls --status=1
  [ "$(names)" = "n3 n1" ]
  # completion's run takes no setting
  _ANFS_LIST_COMPLETING=1 run "$L" thing ls
  [ "$(names)" = "n3 n1 n4 n2" ]
}

@test "a list's setting with a key it does not have: one warning naming the setting and the key, the command's own order" {
  settings_tool
  echo 'ANFS_LST_THING_LIST_SORT=n,bogus' > "$LOCAL"
  run --separate-stderr "$L" thing ls
  [ "$status" -eq 0 ] && [ "$(names)" = "n3 n1 n4 n2" ]
  [ "$stderr" = "lst: warning: ANFS_LST_THING_LIST_SORT: no key 'bogus' (lst thing list's: name status n extra); the command's own order" ]
  ANFS_LST_THING_LIST_COLUMNS=nope run --separate-stderr "$L" thing ls --sort=name
  [ "$status" -eq 0 ] && [ "${lines[0]}" = $'n1\t1\t1' ]
  [[ "$stderr" == *"ANFS_LST_THING_LIST_COLUMNS: no key 'nope'"*"the command's own columns" ]]
  # the line's flag is still checked: a usage error
  run "$L" thing ls --sort=bogus
  [ "$status" -eq 64 ]
}

@test "a list's columns setting: the person's forms only; the environment beats it, --columns both, --columns= them all" {
  settings_tool
  echo 'ANFS_LST_THING_LIST_COLUMNS=n,NAME' > "$LOCAL"
  run "$L" thing ls
  [ "${lines[0]}" = $'3\tn3' ]
  _ANFS_TABLE=aligned run "$L" thing ls
  [ "${lines[0]}" = "N  NAME" ]
  ANFS_LST_THING_LIST_COLUMNS=extra run "$L" thing ls
  [ "${lines[0]}" = x3 ]
  ANFS_LST_THING_LIST_COLUMNS=extra run "$L" thing ls --columns=status
  [ "${lines[0]}" = 1 ]
  run "$L" thing ls --columns=
  [ "${lines[0]}" = $'n3\t1\t3' ]
  # under --json every key: a program reads them
  run "$L" thing ls --json
  [ "$(jq -c '.[0] | keys' <<< "$output")" = '["extra","n","name","status"]' ]
  _ANFS_TABLE=json run "$L" thing ls
  [ "$(jq -c '.[0] | keys' <<< "$output")" = '["extra","n","name","status"]' ]
  # --columns on the line still cuts --json
  run "$L" thing ls --json --columns=name
  [ "$(jq -c '.[0] | keys' <<< "$output")" = '["name"]' ]
}

@test "a list's sort setting pages as --sort does: the cursor carries its keys; a cursor of another order names the setting" {
  settings_tool
  echo 'ANFS_LST_THING_LIST_SORT=-n' > "$LOCAL"
  run "$L" thing ls --limit 3 --json
  [ "$(jq -c '[.rows[].name]' <<< "$output")" = '["n4","n3","n2"]' ]
  local cur
  cur=$(jq -r .next_cursor <<< "$output")
  run "$L" thing ls --after "$cur" --json
  [ "$(jq -c '[.rows[].name]' <<< "$output")" = '["n1"]' ]
  # the same order by the flag: the same cursor
  : > "$LOCAL"
  run "$L" thing ls --sort=-n --after "$cur" --json
  [ "$(jq -c '[.rows[].name]' <<< "$output")" = '["n1"]' ]
  ANFS_LST_THING_LIST_SORT=name run "$L" thing ls --after "$cur"
  [ "$status" -eq 64 ] && [[ "$output" == *"given with the same --sort, or ANFS_LST_THING_LIST_SORT"* ]]
}

@test "a list's settings' names: the prefix, the command as declared (the noun off), upper case" {
  declared
  cli_list_setting_name "source list" SORT
  [ "$REPLY" = ANFS_T_SOURCE_LIST_SORT ]
  CLI_TOOL=anfs cli_list_setting_name "source list" COLUMNS
  [ "$REPLY" = ANFS_SOURCE_LIST_COLUMNS ]
  CLI_TOOL=pcm-x cli_list_setting_name "my-thing list" SORT
  [ "$REPLY" = ANFS_PCM_X_MY_THING_LIST_SORT ]
  # a door's sub-tool (anfs tool's CLI_TOOL): its package's prefix
  CLI_TOOL="anfs tool" cli_list_setting_name "validate" SORT
  [ "$REPLY" = ANFS_TOOL_VALIDATE_SORT ]
  cli_list_setting ANFS_T_LS_SORT && [ "$REPLY" = ls ] && [ "$_CLI_LS_WHAT" = SORT ]
  cli_list_setting ANFS_T_LS_COLUMNS && [ "$_CLI_LS_WHAT" = COLUMNS ]
  not cli_list_setting ANFS_T_OTHER_SORT
  not cli_list_setting ANFS_T_LS
  # the implicit noun: `wim list` is declared "item list", its setting ANFS_WIM_LIST_SORT
  run bash -c "source '$LIB/cli.sh'; CLI_TOOL=wim CLI_NOUN=item; cli_cmd 'item list' 'Items' --table 'ITEM:id'; cli_list_setting ANFS_WIM_LIST_SORT && echo \$REPLY"
  [ "$output" = list ]
}

# --- Selecting (anfs-2fev4): <org>/, !<glob>, a list's meta, an action selecting as its list does ---

# A tool with a list that has meta{} and an action that selects from it (`sel thing install`)
selects_tool() {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  X="$BATS_TEST_TMPDIR/sel"
  cat > "$X" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
CLI_TOOL=sel
CLI_NOUN=thing
cli_cmd "thing list" "The things" --opt "-a --all: Every one" --table "THING:thing STATUS:status :tags[] :meta{}"
cmd_list() {
  { anfs_row rws/a on "x y" '{"audience":"user","ui":{"plugin":"p"}}'
    anfs_row rws/b off y '{"audience":["developer","user"]}'
    anfs_row anfs/c on "" ""
    if \${CLI_OPT[all]:-false}; then anfs_row anfs/d off z '{"audience":"developer"}'; fi; } | anfs_table
}
cli_cmd "thing install" "Install things" --selects "thing list --all" --arg "thing..."
cmd_install() { cli_select "\$@"; echo "\$CLI_SELECT_WIDE \${CLI_SELECTED[*]}"; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$X"
}
firsts() { cut -f1 <<< "$output" | paste -sd' ' -; }

@test "a pattern ending in / is everything under it: rws/ is rws/*" {
  selects_tool
  run "$X" ls rws/
  [ "$status" -eq 0 ] && [ "$(firsts)" = "rws/a rws/b" ]
  run "$X" ls --thing anfs/
  [ "$(firsts)" = "anfs/c" ]
}

@test "!<glob> (not): a flag keeps a row matching any plain glob and none of its ! ones; patterns too; \\! is a literal !" {
  selects_tool
  run "$X" ls --status '!on'
  [ "$(firsts)" = "rws/b" ]
  run "$X" ls '!rws/'
  [ "$(firsts)" = "anfs/c" ]
  run "$X" ls 'rws/*,!*b'
  [ "$(firsts)" = "" ]
  run "$X" ls 'rws/*' '!*b'
  [ "$(firsts)" = "rws/a" ]
  # a list key: none of its items may match a ! one
  run "$X" ls --tags '!x'
  [ "$(firsts)" = "rws/b anfs/c" ]
  run "$X" ls --status '\!on'
  [ -z "$output" ]
}

@test "a list's key by its singular (--tag: tags); a list with meta{} filters any other --<name> on meta.<name>, dotted" {
  selects_tool
  run "$X" ls --tag y
  [ "$(firsts)" = "rws/a rws/b" ]
  run "$X" ls --audience user
  [ "$(firsts)" = "rws/a rws/b" ]
  run "$X" ls --audience '!developer'
  [ "$(firsts)" = "rws/a anfs/c" ]
  run "$X" ls --ui.plugin p
  [ "$(firsts)" = "rws/a" ]
  # the rows keep their fields (the meta values are taken off again)
  run "$X" ls --audience user --json
  [ "$(jq -c '.[0] | keys' <<< "$output")" = '["meta","status","tags","thing"]' ]
  # a reserved word is never a meta filter
  run "$X" ls --help
  [ "$status" -eq 0 ] && [[ "$output" == *"Usage: sel list"* ]]
}

@test "an action selects as its list does (--selects): names as given, else the list's rows; nothing selected is 69" {
  selects_tool
  run "$X" install pcm foo
  [ "$output" = "false pcm foo" ]
  run "$X" install rws/
  [ "$output" = "true rws/a rws/b" ]
  # the list's own flags (--all) are the declaration's; the filters alone select
  run "$X" install --audience developer
  [ "$output" = "true rws/b anfs/d" ]
  run "$X" install 'anfs/*' --status off
  [ "$output" = "true anfs/d" ]
  # a meta key no row has is no key: an unknown option, 64, the list's and the action's (a typo
  # never selects); one some row has but none matches selects nothing, 69
  run --separate-stderr "$X" ls --colour x
  [ "$status" -eq 64 ] && [[ "$stderr" == *"unknown option '--colour' (no key of sel thing list, nor a meta: key of any of its rows)"* ]]
  run "$X" install --colour x
  [ "$status" -eq 64 ]
  run "$X" install --audience nobody
  [ "$status" -eq 69 ]
  # --json is the action's: the list it runs prints rows, not JSON
  run "$X" install --json 'rws/*'
  [ "$output" = "true rws/a rws/b" ]
  run --separate-stderr "$X" install none/
  [ "$status" -eq 69 ] && [[ "$stderr" == *"nothing in sel list matches none/"* ]]
  run "$X" install --help
  [[ "$output" == *'--<key>=<VALUE>  Select as `sel thing list` does'* && "$output" == *"or a meta: key"* ]]
}

@test "completion offers a first column's <org>/" {
  selects_tool
  "$X" ls -a > /dev/null
  run bash -c "source '$LIB/cli.sh'; source '$LIB/table.sh'; CLI_TOOL=sel CLI_NOUN=thing; cli_cmd 'thing list' 'x' --table 'THING:thing STATUS:status :tags[] :meta{}'; XDG_CACHE_HOME='$XDG_CACHE_HOME'; _cli_list_values list"
  [[ "$output" == *$'\nrws/\n'* || "$output" == *$'rws/\n'* ]] && [[ "$output" == *"anfs/"* ]]
}

@test "the cache: written by a bare table with no pattern and no filter, never with _ANFS_TABLE_NOCACHE" {
  declared
  local f="$XDG_CACHE_HOME/anfs/lists/t/ls.tsv"
  anfs_table < <(drows) > /dev/null
  [ "$(wc -l < "$f")" -eq 3 ]
  rm -f "$f"
  CLI_PATTERNS=(db)
  anfs_table < <(drows) > /dev/null
  [ ! -e "$f" ]
  CLI_PATTERNS=()
  _ANFS_TABLE_NOCACHE=1 anfs_table < <(drows) > /dev/null
  [ ! -e "$f" ]
  anfs_table "A B" "a b" < <(drows) > /dev/null
  [ ! -e "$f" ]
}

# --- 06-ux-review: the tone map, fitting the terminal, the empty list --------------------------

@test "tones: red what failed, yellow what needs attention, nothing for what is fine" {
  local t
  for t in failed invalid missing rejected dirty "dirty, unpushed"; do _anfs_tone "$t"; [ "$REPLY" = 31 ]; done
  for t in outdated stale partial unpushed pending blocked "no upstream" detached gone; do
    _anfs_tone "$t"; [ "$REPLY" = 33 ]
  done
  for t in ok installed running clean "running, shadowed"; do _anfs_tone "$t"; [ -z "$REPLY" ]; done
}

@test "fit: on a terminal, rows wider than it cut the last column with …; piped and --json never" {
  long="a description that runs on and on, far past the width of any terminal a person has"
  rows() { anfs_row one ok "$long"; anfs_row two outdated short; }
  run bash -c "source '$LIB/table.sh'; $(declare -f rows); long='$long'; rows | _ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=40 anfs_table 'NAME STATUS DESCRIPTION' 'name status description'"
  [ "${lines[0]}" = "NAME  STATUS    DESCRIPTION" ]
  [ "${lines[1]}" = "one   ok        a description that runs…" ]
  [ "${lines[2]}" = "two   outdated  short" ]
  local l
  for l in "${lines[@]}"; do [ "${#l}" -le 40 ]; done
  run bash -c "source '$LIB/table.sh'; $(declare -f rows); long='$long'; rows | _ANFS_TABLE=tsv _ANFS_TABLE_WIDTH=40 anfs_table 'NAME STATUS DESCRIPTION' 'name status description'"
  [[ "${lines[0]}" == *"any terminal a person has" ]]
  # _ANFS_TABLE_FLEX names the column to cut
  run bash -c "source '$LIB/table.sh'; anfs_row '$long' one | _ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=40 _ANFS_TABLE_FLEX=NAME anfs_table 'DESCRIPTION NAME' 'description name'"
  [[ "${lines[1]}" == *"any terminal a person has  one" ]]
}

@test "empty: a declared list with no rows says so on a terminal, on stderr; piped nothing, --json []" {
  cat > "$BATS_TEST_TMPDIR/e" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
CLI_TOOL=demo
cli_cmd list "Things" --table "PACKAGE:package STATUS:status"
cmd_list() { : | anfs_table; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/e"
  _ANFS_TABLE=aligned run --separate-stderr "$BATS_TEST_TMPDIR/e" list
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$stderr" = "demo: no packages" ]
  _ANFS_TABLE=aligned run --separate-stderr "$BATS_TEST_TMPDIR/e" list 'x*'
  [ "$stderr" = "demo: no packages match" ]
  _ANFS_TABLE=aligned _ANFS_TABLE_EMPTY="no packages installed" _ANFS_TABLE_EMPTY_NEXT="demo list --all" \
    run --separate-stderr "$BATS_TEST_TMPDIR/e" list
  [ "$stderr" = $'demo: no packages installed\nnext: demo list --all' ]
  run "$BATS_TEST_TMPDIR/e" list
  [ -z "$output" ]
  run "$BATS_TEST_TMPDIR/e" list --json
  [ "$output" = "[]" ]
}

# --- A list of several kinds' rows (cove, anfs-cfjg3): --table-kind, cli_table_as ---

kinds_tool() {
  X="$BATS_TEST_TMPDIR/kinds"
  cat > "$X" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
source "$LIB/methods.sh"
CLI_TOOL=kd
CLI_NOUN=thing
cli_cmd "thing list" "The things, or their parts" --opt "--kind kind: Whose rows" \\
  --table "THING:id STATE:state :tags[]" --table-kind "part=PART:slug THING:id SIZE:size# :spare?"
cmd_list() {
  if [[ "\${CLI_OPT[kind]:-}" == part ]]; then
    cli_table_as part "parts"
    { anfs_row a#x a 3 true; anfs_row b#y b 1 false; } | anfs_table
  else
    cli_table_as thing "things"
    { anfs_row a on x; anfs_row b off ""; } | anfs_table
  fi
}
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$X"
}

@test "--table-kind: each kind its own columns at run time (cli_table_as), the declaration every kind's keys, x-anfs-kinds in the schema" {
  kinds_tool
  run "$X" ls
  [ "$status" -eq 0 ]
  [ "$output" = $'a\ton\nb\toff' ]
  run "$X" ls --kind part
  [ "$output" = $'a#x\ta\t3\nb#y\tb\t1' ]
  run "$X" ls --kind part --json
  [ "$(jq -c '.[0]' <<< "$output")" = '{"slug":"a#x","id":"a","size":3,"spare":true}' ]
  # a filter of the declaration's keys: the kind asked must have it, else 64 naming its keys
  run "$X" ls --kind part --size 1
  [ "$output" = $'b#y\tb\t1' ]
  run --separate-stderr "$X" ls --kind part --state on
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"--state: parts have no state (their keys: slug id size spare)"* ]]
  run --separate-stderr "$X" ls --columns size
  [ "$status" -eq 64 ]
  [[ "$stderr" == *"things have no size"* ]]
  run "$X" __schema
  rows=$(jq -c '.methods[] | select(.name == "kd.thing.list") | .result.schema.anyOf[0].items' <<< "$output")
  [ "$(jq -c '.properties | keys' <<< "$rows")" = '["id","size","slug","spare","state","tags"]' ]
  [ "$(jq -c '.["x-anfs-kinds"]' <<< "$rows")" = '{"thing":["id","state","tags"],"part":["slug","id","size","spare"]}' ]
}


# --- A list of Quire's records (trinket, anfs-y3nnh): --quire, its columns Quire's ---

# A tool listing the made-up type gadget (core's fixtures/quire: a fake quire answering from
# gadget.json), its rows from JSON (anfs_rows_json) or SQL (anfs_rows_sql); a log of each quire
# call in $QLOG
quire_tool() {
  X="$BATS_TEST_TMPDIR/gq"
  QLOG="$BATS_TEST_TMPDIR/quire.log"
  local fake="$BATS_TEST_DIRNAME/fixtures/quire"
  mkdir -p "$BATS_TEST_TMPDIR/qbin"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\nexec "%s/quire" "$@"\n' "$QLOG" "$fake" > "$BATS_TEST_TMPDIR/qbin/quire"
  chmod +x "$BATS_TEST_TMPDIR/qbin/quire"
  cat > "$X" <<SH
#!/usr/bin/env bash
set -euo pipefail
PATH="$BATS_TEST_TMPDIR/qbin:\$PATH"
source "$LIB/log.sh"
source "$LIB/cli.sh"
source "$LIB/table.sh"
source "$LIB/methods.sh"
CLI_TOOL=gq
CLI_NOUN=gadget
# wear: the summary's derived name; colour: Quire's own (dropped); url only in --json
cli_cmd "gadget list" "The gadgets" \\
  --quire gadget --table "WEAR:wear :url :colour" --table-kind "gadget:sprocket=:spin# :url"
cli_cmd "gadget show" "A gadget" --arg "id" --detail "id"
cmd_list() {
  if [[ "\${CLI_FILTER[kind]:-}" == sprocket ]]; then
    cli_table_as sprocket "sprockets"
    printf '%s\n' '{"id":"g1","kind":"sprocket","teeth":12,"flange_id":"g2","spin":3,"url":"u1"}' | anfs_rows_json | anfs_table
  else
    cli_table_as gadget "gadgets"
    printf '%s\n' '{"id":"g1","kind":"sprocket","state":"new","title":"One\nline","parts_ids":["a","b"],"inspected":[{"by":"p"}]}' \\
      '{"id":"g2","kind":"flange","state":"queued","title":"Two"}' | anfs_rows_json wear | anfs_table
  fi
}
cmd_show() { anfs_field id "\$1"; anfs_detail; }
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$X"
}

@test "--quire: the stored columns, headers, types and order Quire's (x-quire-summary), the tool's derived where the summary names them" {
  quire_tool
  run --separate-stderr "$X" __tables
  [ "$status" -eq 0 ]
  [ "$(tr '\0' '\n' <<< "$output" | grep '^list' | cut -f2 | cut -d' ' -f1-12)" = \
    "GADGET:id KIND:kind STATE:state WEAR:wear TITLE:title :type :teeth# :flange_id :phase :colour :parts_ids[] :made_at" ]
  run "$X" ls
  [ "$status" -eq 0 ]
  [ "$output" = $'g1\tsprocket\tnew\t-\tOne line\ng2\tflange\tqueued\t-\tTwo' ]
  run "$X" ls --json
  [ "$(jq -c '.[0] | [.id, .title, .parts_ids, .inspected, .teeth, .url]' <<< "$output")" = '["g1","One line",["a","b"],[{"by":"p"}],null,null]' ]
  # a kind's own: its summary, its header; the tool's spin a number
  run "$X" ls --kind sprocket --json
  [ "$(jq -c '.[0] | [.id, .teeth, .flange_id, .spin, .url]' <<< "$output")" = '["g1",12,"g2",3,"u1"]' ]
  run "$X" ls --kind sprocket
  [ "$output" = $'g1\t12\tg2\t3' ]
  # what the tool computes, what Quire has of its (colour: dropped), the summary's it derives none of
  [ "$("$X" __quire | tr '\0\037' '\n|')" = $'list\tgadget|wear url|colour|\ngadget:sprocket|spin url||' ]
  # the schema: x-anfs-kinds, Quire's keys typed (teeth a number)
  run "$X" __schema
  rows=$(jq -c '.methods[] | select(.name == "gq.gadget.list") | .result.schema.anyOf[0].items' <<< "$output")
  [ "$(jq -c '.["x-anfs-kinds"].sprocket' <<< "$rows")" = '["id","teeth","flange_id","spin","type","kind","state","title","colour","parts_ids","made_at","inspected","url"]' ]
  [ "$(jq -c '.properties.teeth.type, .properties.inspected.type' <<< "$rows")" = $'["number","null"]\n["array","null"]' ]
}

@test "--quire: read when the command needs it, never at load (help, another command); quire missing is the tool's 69" {
  quire_tool
  run "$X"
  [ "$status" -eq 0 ]
  run "$X" show g1
  [ "$status" -eq 0 ]
  [ ! -e "$QLOG" ]
  run "$X" ls --help
  [[ "$output" == *"title, type, teeth, flange_id"* ]]
  [ "$(cat "$QLOG")" = "show gadget --json" ]
  printf '#!/usr/bin/env bash\nexit 69\n' > "$BATS_TEST_TMPDIR/qbin/quire"
  run --separate-stderr "$X" ls
  [ "$status" -eq 69 ]
  [[ "$stderr" == "gq: quire show gadget failed (69): ppm install anfs/quire" ]]
}

@test "anfs_rows_sql: the same cells from a JSON column in SQLite (a list's words, a map as JSON, a newline a blank)" {
  quire_tool
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  # the list's select over a JSON column, as wim's views use it
  run bash -c 'PATH="'"$BATS_TEST_TMPDIR"'/qbin:$PATH"; source "'"$LIB"'/log.sh"; source "'"$LIB"'/cli.sh"; source "'"$LIB"'/table.sh"
    CLI_TOOL=gq CLI_NOUN=gadget
    cli_cmd "gadget list" "x" --quire gadget --table "WEAR:wear"
    _cli_quire_tables; CLI_COMMAND=list; anfs_rows_sql r.j
    printf "SELECT %s FROM (SELECT %s AS j) r;" "$REPLY" "json('"'"'{\"id\":\"g1\",\"title\":\"a\\nb\",\"parts_ids\":[\"x\",\"y\"],\"inspected\":[{\"by\":\"p\"}],\"teeth\":3}'"'"')" | sqlite3 -separator "|" :memory:'
  [ "$status" -eq 0 ]
  [ "$(cut -d'|' -f1-5,7,11,13 <<< "$output")" = 'g1||||a b|3|x y|[{"by":"p"}]' ]
}
