#!/usr/bin/env bats
# `anfs file show` and `anfs url` (anfs-sgokm; lib/anfs/tracked.sh): a source's and a space's
# repository's tracked files, read-only, and a local path's page in the ui, through the real anfs in
# a temp HOME (every XDG directory in it). The source acme/tools is a checkout with a tracked
# README, notes/a.md and a tracked secret or two, an untracked .env and an ignored file; wsm and dsm
# are fakes on ~/.local/bin (anfs runs them as installed tools), answering for one space's
# repository and one docs store.
# Run: bats packages/core/tests/file.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd), nor a harness's

bats_require_minimum_version 1.5.0

load not
load orgs
load kinds

setup() {
  local packages="$BATS_TEST_DIRNAME/../.." tools="$BATS_TEST_TMPDIR/tools" t
  ANFS="$packages/../distro/bin/anfs"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  [ "$HOME" != /Users/robertroach ] || exit 1
  SOURCES="$HOME/.local/share/anfs/sources"
  mkdir -p "$HOME/.local/lib" "$HOME/.local/bin" "$HOME/.config/anfs" "$tools" "$SOURCES"
  export ANFS_LIB="$(cd "$(cd "$packages/../distro/lib/anfs" && pwd)" && pwd)"
  for t in bash git yq jq base64; do ln -s "$(command -v "$t")" "$tools/$t"; done
  export PATH="$tools:/usr/bin:/bin:/usr/sbin:/sbin"
  unset ANFS_JSON COLUMNS ANFS_EVENT_LOG ANFS_FILE_MAX
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_CONFIG_HOME="$XDG_CONFIG_HOME/anfs" ANFS_DATA_HOME="$XDG_DATA_HOME/anfs"
  export ANFS_CACHE_HOME="$XDG_CACHE_HOME/anfs" ANFS_STATE_HOME="$XDG_STATE_HOME/anfs" _ANFS_SOURCES_DIR="$SOURCES"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off _ANFS_TABLE=tsv GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ORGS_REMOTES="$T/remotes" _ANFS_MACHINE_DEFAULT=
  orgs_github
  seed_kinds wsm
  # acme/tools: tracked README, notes/a.md, local.env (a secret's name) and keyring.txt's key; then an
  # untracked .env and an ignored build.log beside them
  src acme/tools
  REPO=$(printf 'notes/a.md\t# A\\n\\nline 2\n.gitignore\tbuild.log\nlocal.env\tTOKEN=x\nnotes/pem.txt\t-----BEGIN OPENSSH PRIVATE KEY-----\\nabc\n' |
    checkout acme/tools)
  echo 'SECRET=1' > "$REPO/.env"
  echo 'log' > "$REPO/build.log"
  # the fakes: wsm knows one repository, acme/dev/app (this clone); dsm one docs store, acme/dev/docs
  DOCS="$T/spaces/acme/dev/docs" APP="$T/spaces/acme/dev/app"
  mkdir -p "$DOCS/items" "$T/spaces/acme/dev"
  echo '# x' > "$DOCS/items/acme-x1-a.md"
  ln -s "$REPO" "$APP"
  cat > "$HOME/.local/bin/wsm" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$T/wsm.calls"
[[ "\$1 \$2" == "repo list" ]] || exit 64
printf '[{"repository":"acme/dev/app","space":"acme/dev","name":"app","dir":"$APP"},{"repository":"acme/dev/docs","space":"acme/dev","name":"docs","dir":"$DOCS"},{"repository":"acme/dev/gone","space":"acme/dev","name":"gone","dir":null}]\n'
EOF
  cat > "$HOME/.local/bin/dsm" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
  "config list") printf '[{"name":"ANFS_DSM_UI_URL","value":"%s"}]\n' "\${FAKE_UI_URL-https://h.example.ts.net}" ;;
  "store list") printf '[{"store":"acme","space":"acme/dev","source":"$DOCS"}]\n' ;;
  "show --source")
    [[ "\$3" == "$DOCS" && "\$4" == items/acme-x1-a.md ]] || exit 1
    echo "https://h.example.ts.net/acme/dev/items/acme-x1" ;;
  *) exit 64 ;;
esac
EOF
  chmod +x "$HOME/.local/bin/wsm" "$HOME/.local/bin/dsm"
}

show() { "$ANFS" file show "$@" </dev/null; }
content() { jq -r .content | base64 -d; }

@test "a source's tracked file: its bytes in --json's content, its type and lines" {
  run -0 show --source acme/tools notes/a.md --json
  [ "$(jq -r '[.path, .repository, .kind, .type, .lines, .binary, .refused] | @tsv' <<< "$output")" = \
    "$(printf 'notes/a.md\tacme/tools\tfile\ttext/plain\t3\tfalse\tfalse')" ]
  [ "$(content <<< "$output")" = "$(printf '# A\n\nline 2')" ]
}

