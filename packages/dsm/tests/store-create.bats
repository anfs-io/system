#!/usr/bin/env bats
# dsm store create <space> [<repo>] (judge, anfs-836z7 Q3, Q7, Q8; spigot, 43zj1tmiuo Q3, Q8, Q14):
# the repository declared by wsm repo create, store.yml, index.md, GLOSSARY.md and records/ in one
# commit, the space's dsm block set by wsm section set. wsm is a fake: it logs its calls, declares
# the repository in the stub's list and makes its clone as wsm does; nothing reaches a remote.

bats_require_minimum_version 1.5.0
load helper

setup() {
  dsm_setup
  # the space acme/ops: its source a git repository (origin on a host and an owner), its
  # space.yml linked into the spaces tree as wsm links it
  git init -q -b main "$HOME/src/ops"
  git -C "$HOME/src/ops" remote add origin git@github.com:acme/ops.git
  printf 'id: acme/ops\nrepositories: []\n' > "$HOME/src/ops/space.yml"
  git -C "$HOME/src/ops" add space.yml && git -C "$HOME/src/ops" commit -q -m space
  mkdir -p "$HOME/spaces/ops"
  ln -s "$HOME/src/ops/space.yml" "$HOME/spaces/ops/space.yml"
  wsm_space acme/ops "$HOME/spaces/ops"
  # the fake wsm: repo create and section set as wsm does them (their calls logged), the rest
  # the stub's
  mv "$BATS_TEST_TMPDIR/bin/wsm" "$BATS_TEST_TMPDIR/bin/wsm-stub"
  cat > "$BATS_TEST_TMPDIR/bin/wsm" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$STUB/wsm.calls"
case "\$1 \${2:-}" in
  "repo create")
    [[ ! -f "$STUB/repo-create-fails" ]] || exit 1
    sp="\$3" name="\$4" url="\$6"
    d="$HOME/spaces/ops/\$name"
    U="\$url" yq -i '.repositories += [{"url": strenv(U)}]' "$HOME/src/ops/space.yml"
    git init -q -b main "\$d" && git -C "\$d" remote add origin "\$url"
    jq --arg r "\$sp/\$name" --arg d "\$d" --arg sp "\$sp" --arg p "\$name" '. + [{repository: \$r, status: "clean", space: \$sp, path: \$p, dir: \$d, role: "code", name: \$p, source: null}]' \
      "$STUB/wsm.json" > "$STUB/wsm.tmp" && mv "$STUB/wsm.tmp" "$STUB/wsm.json" ;;
  "section set")
    [[ "\$5" == --value ]] || exit 64
    B="\$4" V="\$6" yq -i '.[strenv(B)] = (strenv(V) | from_json)' "$HOME/src/ops/space.yml" ;;
  *) exec "$BATS_TEST_TMPDIR/bin/wsm-stub" "\$@" ;;
esac
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/wsm"
  export _DSM_ID_TRY="s000000001 g000000001"
}

@test "store create: wsm declares the repository, the store is committed, the space's block names it" {
  run --separate-stderr dsm store create acme/ops --item acme-k3q7
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  grep -qxF 'repo create acme/ops store --url git@github.com:acme/store-s000000001.git --commit' "$STUB/wsm.calls"
  grep -qxF 'section set acme/ops dsm --value {"stores":{"docs":"store"}} --commit' "$STUB/wsm.calls"
  d="$HOME/spaces/ops/store"
  [ "$(sed -n 's/^id: //p' "$d/store.yml")" = s000000001 ]
  grep -qxF 'prefix: ops' "$d/store.yml"
  grep -qxF 'format: "5"' "$d/store.yml"
  # its schemas: anfs/unit, what every store is given (beret Q5)
  [ "$(yq -o=json -I0 '.schemas' "$d/store.yml")" = '{"anfs/unit":{}}' ]
  [ "$(yq --front-matter=extract -r '.license' "$d/index.md")" = proprietary ]
  [ "$(yq --front-matter=extract -r '.okf_version' "$d/index.md")" = 0.3 ]
  [ "$(yq --front-matter=extract -r '.kind' "$d/GLOSSARY.md")" = glossary ]
  [ -d "$d/records" ]
  [ "$(git -C "$d" rev-list --count HEAD)" -eq 1 ]
  [ -z "$(git -C "$d" status --porcelain)" ]
  git -C "$d" log -1 --format=%B | grep -qxF 'Dsm-Item: acme-k3q7'
  [ "$(git -C "$d" remote get-url origin)" = git@github.com:acme/store-s000000001.git ]
  [ "$(yq -r '.dsm.stores.docs' "$HOME/src/ops/space.yml")" = store ]
  # a store dsm finds, format 5, clean
  run --separate-stderr dsm store show acme/ops --json
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(jq -r '.result.id // .id' <<< "$output")" = s000000001 ]
  run --separate-stderr dsm validate "$d"
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
}

