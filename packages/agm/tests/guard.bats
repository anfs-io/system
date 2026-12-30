#!/usr/bin/env bats
# agm's guard and skips (anfs-1cmao): agm guard check|list|show, agm skip, and agm validate
# installed's guard rows, run as a person and an adapter run them, in a temp HOME with every XDG directory inside it.
# wsm is a stub printing the spaces and repositories a test wrote (fx/ls.json, fx/repos.json);
# the repositories are real git repos in the temp dir. Nothing of this machine's is read.
#   bats packages/agm/tests/guard.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AGM_AGENT_DIR

bats_require_minimum_version 1.5.0

setup() {
  REPO="$(cd -P "$BATS_TEST_DIRNAME/../../.." && pwd -P)"
  PKG="$REPO/packages/agm"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!ANFS_AGM_@}" "${!ANFS_ANFSD_@}" NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR ANFS_SCOPE
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$REPO/distro/lib/anfs" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80 _ANFS_TABLE=tsv FX="$T/fx"
  export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
  printf '[user]\n  name = t\n  email = t@t\n[init]\n  defaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
  mkdir -p "$HOME/.local/bin" "$HOME/.local/lib" "$HOME/.config/anfs/tools/agm" "$FX" "$T/bin" "$HOME/spaces"
  ln -s "$PKG/home/.local/bin/agm" "$HOME/.local/bin/agm"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  ln -s "$PKG/home/.local/lib/anfs/tools/agm" "$HOME/.local/lib/anfs/tools/agm"
  ln -s "$PKG/home/.config/anfs/tools/agm/agm.env" "$HOME/.config/anfs/tools/agm/agm.env"
  cat > "$T/bin/wsm" <<STUB
#!/usr/bin/env bash
# a test makes wsm fail (fx/fail: ls, fx/fail-repos: repo ls) or see nothing (fx/empty)
case "\$*" in
  "ls --space all --json --columns space,id,dir,file,parent,sections,sources") [[ ! -f "$FX/fail" ]] || { echo 'wsm: broken' >&2; exit 1; }
    [[ ! -f "$FX/empty" ]] || { echo '[]'; exit 0; }
    "$BATS_TEST_DIRNAME/ls-sections" "$FX/ls.json" ;;
  "repo ls --space all --json") [[ ! -f "$FX/fail-repos" ]] || { echo 'wsm: broken' >&2; exit 1; }
    [[ ! -f "$FX/empty" ]] || { echo '[]'; exit 0; }
    cat "$FX/repos.json" 2>/dev/null || echo '[]' ;;
  *) echo '[]' ;;
esac
STUB
  chmod +x "$T/bin/wsm"
  # nothing of this machine's: bash and yq linked in beside the stubs, then the system's directories
  ln -s "$(command -v bash)" "$T/bin/bash"; ln -s "$(command -v yq)" "$T/bin/yq"
  export PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  S="$HOME/spaces"
}

agm() { run --separate-stderr "$HOME/.local/bin/agm" "$@" </dev/null; }
jr() { yq -p json -r "$2" <<< "$1"; }

# A git repo at <dir> on main with one commit
repo() { mkdir -p "$1" && git -C "$1" init -q && git -C "$1" commit -q --allow-empty -m one; }

