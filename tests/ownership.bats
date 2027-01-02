#!/usr/bin/env bats
# tests/ownership.sh, the ownership ratchet (core AGENTS.md, "One tool keeps each kind";
# lib/anfs/ownership.sh): on a fake repo (a temp git repo) whose packages declare what they keep,
# then on this checkout with its .ownership-allow. A temp HOME; reads nothing outside it but this
# checkout (its declarations) and the extensions checkout beside it, when there.
# Run: bats tests/ownership.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CHECK="$CORE/tests/ownership.sh"
  LIB="$CORE/distro/lib/anfs/ownership.sh"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state" \
    XDG_CONFIG_HOME="$T/config" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  mkdir -p "$HOME"
  # the fake repo's declarations, and none from the sources (an empty HOME has none)
  R="$T/repo"
  export OWNERSHIP_DECLARED="$R"
  K="$R/packages/zzkeep"
  mkdir -p "$K/home/.local/bin" "$K/home/.local/lib/zzkeep" "$R/packages/zzuse/home/.local/bin" "$R/docs"
  cat > "$K/package.yml" <<'EOF'
version: 0.1.0
meta:
  section: section.schema.yml
  kinds:
    - {name: zzrecs, class: record, files: ["zzrecs/*.md"], fields: [zzstate]}
    - {name: zzthings, noun: zzthing}
  keeps:
    state: [zzkeep]
    files: {zzstore: [.zz/store.yml]}
    trailers: [Zz-Item]
    library: .local/lib/zzkeep
EOF
  printf '#!/usr/bin/env bash\necho "$ANFS_ZZKEEP_STATE_HOME"/zzrecs/x.md\n' > "$K/home/.local/bin/zzkeep"
  chmod +x "$K/home/.local/bin/zzkeep"
  printf '_zz_private() { :; }\nzz_public() { :; }\n' > "$K/home/.local/lib/zzkeep/zz.sh"
  printf 'version: 0.1.0\n' > "$R/packages/zzuse/package.yml"
  U="$R/packages/zzuse/home/.local/bin/zzuse"
  printf '#!/usr/bin/env bash\nzzkeep list --json | jq .\n' > "$U"
  git -C "$R" init -q
  git -C "$R" add -A
}

