#!/usr/bin/env bats
# tests/store-side.sh, the store-side ratchet (core AGENTS.md, "The document layers";
# lib/anfs/ownership.sh's anfs_ownership_store_rules and _scan; anfs-tzel4): on a fake repo (a temp
# git repo) whose packages declare a record kind kept by a store tool, then on this checkout with
# its .store-side-allow. A temp HOME; reads nothing outside it but this checkout.
# Run: bats tests/store-side.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CHECK="$CORE/tests/store-side.sh"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state" \
    XDG_CONFIG_HOME="$T/config" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  [ "$HOME" != /Users/robertroach ] || return 1
  mkdir -p "$HOME"
  R="$T/repo"
  export OWNERSHIP_DECLARED="$R"
  # zzwork declares a record kind kept by zzstore, with fields, an alias and links; zzstore keeps a
  # kind of its own whose field shares a name with zzwork's (zzrefs)
  mkdir -p "$R/packages/zzwork/home/.local/bin" "$R/packages/zzstore/home/.local/lib/zzstore" \
    "$R/packages/zzstore/ui/lib" "$R/packages/zzother/home/.local/bin"
  cat > "$R/packages/zzwork/package.yml" <<'YML'
version: 0.1.0
meta:
  kinds:
    - name: zzrecs
      class: record
      files: ["zzrecs/*.md"]
      fields: [zzstate]
      store: zzstore
      place: "zzrecs/{id}-{slug}.md"
      alias: {fields: [zzname], unless: {zzstate: [gone]}, latest: zzclosed}
      links: [zzrefs]
YML
  cat > "$R/packages/zzstore/package.yml" <<'YML'
version: 0.1.0
meta:
  kinds:
    - {name: zzdocs, class: record, files: ["zzdocs/*.md"], fields: [zzrefs]}
YML
  printf 'version: 0.1.0\n' > "$R/packages/zzother/package.yml"
  L="$R/packages/zzstore/home/.local/lib/zzstore/store.sh"
  cat > "$L" <<'SH'
#!/usr/bin/env bash
ZZ_ID_RE='^[a-z][a-z0-9]{0,11}-[0-9a-z]{4,8}$'
for f in "$src"/zzdocs/*.md; do v="${DOC_VAL["$i${US}zzrefs"]:-}"; done
SH
  printf '#!/usr/bin/env bash\nzzstore list --json | jq .\n' > "$R/packages/zzother/home/.local/bin/zzother"
  git -C "$R" init -q
  git -C "$R" add -A
}

@test "a clean repo passes" {
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "the store tool naming another kind's place or a field of it fails, each said" {
  cat >> "$L" <<'SH'
for f in "$src"/zzrecs/*.md; do :; done
case "$rel" in zzrecs/*) : ;; esac
v="${DOC_VAL["$i${US}zzstate"]:-}"
w="${DOC_VAL["$i$US"zzname]:-}"
_idx_sql "SELECT json_extract(front_matter, '$.zzclosed') FROM records"
git log -G'^zzstate:' -- zzrecs
SH
  git -C "$R" add -A
  run "$CHECK" --print "$R"
  [ "$status" -eq 0 ]
  for k in place zzstate zzname zzclosed; do
    printf '%s\n' "$output" | grep -qx "packages/zzstore/home/.local/lib/zzstore/store.sh:zzrecs:$k"
  done
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"store.sh:4: the zzrecs' place"* ]]
  [[ "$output" == *"the zzrecs' field zzstate"* ]]
  [[ "$output" == *".store-side-allow"* ]]
}

@test "a copy of the id grammar fails in any package; the store tool's own definition does not" {
  printf '[[ "$t" =~ ^[a-z][a-z0-9]*-[a-z0-9]{4,}$ ]] && echo id\n' >> "$R/packages/zzother/home/.local/bin/zzother"
  mkdir -p "$R/packages/zzwork/ui/lib"
  printf 'ID_PATTERN = "[a-z][a-z0-9]*-[0-9a-z]+"\n' > "$R/packages/zzwork/ui/lib/ids.rb"
  git -C "$R" add -A
  run "$CHECK" --print "$R"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' packages/zzother/home/.local/bin/zzother:records:id packages/zzwork/ui/lib/ids.rb:records:id)" ]
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzother:3: a copy of the id grammar"* ]]
}

@test "not hits: another package naming the place, a field of the store tool's own kind, comments, messages, help, the ui, tests, docs" {
  cat >> "$L" <<'SH'
# for f in "$src"/zzrecs/*.md: a comment
echo "no zzrecs/ here" >&2
anfs_fail_next 1 "x" "a store has \"$src\"/zzrecs/ and ^zzstate:"
v="${DOC_VAL["$i${US}zzrefs"]:-}"
show() { printf 'see zzrecs/<id>-<slug>.md\n'; }
x=$(yq -r '.zzstate' "$f")
SH
  printf 'see "$src"/zzrecs/*.md and ${US}zzstate\n' > "$R/packages/zzstore/README.md"
  mkdir -p "$R/packages/zzstore/tests"
  printf 'for f in "$src"/zzrecs/*.md; do :; done\n' > "$R/packages/zzstore/tests/x.bats"
  printf 'HREF = "/zzrecs/#{id}"\n' > "$R/packages/zzstore/ui/lib/paths.rb"
  printf 'for f in "$src"/zzrecs/*.md; do :; done\n' >> "$R/packages/zzother/home/.local/bin/zzother"
  git -C "$R" add -A
  run "$CHECK" --print "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test ".store-side-allow: a listed hit passes; another field in the file fails; a fixed one's line is said" {
  printf 'for f in "$src"/zzrecs/*.md; do :; done\n' >> "$L"
  git -C "$R" add -A
  printf '# debts\npackages/zzstore/home/.local/lib/zzstore/store.sh:zzrecs:place zz-a1b2 # the walk\n' > "$R/.store-side-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  printf 'v="${DOC_VAL["$i${US}zzstate"]:-}"\n' >> "$L"
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"field zzstate"* ]]
  [[ "$output" != *"zzrecs' place"* ]]
  sed -E -i.bak '/zzstate|zzrecs/d' "$L"; rm -f "$L.bak"; git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no longer match"*"store.sh:zzrecs:place"* ]]
}

@test ".store-side-allow: a line without an item fails" {
  printf 'packages/zzstore/home/.local/lib/zzstore/store.sh:zzrecs:place\n' > "$R/.store-side-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"name no item"* ]]
}

@test "--cached scans the index; paths scope the scan and the staleness" {
  printf 'for f in "$src"/zzrecs/*.md; do :; done\n' >> "$L"
  run "$CHECK" --cached "$R"
  [ "$status" -eq 0 ]
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  printf 'packages/zzother/home/.local/bin/zzother:records:id zz-a1b2\n' > "$R/.store-side-allow"
  git -C "$R" add -A
  run "$CHECK" "$R" packages/zzstore
  [ "$status" -eq 1 ]
  [[ "$output" != *"no longer match"* ]]
}

@test "this checkout passes with its .store-side-allow" {
  unset OWNERSHIP_DECLARED
  run "$CHECK" "$CORE"
  [ "$status" -eq 0 ]
  [[ "$output" != *"no longer match"* ]]
}