# space <name> <space.yml text>: an installed space at ~/spaces/<name> (its space.yml there)
space() {
  mkdir -p "$S/$1"
  printf '%b' "${2:-}" > "$S/$1/space.yml"
  printf '%s\t%s\t%s\n' "$1" "$S/$1" "$S/$1/space.yml" >> "$FX/spaces.tsv"
}
# A space not installed here: only its space.yml (a source's)
away() {
  mkdir -p "$T/src/$1"
  printf '%b' "${2:-}" > "$T/src/$1/space.yml"
  printf '%s\t-\t%s\n' "$1" "$T/src/$1/space.yml" >> "$FX/spaces.tsv"
}
# repository <space> <name> [<dir>]: a repo of the space, cloned at <dir> (default the space's
# <name>); "-": not cloned here
repository() {
  local d="${3:-$S/$1/$2}"
  [[ "$d" == - || -d "$d" ]] || repo "$d"
  printf '%s\t%s\t%s\t%s\n' "$1/$2" "$1" "$2" "$d" >> "$FX/repos.tsv"
}
# linked <space> <path> <source> <dir>: a source the space works on (a source: entry), its clone at
# <dir>: wsm ls --json's sources, never repo ls's rows
linked() {
  printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$FX/sources.tsv"
}
# The stub's JSON from the lines written
fixtures() {
  yq -n -o json -I0 '[]' > "$FX/ls.json"
  [[ ! -f "$FX/spaces.tsv" ]] || while IFS=$'\t' read -r s d f; do
    S_="$s" D_="$d" F_="$f" yq -i -p json -o json -I0 '. += [{"space": strenv(S_), "dir": (strenv(D_) | select(. != "-") // null), "file": strenv(F_), "sources": {}}]' "$FX/ls.json"
  done < "$FX/spaces.tsv"
  [[ ! -f "$FX/sources.tsv" ]] || while IFS=$'\t' read -r s p src d; do
    S_="$s" P_="$p" R_="$src" D_="$d" yq -i -p json -o json -I0 '(.[] | select(.space == strenv(S_)) | .sources[strenv(P_)]) = {"source": strenv(R_), "name": strenv(P_), "dir": strenv(D_), "status": "ok"}' "$FX/ls.json"
  done < "$FX/sources.tsv"
  yq -n -o json -I0 '[]' > "$FX/repos.json"
  [[ ! -f "$FX/repos.tsv" ]] || while IFS=$'\t' read -r id s n d; do
    I_="$id" S_="$s" N_="$n" D_="$d" yq -i -p json -o json -I0 '. += [{"repository": strenv(I_), "space": strenv(S_), "name": strenv(N_), "dir": (strenv(D_) | select(. != "-") // null)}]' "$FX/repos.json"
  done < "$FX/repos.tsv"
}

# The organisation acme: its root guarded (block), its docs store left out, a subspace
acme() {
  space acme 'dsm: {stores: {docs: docs}}\nagm: {hooks: {before-edit: {guard: {level: block, except: [spec]}}}}\n'
  repository acme docs
  repository acme app
  repository acme spec
  space acme/web ''
  repository acme/web site
  fixtures
}

@test "block: a change on a governed repo's default branch, exit 1; --json says why" {
  acme
  agm guard check "$S/acme/app/README.md"
  [ "$status" -eq 1 ]
  [[ "$output" == "block: $S/acme/app/README.md: on the default branch (main) of acme/app, which the space acme's guard covers: work on a branch" ]]
  agm --json guard check "$S/acme/app/README.md"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" '[.space, .repo, .branch, .default, .level, .verdict, (.skip | tostring)] | join(" ")')" = "acme acme/app main main block block null" ]
  # the adapters' form: the flag after the command, the path after --
  agm guard check --json -- "$S/acme/app/new/file.rb"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" .verdict)" = block ]
}

@test "allowed: on a branch, a detached HEAD, a worktree of the clone on its own branch" {
  acme
  git -C "$S/acme/app" switch -q -c work
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 0 ]
  [[ "$output" == "allowed: "*"on branch work, not the default branch (main)" ]]
  git -C "$S/acme/app" switch -q --detach
  agm guard check "$S/acme/app/x"
  [[ "$output" == *"a detached HEAD"* ]]
  git -C "$S/acme/app" switch -q main
  git -C "$S/acme/app" worktree add -q -b job "$T/work/job"
  agm --json guard check "$T/work/job/x"
  [ "$status" -eq 0 ]
  [ "$(jr "$output" '[.space, .verdict] | join(" ")')" = "acme allowed" ]
}

@test "not governed: the docs store, except, outside every repo, a space no layer guards" {
  acme
  space other ''
  repository other code
  fixtures
  for p in "$S/acme/docs/x" "$S/acme/spec/x" "$T/x" "$S/other/code/x"; do
    agm --json guard check "$p"
    [ "$status" -eq 0 ]
    [ "$(jr "$output" .verdict)" = "not governed" ] || { echo "$p: $output"; return 1; }
  done
  agm guard check "$S/other/code/x"
  [ -z "$output" ]
}