@test "a clean repo passes" {
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a planted violation of each kind fails, with what to do" {
  cat >> "$U" <<'EOF'
d="${ANFS_ZZKEEP_STATE_HOME:-$XDG_STATE_HOME/zzkeep}"
for f in "$store"/zzrecs/*.md; do :; done
awk '/^zzstate:/' "$f"
yq -r '.name' "$dir/zzthing.yml"
[[ -f "$d/.zz/store.yml" ]]
git log --format=%B | grep 'Zz-Item:'
yq -r '.zzkeep.colour' "$space"
EOF
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzuse:3: zzkeep's state"* ]]
  [[ "$output" == *"zzuse:4: zzkeep's zzrecs"* ]]
  [[ "$output" == *"zzuse:5: zzkeep's zzrecs"* ]]
  [[ "$output" == *"zzuse:6: zzkeep's zzthings"* ]]
  [[ "$output" == *"zzuse:7: zzkeep's zzstore"* ]]
  [[ "$output" == *"zzuse:8: zzkeep's trailers"* ]]
  [[ "$output" == *"zzuse:9: zzkeep's section"* ]]
  [[ "$(grep -c "zzkeep's" <<< "$output")" -eq 7 ]]
  [[ "$output" == *"Call the keeper's command"* && "$output" == *".ownership-allow"* ]]
}

@test "a record kind with store: has its files kept by the store and its fields by its tool" {
  # zzwork's kind is kept in zzkeep's store: zzkeep names its files, never its fields; zzwork
  # names its fields (it hands their writes to the store), never its files (its declaration's
  # files: and place: name them, and are none)
  W="$R/packages/zzwork"
  mkdir -p "$W/home/.local/bin"
  cat > "$W/package.yml" <<'EOF'
version: 0.1.0
meta:
  kinds:
    - name: zztasks
      class: record
      files: ["zztasks/*.md"]
      fields: [zzdone]
      store: zzkeep
      place: "zztasks/{id}-{slug}.md"
EOF
  printf '#!/usr/bin/env bash\nzzkeep record update x "zzdone: yes"\n' > "$W/home/.local/bin/zzwork"
  printf 'for f in "$store"/zztasks/*.md; do :; done\n' >> "$K/home/.local/bin/zzkeep"
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  printf 'awk "/^zzdone:/" "$f"\n' >> "$K/home/.local/bin/zzkeep"
  printf 'cat "$s"/zztasks/*.md\n' >> "$W/home/.local/bin/zzwork"
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzkeep:4: zzwork's zztasks"* ]]
  [[ "$output" == *"zzwork:3: zzkeep's zztasks"* ]]
  [[ "$(grep -c "'s zztasks" <<< "$output")" -eq 2 ]]
}

@test "a private function of a sourced library fails; its public ones do not" {
  printf 'source "$(anfs_lib_dir zzkeep)/zz.sh"\nzz_public\n_zz_private\n' >> "$U"
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzuse:5: zzkeep's library"* ]]
  [[ "$output" != *"zzuse:4:"* ]]
}

@test "not hits: the keeper's own code, comments, messages, help, a package.yml's meta key, docs, tests, untracked files" {
  cat >> "$U" <<'EOF'
# reads $ANFS_ZZKEEP_STATE_HOME/zzrecs/x.md
echo "see $XDG_STATE_HOME/zzkeep"
  "Each is zzrecs/<name>.md in its store"
cli_cmd show "a zzrecs/<id>.md, by its id"
grep -q x "$dir/zzthing.yml"   # zzthing.yml as a word in a comment after code: still a hit
yq -r '.meta.zzsec.x // ""' "$pkg/package.yml"
EOF
  mkdir -p "$R/packages/zzuse/tests"
  echo 'cat "$ANFS_ZZKEEP_STATE_HOME/x"' > "$R/packages/zzuse/tests/t.bats"
  echo 'ANFS_ZZKEEP_STATE_HOME' > "$R/docs/guide.md"
  echo 'ANFS_ZZKEEP_STATE_HOME' > "$R/packages/zzuse/untracked.sh"
  git -C "$R" add packages/zzuse/tests docs packages/zzuse/home
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$(grep -c "zzkeep's" <<< "$output")" -eq 1 ]]
  [[ "$output" == *"zzuse:7: zzkeep's zzthings"* ]]
}

@test ".ownership-allow: a listed hit passes; another what in the file fails; a fixed one's line is said, then removed" {
  printf 'd="$ANFS_ZZKEEP_STATE_HOME"\nyq . "$x/zzthing.yml"\n' >> "$U"
  git -C "$R" add -A
  printf '# debts\n\npackages/zzuse/home/.local/bin/zzuse:zzkeep:state anfs-0000 # why\n' > "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzuse:4: zzkeep's zzthings"* ]]
  [[ "$output" != *"zzkeep's state"* ]]
  echo 'packages/zzuse/home/.local/bin/zzuse:zzkeep:zzthings anfs-0000' >> "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # the state hit fixed: its line is stale, said, and the check still passes
  sed -i.bak '3d' "$U" && rm -f "$U.bak"
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no longer match"*"zzuse:zzkeep:state"* ]]
  # its line removed: passes, nothing said
  grep -v ':zzkeep:state ' "$R/.ownership-allow" > "$T/allow" && mv "$T/allow" "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test ".ownership-allow: a line without an item fails" {
  printf 'd="$ANFS_ZZKEEP_STATE_HOME"\n' >> "$U"
  git -C "$R" add -A
  printf 'packages/zzuse/home/.local/bin/zzuse:zzkeep:state # no item\n' > "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"name no item"*"zzuse:zzkeep:state"* ]]
}

@test ".ownership-allow: an item of format 4 on (ten of a-z0-9, no prefix) names the debt; another word does not" {
  printf 'd="$ANFS_ZZKEEP_STATE_HOME"\n' >> "$U"
  git -C "$R" add -A
  printf 'packages/zzuse/home/.local/bin/zzuse:zzkeep:state 1z8u88k7lm # its item\n' > "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  printf 'packages/zzuse/home/.local/bin/zzuse:zzkeep:state someday # no item\n' > "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"name no item"*"zzuse:zzkeep:state"* ]]
}

@test "--cached scans the index; --print lists the keys; paths scope the scan" {
  printf 'd="$ANFS_ZZKEEP_STATE_HOME"\n' >> "$U"
  run "$CHECK" --cached "$R"
  [ "$status" -eq 0 ]
  git -C "$R" add -A
  run "$CHECK" --print "$R"
  [ "$status" -eq 0 ]
  [ "$output" = "packages/zzuse/home/.local/bin/zzuse:zzkeep:state" ]
  run "$CHECK" "$R" packages/zzkeep
  [ "$status" -eq 0 ]
}

@test "whose code a path is: its package, a drop-in's tool, distro's core or tool, a container's hooks pcm" {
  # shellcheck source=../distro/lib/anfs/ownership.sh
  source "$LIB"
  [ "$(anfs_ownership_owner packages/dsm/home/.local/bin/dsm)" = dsm ]
  [ "$(anfs_ownership_owner packages/acme-agent/home/.local/lib/agm.d/acme-agent/run)" = agm ]
  [ "$(anfs_ownership_owner packages/dsm/home/.local/lib/anfs.d/dsm/hooks/commit-msg)" = dsm ]
  [ "$(anfs_ownership_owner distro/lib/anfs/lease.sh)" = core ]
  [ "$(anfs_ownership_owner distro/bin/ppm)" = ppm ]
  [ "$(anfs_ownership_owner distro/lib/ppm/packages.sh)" = ppm ]
  [ "$(anfs_ownership_owner containers/postgres/bind)" = pcm ]
  [ "$(anfs_ownership_owner containers/ui/lib/anfs/x.rb)" = ui ]
  [ "$(anfs_ownership_owner images/debian-13/test.sh)" = pmm ]
}

@test "a declared resource kind's folder is its tool's code, as its package declares it (no name in core)" {
  mkdir -p "$R/zzthings/one" "$R/zzrecs"
  printf '#!/usr/bin/env bash\nyq -r ".name" "$dir/zzthing.yml"\nawk "/^zzstate:/" "$f"\n' > "$R/zzthings/one/run.sh"
  printf '#!/usr/bin/env bash\nyq -r ".name" "$dir/zzthing.yml"\n' > "$R/zzrecs/run.sh"
  git -C "$R" add -A
  run "$CHECK" --print "$R"
  [ "$status" -eq 0 ]
  [[ "$output" != *"zzthings/one/run.sh"* ]]
  # a record kind's folder is not a resource's: whose it is stays the repo's
  [ "$output" = "zzrecs/run.sh:zzkeep:zzthings" ]
}

# anfs tool validate's keeps row (lib/anfs/tool.sh's _tc_keeps), its libraries sourced in a subshell
keeps_row() {
  bash -c 'for f in paths log cli table validate tool; do source "$1/$f.sh"; done
    _ANFS_LIB_DIR=$1
    _tc_keeps "$2" "zz/${2##*/}"
    printf "%s\n" "${_ANFS_V_ROWS[@]}" | tr "\037\036" "||"' _ "$CORE/distro/lib/anfs" "$1"
}