@test "a directory lists only its tracked entries: never the untracked .env or the ignored file" {
  run -0 show --source acme/tools --json
  [ "$(jq -r '[.entries[] | .name + ":" + .kind + ":" + (.secret | tostring)] | join(" ")' <<< "$output")" = \
    "notes:dir:false .gitignore:file:false README:file:false local.env:file:true" ]
  run -0 show --source acme/tools
  [[ "$output" == *"Name: ."* && "$output" == *"  - notes  (dir)"* ]]
  [[ "$output" == *"  - local.env  (secret: not shown)"* ]]
  [[ "$output" != *build.log* && "$output" != *$'\n  - .env'* ]]
}

@test "an untracked .env and an ignored file are not there: 66, as a missing one is" {
  run -66 show --source acme/tools .env --json
  [[ "$output" == *"no tracked file or directory '.env'"* && "$output" != *SECRET* ]]
  run -66 show --source acme/tools build.log
  run -66 show --source acme/tools nope.md
}

@test "a tracked file whose name or content is a secret's is refused with a note, its bytes never read out" {
  run -0 show --source acme/tools local.env --json
  [ "$(jq -r '[.refused, .content] | @tsv' <<< "$output")" = "$(printf 'true\t')" ]
  [[ "$(jq -r .note <<< "$output")" == *"name is a secret's"* && "$output" != *TOKEN* ]]
  run -0 show --source acme/tools notes/pem.txt --json
  [ "$(jq -r .refused <<< "$output")" = true ]
  [[ "$(jq -r .note <<< "$output")" == *"private key"* && "$output" != *abc* && "$output" != *BEGIN* ]]
}

@test "a path out of the clone, through a link, or into .git is refused" {
  run -64 show --source acme/tools ../tools/README
  run -64 show --source acme/tools /etc/passwd
  run -64 show --source acme/tools .git/config
  # a tracked link out of the clone: named, never followed
  ln -s /etc/hosts "$REPO/hosts"
  _orgs_git -C "$REPO" add hosts
  _orgs_git -C "$REPO" commit -qm link
  run -0 show --source acme/tools hosts --json
  [ "$(jq -r '[.kind, .refused, .content] | @tsv' <<< "$output")" = "$(printf 'link\ttrue\t')" ]
  run -0 show --source acme/tools --json
  [[ "$(jq -r '.entries[] | select(.name == "hosts") | .kind' <<< "$output")" == link ]]
  # a tracked directory the working tree has swapped for a link out: not followed
  mv "$REPO/notes" "$T/notes-moved"
  ln -s "$T/notes-moved" "$REPO/notes"
  run -0 show --source acme/tools notes/a.md --json
  [ "$(jq -r '[.kind, .refused, .content] | @tsv' <<< "$output")" = "$(printf 'link\ttrue\t')" ]
}

@test "a file over ANFS_FILE_MAX is refused with a note" {
  ANFS_FILE_MAX=4 run -0 show --source acme/tools notes/a.md --json
  [ "$(jq -r .refused <<< "$output")" = true ]
  [[ "$(jq -r .note <<< "$output")" == *"over ANFS_FILE_MAX (4)"* ]]
}

@test "a space's repository by its id (wsm repo list's): the same reads, refusals alike" {
  run -0 show --repo acme/dev/app notes/a.md --json
  [ "$(jq -r '[.repository, .refused] | @tsv' <<< "$output")" = "$(printf 'acme/dev/app\tfalse')" ]
  run -66 show --repo acme/dev/app .env
  run -69 show --repo acme/dev/gone README
  run -69 show --repo acme/dev/nope README
  run -64 show --repo acme/dev/app --source acme/tools README
  run -64 show README
}

@test "a source not here is 69" {
  run -69 show --source acme/nope README
}

@test "anfs url: a source's file, a space's repository's, a docs store's record at dsm's page" {
  run -0 "$ANFS" url "$REPO/notes/a.md" </dev/null
  [ "$output" = "https://h.example.ts.net/acme/sources/tools/notes/a.md" ]
  run -0 "$ANFS" url show "$REPO" </dev/null
  [ "$output" = "https://h.example.ts.net/acme/sources/tools" ]
  # through the space's link to the clone: the space's repository's page
  run -0 "$ANFS" url "$APP/notes/a.md" </dev/null
  [ "$output" = "https://h.example.ts.net/acme/dev/repos/app/notes/a.md" ]
  run -0 "$ANFS" url "$DOCS/items/acme-x1-a.md" </dev/null
  [ "$output" = "https://h.example.ts.net/acme/dev/items/acme-x1" ]
  # a name a URL must encode
  mkdir -p "$REPO/a b"; touch "$REPO/a b/c#d.md"
  run -0 "$ANFS" url "$REPO/a b/c#d.md" </dev/null
  [ "$output" = "https://h.example.ts.net/acme/sources/tools/a%20b/c%23d.md" ]
}

@test "anfs url: 69 outside every clone, or with no ui address; 66 for no such path" {
  run -69 "$ANFS" url "$T" </dev/null
  [[ "$output" == *"in no space's repository or source"* ]]
  FAKE_UI_URL= run -69 "$ANFS" url "$REPO/README" </dev/null
  [[ "$output" == *"ANFS_DSM_UI_URL is empty"* ]]
  run -66 "$ANFS" url "$T/nope" </dev/null
}