@test "the guard and the stores it leaves out are wsm ls --json's sections, never read from a space.yml" {
  space acme ''
  repository acme docs
  repository acme app
  fixtures
  # the file says nothing; wsm says the guard and the docs store
  yq -i -p json -o json -I0 '(.[] | select(.space == "acme")).sections = {"dsm": {"stores": {"docs": "docs"}}, "agm": {"hooks": {"before-edit": {"guard": "block"}}}}' "$FX/ls.json"
  agm --json guard check "$S/acme/app/x"
  [ "$status" -eq 1 ] && [ "$(jr "$output" '[.space, .level] | join(" ")')" = "acme block" ] || { echo "$output $stderr"; return 1; }
  agm --json guard check "$S/acme/docs/x"
  [ "$(jr "$output" .verdict)" = "not governed" ]
}

@test "the cascade: a subspace inherits its organisation's level; it may tighten it, and its own except wins" {
  acme
  agm --json guard check "$S/acme/web/site/x"
  [ "$(jr "$output" '[.space, .level, .verdict] | join(" ")')" = "acme/web block block" ]
  # tightened: a root at warn, the subspace at block
  printf 'dsm: {stores: {docs: docs}}\nagm: {hooks: {before-edit: {guard: {level: warn, except: [spec]}}}}\n' > "$S/acme/space.yml"
  printf 'agm: {hooks: {before-edit: {guard: {level: block}}}}\n' > "$S/acme/web/space.yml"
  agm --json guard check "$S/acme/web/site/x"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" '[.level, .verdict] | join(" ")')" = "block block" ]
  agm guard show acme/web
  [[ "$output" == *"Level: block"*"From: acme/web"* ]]
  agm --json guard check "$S/acme/app/x"
  [ "$(jr "$output" .verdict)" = warn ]
}

@test "a policy tightens only: a subspace's guard: off (or warn, or before-edit: off) under a root's block still blocks, and is said" {
  acme
  local f
  for f in '{guard: off}' '{guard: {level: warn}}' 'off'; do
    sleep 1
    printf 'agm: {hooks: {before-edit: %s}}\n' "$f" > "$S/acme/web/space.yml"
    agm --json guard check "$S/acme/web/site/x"
    [ "$status" -eq 1 ] || { echo "$f: $output"; return 1; }
    [ "$(jr "$output" '[.level, .verdict] | join(" ")')" = "block block" ]
  done
  agm --json guard show acme/web
  [ "$(jr "$output" '[.level, .from] | join(" ")')" = "block acme" ]
  [ "$(jr "$output" '.loosened[0]')" = "acme/web states off, looser than acme's block: not applied, block stands (a policy is tightened only)" ]
  agm guard show acme/web
  [[ "$output" == *"acme/web states off, looser than acme's block: not applied"* ]]
  # a space below the one that tried: the root's block, the try said there too
  space acme/web/deep ''
  repository acme/web/deep lib
  fixtures
  agm --json guard check "$S/acme/web/deep/lib/x"
  [ "$(jr "$output" '[.level, .verdict] | join(" ")')" = "block block" ]
  # the machine's defaults bind no space: a space may loosen them
  sleep 1
  printf 'before-edit: {guard: block}\n' > "$HOME/.config/anfs/tools/agm/hooks.yml"
  space other 'agm: {hooks: {before-edit: {guard: warn}}}\n'
  repository other code
  fixtures
  agm --json guard check "$S/other/code/x"
  [ "$(jr "$output" '[.level, .verdict] | join(" ")')" = "warn warn" ]
  # the machine's overrides are the person's escape, said as such
  ANFS_AGM_GUARD_LEVEL=off agm --json guard show acme/web
  [ "$(jr "$output" '[.level, .from] | join(" ")')" = "off ANFS_AGM_GUARD_LEVEL" ]
  [[ "$(jr "$output" .override)" == "ANFS_AGM_GUARD_LEVEL: this machine's override, the person's escape"* ]]
  printf 'before-edit: {guard: off}\n' > "$HOME/.config/anfs/tools/agm/hooks.override.yml"
  agm --json guard check "$S/acme/web/site/x"
  [ "$(jr "$output" '[.level, .verdict] | join(" ")')" = "off allowed" ]
}