@test "anfs tool validate's keeps row: a hit fails, an allowed one is a known debt, a path handed out fails" {
  printf 'd="$ANFS_ZZKEEP_STATE_HOME"\n' >> "$U"
  git -C "$R" add -A
  run keeps_row "$R/packages/zzuse"
  [ "$status" -eq 0 ]
  [[ "$output" == *"keeps"*"fail"*"home/.local/bin/zzuse:3 zzkeep's state"* ]]
  echo 'packages/zzuse/home/.local/bin/zzuse:zzkeep:state anfs-0000' > "$R/.ownership-allow"
  run keeps_row "$R/packages/zzuse"
  [[ "$output" == *"keeps"*"ok"*"1 known debt in .ownership-allow"* ]]
  # a keeper whose list hands out a path to a file (anfs-860hm Q10): fails; allowed, a known debt
  printf 'cli_cmd list "the zzthings" --table "NAME:name :file"\n' >> "$K/home/.local/bin/zzkeep"
  git -C "$R" add -A
  run keeps_row "$K"
  [[ "$output" == *"keeps"*"fail"*"hands out a path (list: file)"* ]]
  echo 'packages/zzkeep/home/.local/bin/zzkeep:zzkeep:handout anfs-0000' >> "$R/.ownership-allow"
  run keeps_row "$K"
  [[ "$output" == *"keeps"*"ok"*"1 known debt"* ]]
  # not in a checkout: nothing to hold it to
  mkdir -p "$T/loose"
  printf 'version: 0.1.0\n' > "$T/loose/package.yml"
  run keeps_row "$T/loose"
  [[ "$output" == *"keeps"*"skip"*"not in a git checkout"* ]]
}

