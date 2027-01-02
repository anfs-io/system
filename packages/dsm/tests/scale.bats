#!/usr/bin/env bats
# A store as it grows (anfs-9v6kv; synth.bash's synthetic store): dsm show answers from the
# index, reading the item and what names it, not the store; dsm validate reads what the index holds
# of the files (their references, the commits not merged, the renames since the last validate), the
# same findings again from what it cached.
# Run: bats packages/dsm/tests/scale.bats </dev/null

load helper
load synth

setup() {
  dsm_setup
  command -v sqlite3 >/dev/null || skip "no sqlite3"
  synth_store 90
  cd "$HOME/syn/docs"
}

# dsm show <id> from the index: --json says of it what dsm list's row says (its state, progress,
# commits and what the graph derives), the text its id, state and progress
show_agrees() {
  local id="$1" a b
  a=$(dsm show "$id" --json | jq -c '{id, state, progress: (.progress // "-"), merged, unmerged, blocked, depth, unblocks}')
  b=$(jq -c --arg id "$id" '.[] | select(.id == $id) | {id, state, progress: (.progress // "-"), merged, unmerged, blocked, depth, unblocks}' <<< "$LIST")
  [ "$a" = "$b" ] || { echo "show $id --json: $a; list: $b" >&2; return 1; }
  a=$(dsm show "$id")
  [[ "$a" == *"Id: $id"*"State: $(jq -r .state <<< "$b")"* ]] || { echo "show $id: $a" >&2; return 1; }
}

# dsm validate's rows, every one (piped: the info ones too, ok), whatever its exit
validate_rows() { dsm validate 2>&1 || true; }

# An awk on PATH before the real one: it says each call that reads references (_ref_scan's, its
# -v LEN=) on ~/awk.log, one line a call, and fails that call when ~/awk.fail is there
fake_awk() {
  local real
  real=$(command -v awk)
  cat > "$BATS_TEST_TMPDIR/bin/awk" <<AWK
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ "\$a" == LEN=* ]]; then
    echo refs >> "$HOME/awk.log"
    [[ ! -e "$HOME/awk.fail" ]] || exit 2
    break
  fi
done
exec "$real" "\$@"
AWK
  chmod +x "$BATS_TEST_TMPDIR/bin/awk"
  hash -r
  [ "$(command -v awk)" = "$BATS_TEST_TMPDIR/bin/awk" ]
}

# notes deep in the store, each path ~700 bytes, more of them than one call's arguments hold
# (ARG_MAX: 1 MiB on macOS): each names the first item in prose and links to its file
deep_notes() {
  local seg dir n i f id
  seg=$(printf 'd%.0s' {1..200})
  dir="deep/a$seg/b$seg/c$seg"
  mkdir -p "$dir"
  f=$(ls records/syn-*.md | grep -v '\..*\.md$' | head -1)
  id=$(sed -n 's/^id: //p' "$f")
  n=$(( $(getconf ARG_MAX) / (${#PWD} + ${#dir} + 20) + 200 ))
  (( n <= 6000 )) || skip "ARG_MAX $(getconf ARG_MAX): too many notes to pass it"
  for (( i = 1; i <= n; i++ )); do
    printf '# Note %d\n\nIt names %s, and [its file](../../../../%s).\n' "$i" "$id" "$f" > "$dir/n$i.md"
  done
  git add -A && git commit -qm "deep notes"
  DEEP_N="$n"
}

@test "scale: the references of more files than one awk's call takes are every file's (anfs-939eo)" {
  local db="$HOME/.cache/anfs/tools/dsm/syn0store1.sqlite3"
  deep_notes
  fake_awk
  dsm index --rebuild >/dev/null
  # the scan took more than one call, and every note's link and prose id is in links
  [ "$(wc -l < "$HOME/awk.log")" -ge 2 ]
  [ "$(sqlite3 "$db" "SELECT count(DISTINCT path) FROM links WHERE path GLOB 'deep/*' AND via = 'link';")" -eq "$DEEP_N" ]
  [ "$(sqlite3 "$db" "SELECT count(DISTINCT path) FROM links WHERE path GLOB 'deep/*' AND via = 'prose';")" -eq "$DEEP_N" ]
}

@test "scale: a scan of the references that fails stops the build and validate, the index kept (anfs-939eo)" {
  local db="$HOME/.cache/anfs/tools/dsm/syn0store1.sqlite3" was
  fake_awk
  dsm index --rebuild >/dev/null
  was=$(sqlite3 "$db" "SELECT count(*) FROM links;")
  [ "$was" -gt 0 ]
  touch "$HOME/awk.fail"
  printf '\nSee the first.\n' >> "$(ls records/syn-*.md | grep -v '\..*\.md$' | head -1)"
  git commit -qam edit
  run dsm index --rebuild
  [ "$status" -ne 0 ]
  [[ "$output" == *"the references could not be read"* ]]
  [ "$(sqlite3 "$db" "SELECT count(*) FROM links;")" -eq "$was" ]
  # as JSON lines (the ui's calls, ANFS_JSON): the warning stays out of the index's SQL script (it
  # was a line of it: sqlite's "unrecognized token: {")
  ANFS_JSON=1 run dsm index --rebuild
  [ "$status" -ne 0 ]
  [[ "$output" == *"the references could not be read"* ]]
  [[ "$output" != *"unrecognized token"* && "$output" != *"Parse error"* ]]
  [ "$(sqlite3 "$db" "SELECT count(*) FROM links;")" -eq "$was" ]
  run dsm validate
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not be read"* ]]
}