@test "delegate: a subspace's own except of its own repository allows; a parent naming it is wrong, left out and said" {
  acme
  # the subspace states its own: its repository is left out, the root's level inherited
  printf 'agm: {hooks: {before-edit: {guard: {except: [site]}}}}\n' > "$S/acme/web/space.yml"
  agm --json guard check "$S/acme/web/site/x"
  [ "$status" -eq 0 ]
  [ "$(jr "$output" .verdict)" = "not governed" ]
  agm --json guard show acme/web
  [ "$(jr "$output" '[.level, .from, (.errors | length)] | join(" ")')" = "block acme 0" ]
  # the root names the subspace's repository by its id: left out, the rest of its guard kept,
  # the subspace's repository guarded by its own cascade; said on the root, naming the subspace
  sleep 1
  printf 'dsm: {stores: {docs: docs}}\nagm: {hooks: {before-edit: {guard: {level: block, except: [spec, acme/web/site]}}}}\n' > "$S/acme/space.yml"
  printf '\n' > "$S/acme/web/space.yml"
  agm --json guard check "$S/acme/web/site/x"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" .verdict)" = block ]
  agm --json guard check "$S/acme/spec/x"
  [ "$(jr "$output" .verdict)" = "not governed" ]
  agm --json guard check "$S/acme/app/x"
  [ "$(jr "$output" .verdict)" = block ]
  agm --json guard show acme
  [ "$(jr "$output" '.errors[0]')" = "agm.hooks.before-edit.guard.except: acme/web/site is the child space acme/web's repository, not acme's: a space names only its own repositories (a bare name) and acme/web governs its own; it goes in acme/web's space.yml (left out; the rest of the guard stands)" ]
  [ "$(jr "$output" '.unresolved | length')" = 0 ]
  agm guard ls --columns=space,errors
  [[ "$output" == *$'acme\tagm.hooks.before-edit.guard.except: acme/web/site is the child space'*"acme/web's space.yml"* ]] || { echo "$output"; return 1; }
}

@test "the organisation's root need not be installed: its space.yml is a layer" {
  away acme 'agm: {hooks: {before-edit: {guard: {level: block}}}}\n'
  space acme/web ''
  repository acme/web site
  fixtures
  agm --json guard check "$S/acme/web/site/x"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" '[.space, .verdict] | join(" ")')" = "acme/web block" ]
}

@test "a source linked into the space (wsm ls --json's sources, not repo ls): guarded from its link and its own path" {
  repo "$T/sources/kit"
  space acme 'agm: {hooks: {before-edit: {guard: {level: block, except: [kit2]}}}}\n'
  ln -s "$T/sources/kit" "$S/acme/kit"
  linked acme kit acme/kit "$T/sources/kit"
  fixtures
  agm --json guard check "$S/acme/kit/x"
  [ "$status" -eq 1 ]
  [ "$(jr "$output" '[.space, .repo] | join(" ")')" = "acme acme/kit" ]
  agm guard check "$T/sources/kit/x"
  [ "$status" -eq 1 ]
  agm --json guard show acme
  [ "$(jr "$output" '[.repos[], "|", .unresolved[]] | join(" ")')" = "acme/kit | acme/kit2" ]
  # an except may name it, as any repository of the space
  sleep 1; printf 'agm: {hooks: {before-edit: {guard: {level: block, except: [kit]}}}}\n' > "$S/acme/space.yml"
  agm guard check "$T/sources/kit/x"
  [ "$status" -eq 0 ]
  agm --json guard show acme
  [ "$(jr "$output" '.unresolved | length')" = 0 ]
  sleep 1; printf 'agm: {hooks: {before-edit: {guard: {level: block}}}}\n' > "$S/acme/space.yml"
  # not linked into the space (yet): its clone is guarded still
  repo "$T/sources/tool"
  linked acme tool acme/tool "$T/sources/tool"
  fixtures
  sleep 1; printf 'agm: {hooks: {before-edit: {guard: {level: block}}}}\nrepositories: [{source: acme/tool}]\n' > "$S/acme/space.yml"
  agm guard check "$T/sources/tool/x"
  [ "$status" -eq 1 ]
}

@test "level off, and ANFS_AGM_GUARD_LEVEL: a bare level for every governed space, <space>=<level> for one" {
  acme
  space other ''
  repository other code
  fixtures
  ANFS_AGM_GUARD_LEVEL=warn agm --json guard check "$S/acme/app/x"
  [ "$(jr "$output" .verdict)" = warn ]
  # a bare level governs nothing new
  ANFS_AGM_GUARD_LEVEL=warn agm --json guard check "$S/other/code/x"
  [ "$(jr "$output" .verdict)" = "not governed" ]
  ANFS_AGM_GUARD_LEVEL='acme/web=off, other=block' agm --json guard check "$S/other/code/x"
  [ "$(jr "$output" .verdict)" = block ]
  ANFS_AGM_GUARD_LEVEL='acme/web=off' agm --json guard check "$S/acme/web/site/x"
  [ "$(jr "$output" '[.level, .verdict] | join(" ")')" = "off allowed" ]
  [[ "$(jr "$output" .reason)" == *"guard is off here"* ]]
  printf 'agm config: the machine file\nANFS_AGM_GUARD_LEVEL=off\n' > "$HOME/.config/anfs/tools/agm/agm.local.env"
  agm --json guard check "$S/acme/app/x"
  [ "$(jr "$output" .verdict)" = allowed ]
}