@test "store create: --url and a repo name; -n writes nothing" {
  run --separate-stderr dsm store create acme/ops docs --url git@example.com:x/y.git -n
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [[ "$stderr$output" == *"wsm repo create acme/ops docs --url git@example.com:x/y.git --commit"* ]]
  [ ! -e "$HOME/spaces/ops/docs" ]
  [ ! -f "$STUB/wsm.calls" ] || ! grep -q 'create\|section' "$STUB/wsm.calls"
  run --separate-stderr dsm store create acme/ops docs --url git@example.com:x/y.git --license CC-BY-4.0
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  [ "$(git -C "$HOME/spaces/ops/docs" remote get-url origin)" = git@example.com:x/y.git ]
  [ "$(yq --front-matter=extract -r '.license' "$HOME/spaces/ops/docs/index.md")" = CC-BY-4.0 ]
  [ "$(yq -r '.dsm.stores.docs' "$HOME/src/ops/space.yml")" = docs ]
}

@test "store create: a repository the space has, no store yet, becomes one in place" {
  git init -q -b main "$HOME/spaces/ops/notes"
  git -C "$HOME/spaces/ops/notes" commit -q --allow-empty -m init
  wsm_repo acme/ops/notes "$HOME/spaces/ops/notes" acme/ops
  run --separate-stderr dsm store create acme/ops notes
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  ! grep -q '^repo create' "$STUB/wsm.calls"
  grep -qxF 'section set acme/ops dsm --value {"stores":{"docs":"notes"}} --commit' "$STUB/wsm.calls"
  [ -f "$HOME/spaces/ops/notes/store.yml" ]
  [ "$(git -C "$HOME/spaces/ops/notes" rev-list --count HEAD)" -eq 2 ]
}

@test "store create: refused: a store there, a space with a store, no remote, a directory no repo" {
  # a directory the space has not declared
  mkdir -p "$HOME/spaces/ops/store" && git init -q "$HOME/spaces/ops/store"
  run --separate-stderr dsm store create acme/ops
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"no repository of acme/ops"* ]]
  rm -rf "$HOME/spaces/ops/store"
  # a space already with a store
  yq -i '.dsm = {"stores": {"docs": "docs"}}' "$HOME/src/ops/space.yml"
  run --separate-stderr dsm store create acme/ops
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"has a document store already: docs"* ]]
  yq -i 'del(.dsm)' "$HOME/src/ops/space.yml"
  # a source with no remote: --url wanted
  git -C "$HOME/src/ops" remote remove origin
  run --separate-stderr dsm store create acme/ops
  [ "$status" -eq 2 ] || { echo "$stderr"; false; }
  [[ "$stderr" == *"give --url"* ]]
  # records is a store's records' directory
  run --separate-stderr dsm store create acme/ops records --url x:y/z
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"records is the name of a store's records' directory"* ]]
  # wsm fails: nothing of the store written
  touch "$STUB/repo-create-fails"
  run --separate-stderr dsm store create acme/ops --url git@example.com:x/y.git
  [ "$status" -ne 0 ]
  [ ! -e "$HOME/spaces/ops/store" ]
  ! grep -q '^section set' "$STUB/wsm.calls"
}

@test "store create: the remote's name from the source's origin" {
  source "$PKG/home/.local/lib/anfs/tools/dsm/create.sh"
  _sc_url git@github.com:acme/ops.git abc && [ "$REPLY" = git@github.com:acme/store-abc.git ]
  _sc_url https://github.com/acme/ops abc && [ "$REPLY" = https://github.com/acme/store-abc.git ]
  _sc_url ssh://git@host:22/acme/ops.git abc && [ "$REPLY" = ssh://git@host:22/acme/store-abc.git ]
  ! _sc_url /some/path abc
  ! _sc_url "" abc
}

@test "store create --schemas: each added beside anfs/unit in the one commit; one no source has refused before anything is written" {
  run --separate-stderr dsm store create acme/ops --schemas anfs/report,anfs/adr,anfs/item
  [ "$status" -eq 0 ] || { echo "$stderr"; false; }
  d="$HOME/spaces/ops/store"
  [ "$(yq -o=json -I0 '.schemas | keys' "$d/store.yml")" = '["anfs/adr","anfs/report","anfs/unit"]' ]
  [ "$(git -C "$d" rev-list --count HEAD)" -eq 1 ]
  rm -rf "$d" "$STUB/wsm.calls"
  run --separate-stderr dsm store create acme/ops --schemas acme/nothing
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"acme/nothing"* ]]
  not grep -q "^repo create" "$STUB/wsm.calls"
}