@test "a hand-out (anfs-860hm Q10): a keeper's --json key file, manifest or <x>_file fails; a record's path, a record kind's command, validate's findings, a package with no kind do not" {
  cat >> "$K/home/.local/bin/zzkeep" <<'EOF'
cli_cmd "zzthing list" "the zzthings" --table "NAME:name :file"
cli_cmd "zzthing show" "one" --detail "name state_file"
cli_cmd "zzrecs list" "the records" --table "ID:id :file :path"
cli_cmd "record list" "every record" --table "ID:id :file"
cli_cmd "validate zzthing" "rules" --table "THING:thing :file"
cli_cmd "zzthing path" "its directory" --table "NAME:name :path"
EOF
  printf 'cli_cmd list "x" --table "NAME:name :file"\n' >> "$U"
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzkeep:"*": zzkeep's handout"* ]]
  [ "$(grep -c "zzkeep's handout" <<< "$output")" -eq 2 ]
  run "$CHECK" --print "$R"
  [[ "$output" == *"packages/zzkeep/home/.local/bin/zzkeep:zzkeep:handout"* ]]
  [[ "$output" != *zzuse* ]]
  bash -c 'source "$1"; anfs_ownership_handouts "$2"' _ "$LIB" "$R" > "$T/h"
  [ "$(cut -f4 "$T/h" | sed 's/^[0-9]* //' | sort | tr '\n' ,)" = "zzthing list: file,zzthing show: state_file," ]
  echo 'packages/zzkeep/home/.local/bin/zzkeep:zzkeep:handout anfs-0000' > "$R/.ownership-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
}

@test "this checkout passes with its .ownership-allow, and so does the extensions checkout beside it" {
  unset OWNERSHIP_DECLARED
  # the extensions checkout: OWNERSHIP_EXTENSIONS (a job's worktree), else the one beside this
  ext=${OWNERSHIP_EXTENSIONS:-$CORE/../extensions}
  if [ -d "$ext/packages" ]; then ext=$(cd "$ext" && pwd); export OWNERSHIP_DECLARED="$ext"; else ext=; fi
  run "$CHECK" "$CORE"
  [ "$status" -eq 0 ]
  if [ -n "$ext" ] && [ -f "$ext/.ownership-allow" ]; then
    run "$CHECK" "$ext"
    [ "$status" -eq 0 ]
  fi
}

@test "a field's name as a cli.sh --arg or --opt spec is the argument's help, not front matter; a write beside it still hits" {
  # a tool's own argument named as another's field, the shape of report ba0b03ae
  cat >> "$U" <<'EOF2'
cli_cmd "network show" "A site's network" \
  --arg "zzstate: An entry of network.yml" "${_site[@]}" \
  --opt '--zzstate x: zzstate: the value' \
  --grant read
cli_cmd "network set" "Set it" --arg "zzstate: An entry" --arg "[value]"; printf 'zzstate: %s\n' "$v" > "$f"
EOF2
  git -C "$R" add -A
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$(grep -c "zzkeep's" <<< "$output")" -eq 1 ]]
  [[ "$output" == *"zzuse:7: zzkeep's zzrecs"* ]]
}