@test "a guard: that is wrong is skipped there, and said: guard show, agm installation validate" {
  space acme 'agm: {hooks: {before-edit: {guard: {level: loud, except: [nope]}}}}\n'
  repository acme app
  fixtures
  agm --json guard check "$S/acme/app/x"
  [ "$status" -eq 0 ]
  agm guard show acme
  [[ "$output" == *"guard.level: loud is not block, warn or off"* ]]
  [[ "$output" == *"acme/nope"* ]]
}

@test "found again when a space.yml changes; fast when nothing did" {
  acme
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  [ -f "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv" ]
  sleep 1
  printf 'dsm: {stores: {docs: docs}}\nagm: {hooks: {before-edit: {guard: {level: off}}}}\n' > "$S/acme/space.yml"
  agm --json guard check "$S/acme/app/x"
  [ "$(jr "$output" .verdict)" = allowed ]
  # cached: a few git and file reads (generous: a loaded machine, anfs-gc63c)
  local t0 t1
  t0=$EPOCHREALTIME
  "$HOME/.local/bin/agm" guard check "$S/acme/app/x" </dev/null >/dev/null
  t1=$EPOCHREALTIME
  awk -v a="$t0" -v b="$t1" 'BEGIN { exit !((b - a) < 0.5) }'
}

@test "git working in a repository keeps the cache; a clone that goes is found again (anfs-jk1v0)" {
  acme
  agm guard check "$S/acme/app/x"
  [ -f "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv" ]
  grep -qx "#x $S/acme/app/.git" "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv"
  sleep 1
  # a commit touches the repository's .git: the cache stays (not written again: the same file)
  local before
  before=$(ls -i "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv")
  git -C "$S/acme/app" commit -q --allow-empty -m two
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  [ "$(ls -i "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv")" = "$before" ]
  # the clone gone: found again
  rm -rf "$S/acme/app/.git"
  agm guard ls
  [[ "$output" != *"acme/app"* ]]
  [ "$(ls -i "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv")" != "$before" ]
}

# A watched path changed, so the next check finds the spaces again (the cache is stale)
stale() { sleep 1; touch "$S/acme/space.yml"; }
cache() { printf '%s' "$XDG_CACHE_HOME/anfs/tools/agm/guard.tsv"; }

@test "a failed or empty discovery is never cached: the last good cache stands, said stale (anfs-h054w)" {
  acme
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  grep -q "^#s acme"$'\x1f' "$(cache)"
  local f
  for f in fail empty fail-repos; do
    stale
    touch "$FX/$f"
    agm guard check "$S/acme/app/x"
    [ "$status" -eq 1 ] || { echo "$f: $output"; return 1; }
    [[ "$output" == "block: $S/acme/app/x: on the default branch (main) of acme/app"* ]]
    # the last good cache kept, not written over
    grep -q "^#s acme"$'\x1f' "$(cache)" || { echo "$f"; cat "$(cache)"; return 1; }
    grep -q $'\x1f'"acme/app"$'\x1f' "$(cache)"
    agm guard ls
    [ "$status" -eq 0 ]
    [[ "$output" == *$'acme\tblock\tacme\tacme/app'* ]]
    [[ "$stderr" == *"stale"*"the last good discovery"* ]] || { echo "$f: $stderr"; return 1; }
    agm guard show acme
    [[ "$stderr" == *"stale"* ]]
    rm -f "$FX/$f"
  done
  # wsm back: found again and cached, nothing said
  agm guard ls
  [ "$status" -eq 0 ]
  [ -z "$stderr" ] || { echo "$stderr"; return 1; }
  grep -q "^#s acme/web"$'\x1f' "$(cache)"
}

@test "a failed discovery and no cache: a default branch is refused in one line, a branch allowed (anfs-h054w)" {
  acme
  touch "$FX/fail"
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 1 ] || { printf "<%s>\n" "${lines[@]}"; echo "err: $stderr"; return 1; }
  [[ "$output" == "block: $S/acme/app/x: on the default branch (main), and the guard cannot tell which repositories it covers"* ]] || { echo "$output"; return 1; }
  # any repository's default branch: which are covered is not known
  repo "$T/other"
  agm guard check "$T/other/x"
  [ "$status" -eq 1 ]
  agm hook run before-edit -- "$T/other/x"
  [ "$status" -eq 1 ]
  [[ "$output" == "agm guard: this change is blocked: "* ]]
  # the machine's override still the person's escape
  ANFS_AGM_GUARD_LEVEL=off agm guard check "$T/other/x"
  [ "$status" -eq 0 ]
  [[ "$output" == "allowed: "*"ANFS_AGM_GUARD_LEVEL turns it off here" ]] || { echo "$output"; return 1; }
  git -C "$S/acme/app" switch -q -c work
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 0 ]
  agm guard check "$T/x"
  [ "$status" -eq 0 ]
  [ ! -f "$(cache)" ]
  agm guard ls
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not find the spaces"* ]] || { echo "$stderr"; return 1; }
}

@test "an empty discovery and no cache: nothing to guard when no space is on disk, refused when one is (anfs-h054w)" {
  acme
  touch "$FX/empty"
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 0 ]
  [ ! -f "$(cache)" ]
  agm guard ls
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # an organisation's space there, and wsm sees none: not believed
  mkdir -p "$XDG_DATA_HOME/anfs/organizations/acme/spaces/web"
  touch "$XDG_DATA_HOME/anfs/organizations/acme/spaces/web/space.yml"
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  [[ "$output" == *"the guard cannot tell which repositories it covers"*"wsm ls lists no installed space"* ]] || { echo "$output"; return 1; }
  [ ! -f "$(cache)" ]
}

@test "guard list and show: each installed space, its level, its layer, the repos covered" {
  acme
  agm guard ls
  [ "$status" -eq 0 ]
  [[ "$output" == *$'acme\tblock\tacme\tacme/app'* ]]
  [[ "$output" == *$'acme/web\tblock\tacme\tacme/web/site'* ]]
  agm --json guard show acme/web
  [ "$(jr "$output" '[.space, .level, .from, .level_from, (.repos | join(","))] | join(" ")')" = "acme/web block acme space.yml acme/web/site" ]
  [ "$(jr "$output" '.layers[0].space + " " + .layers[0].guard')" = 'acme {"level":"block","except":["spec"]}' ]
  agm guard show nope
  [ "$status" -ne 0 ]
}

@test "skip: refused to an agent (ANFS_ACTOR) and without a terminal; its grant is terminal" {
  acme
  ANFS_ACTOR=h1 _ANFS_TEST_TERMINAL=1 agm skip --space acme "a release"
  [ "$status" -eq 77 ]
  [[ "$stderr" == *"not an agent's (h1)"* ]]
  ANFS_ACTOR=h2:s-1 _ANFS_TEST_TERMINAL=1 agm skip --space acme "a release"
  [ "$status" -eq 77 ]
  agm skip --space acme "a release"
  [ "$status" -eq 77 ]
  [ ! -f "$XDG_STATE_HOME/anfs/tools/agm/skips.jsonl" ]
  [ "$("$HOME/.local/bin/agm" __grant skip create x | tr '\0' ' ')" = "terminal skip create " ]
  [ "$("$HOME/.local/bin/agm" __grant skip remove | tr '\0' ' ')" = "terminal skip remove " ]
  [ "$("$HOME/.local/bin/agm" __grant guard check x | tr '\0' ' ')" = "read guard check " ]
}

@test "skip: lets the space and those inheriting its level through, until it ends or expires" {
  acme
  space acme/own 'agm: {hooks: {before-edit: {guard: {level: block}}}}\n'
  repository acme/own lib
  fixtures
  export _ANFS_TEST_TERMINAL=1 _AGM_NOW=2000000000
  agm skip --space acme --for 30m "the release tag"
  [ "$status" -eq 0 ]
  [[ "$output" == *"until 2033-05-18T03:63"* || "$output" == *"until 2033-05-18T04:03:20Z"* ]]
  agm --json guard check "$S/acme/app/x"
  [ "$status" -eq 0 ]
  [ "$(jr "$output" '[.verdict, .skip.space, .skip.reason] | join("|")')" = "allowed|acme|the release tag" ]
  agm --json guard check "$S/acme/web/site/x"
  [ "$(jr "$output" .verdict)" = allowed ]
  # a space that states its own level is not covered by its parent's skip
  agm --json guard check "$S/acme/own/lib/x"
  [ "$(jr "$output" .verdict)" = block ]
  agm skip ls
  [[ "$output" == *$'acme\tlive\t2033-05-18T04:03:20Z\tthe release tag'* ]]
  # expired
  _AGM_NOW=2000003600 agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  # ended
  agm skip remove --space acme
  [ "$status" -eq 0 ]
  agm guard check "$S/acme/app/x"
  [ "$status" -eq 1 ]
  agm skip remove --space acme
  [ "$status" -eq 1 ]
  agm skip ls
  [[ "$output" == *$'acme\tended'* ]]
}

@test "skip: a reason, a duration of at most 24h, a space with a guard" {
  acme
  space other ''
  fixtures
  export _ANFS_TEST_TERMINAL=1
  agm skip --space acme
  [ "$status" -eq 64 ]
  agm skip --space acme --for 25h why
  [ "$status" -eq 64 ]
  agm skip --space acme --for soon why
  [ "$status" -eq 64 ]
  agm skip --space other why
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"has no guard"* ]]
  # the space of the current directory
  cd "$S/acme/web/site"
  run --separate-stderr "$HOME/.local/bin/agm" skip "from here" </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"space acme/web's"* ]]
}

@test "agm installation validate: a row per governed space, and per harness whether its adapter enforces the guard" {
  acme
  space acme/bad 'agm: {hooks: {before-edit: {guard: [block]}}}\n'
  fixtures
  # a harness whose adapter enforces it, one whose adapter cannot (69), one with none
  mkdir -p "$HOME/.local/lib/agm.d/h1" "$HOME/.local/lib/agm.d/h2"
  printf '#!/usr/bin/env bash\ncase "$1 $2" in "guard check") echo "pre-edit hook in place"; exit 0 ;; "hooks check") echo ok; exit 0 ;; esac\nexit 69\n' > "$HOME/.local/lib/agm.d/h1/adapter"
  printf '#!/usr/bin/env bash\nexit 69\n' > "$HOME/.local/lib/agm.d/h2/adapter"
  chmod +x "$HOME/.local/lib/agm.d/h1/adapter" "$HOME/.local/lib/agm.d/h2/adapter"
  cat > "$T/bin/ppm" <<STUB
#!/usr/bin/env bash
case "\$*" in
  *"--meta harness"*) echo '[{"package":"t/h1","status":"installed","version":"1","value":"{\\"name\\":\\"h1\\",\\"command\\":\\"true\\"}"},{"package":"t/h2","status":"installed","version":"1","value":"{\\"name\\":\\"h2\\",\\"command\\":\\"true\\"}"},{"package":"t/h3","status":"installed","version":"1","value":"{\\"name\\":\\"h3\\",\\"command\\":\\"true\\"}"}]' ;;
  *) echo '[]' ;;
esac
STUB
  printf '#!/usr/bin/env bash\necho "[]"\n' > "$T/bin/psm"
  chmod +x "$T/bin/ppm" "$T/bin/psm"
  agm installation validate -a
  [[ "$output" == *$'*/acme\tguard\tok\tlevel block (acme)'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *$'*/acme/bad\tguard\tfail\tinvalid: agm.hooks.before-edit.guard: block, warn, off or {level, except}'* ]]
  space acme/sub 'agm: {hooks: {before-edit: {guard: {except: [acme/web/site]}}}}\n'
  fixtures
  agm installation validate -a
  [[ "$output" == *$'*/acme/sub\tguard\tfail\tinvalid: agm.hooks.before-edit.guard.except: acme/web/site is the space acme/web\'s repository, not acme/sub\'s'*"(left out; the rest of the guard stands)"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *$'h1/user\tguard\tok\tpre-edit hook in place'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *$'h2/user\tguard\tfail\tmissing'* ]]
  _ANFS_TABLE= agm --json installation validate
  [ "$(jr "$output" '.[] | select(.thing == "*/acme/sub" and .rule == "guard") | .fix')" = "agm guard show acme/sub" ] || { echo "$output"; return 1; }
}
