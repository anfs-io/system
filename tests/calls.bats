#!/usr/bin/env bats
# tests/calls.sh, the calls ratchet (core AGENTS.md, "A package calls what it declares";
# anfs-vkbjd): on a fake repo (a temp git repo) whose packages ship tools and libraries and declare
# depends:, then on this checkout with its .calls-allow. A temp HOME; reads nothing outside it but
# this checkout and the extensions checkout beside it, when there.
# Run: bats tests/calls.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CHECK="$CORE/tests/calls.sh"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state" \
    XDG_CONFIG_HOME="$T/config" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  mkdir -p "$HOME"
  R="$T/repo"
  # the fake repo's packages, and core's (its layer: everyone's); none from the sources
  export CALLS_DECLARED="$R"
  pkg zzlow common
  tool zzlow zzlow 'echo low'
  lib zzlow zzlow
  pkg zzhigh agents zzlow
  tool zzhigh zzhigh 'zzlow list --json | jq .'
  pkg zzother agents
  tool zzother zzother 'echo other'
  git -C "$R" init -q
  git -C "$R" add -A
}

# pkg <name> <layer> [dep...]: a package of the fake repo
pkg() {
  local d="$R/packages/$1" l="$2"
  shift 2
  mkdir -p "$d"
  { echo "version: 0.1.0"; echo "depends: [$(IFS=,; echo "$*")]"; printf 'meta: {layer: %s}\n' "$l"; } > "$d/package.yml"
}
# tool <package> <name> <line...>: an executable it ships
tool() {
  local f="$R/packages/$1/home/.local/bin/$2"
  shift 2
  mkdir -p "${f%/*}"
  printf '#!/usr/bin/env bash\n' > "$f"
  printf '%s\n' "$@" >> "$f"
  chmod +x "$f"
}
# lib <package> <name>: a library directory it ships
lib() {
  mkdir -p "$R/packages/$1/home/.local/lib/$2"
  printf 'zz_public() { :; }\n' > "$R/packages/$1/home/.local/lib/$2/$2.sh"
}
# add <package> <tool> <line...>: lines at the end of its tool
add() {
  local f="$R/packages/$1/home/.local/bin/$2"
  shift 2
  printf '%s\n' "$@" >> "$f"
  git -C "$R" add -A
}

@test "a clean repo passes: a declared call, its own tool, core's" {
  add zzhigh zzhigh 'zzhigh help' 'out=$(zzlow show x)' 'anfs tool validate'
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "an undeclared call fails, naming the line, the tool and its package; each way a command is written" {
  add zzother zzother 'zzlow list'
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzother:3: calls zzlow, zzlow's, which it does not declare in depends:"* ]]
  [[ "$output" == *"Declare the package in depends:"* && "$output" == *".calls-allow"* ]]
  # --print: one key a file, package and what
  run "$CHECK" --print "$R"
  [ "$status" -eq 0 ]
  [ "$output" = "packages/zzother/home/.local/bin/zzother:zzlow:call" ]
  # one hit a file and package: each form alone
  local form
  for form in 'x=$(zzlow show a)' 'if zzlow ok; then :; fi' 'cmd=(zzlow ls)' 'ZZ=1 zzlow run' \
    'command -v zzlow >/dev/null' '"$HOME/.local/bin/zzlow" get' 'anfs_tool_bin zzlow; b="$REPLY"' \
    'true && zzlow x | cat' 'y="$(cd /; zzlow z)"' 'timeout 5 zzlow w'; do
    tool zzother zzother "$form"
    git -C "$R" add -A
    run "$CHECK" "$R"
    [[ "$status" -eq 1 && "$output" == *"zzother:2: calls zzlow"* ]] || { echo "$form: $output"; false; }
  done
}

@test "never a hit: a comment, a message, help text, a heredoc, a multi-line string, a case arm, a word" {
  add zzother zzother '# zzlow list' 'echo "run zzlow list"' 'anfs_die "no zzlow: ppm install zzlow"' \
    'msg="see; zzlow ls"' 'cli_cmd x "A command
zzlow list, as it says
that" --example "zzlow x"' 'cat <<EOF' 'zzlow list' 'EOF' "awk '" '  zzlow ls' "'" \
    'case $t in' '  zzlow|zzhigh) : ;;' 'esac' 'local zzlow=1' 'x=--zzlow' 'echo done # zzlow ls'
  run "$CHECK" "$R"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # what comes after them is read again
  add zzother zzother 'zzlow after'
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzother:$(wc -l < "$R/packages/zzother/home/.local/bin/zzother" | tr -d ' '): calls zzlow"* ]]
}

@test "another package's library fails, declared or not; its own and core's do not" {
  add zzhigh zzhigh 'source "$(anfs_lib_dir anfs)/paths.sh"' 'source "$(anfs_lib_dir zzhigh)/x.sh"'
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  add zzhigh zzhigh 'source "$(anfs_lib_dir zzlow)/zzlow.sh"'
  add zzother zzother '[[ -f "$HOME/.local/lib/zzlow/zzlow.sh" ]]'
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzhigh:5: loads zzlow, zzlow's library"* ]]
  [[ "$output" == *"zzother:3: loads zzlow, zzlow's library"* ]]
}

@test "the allowlist: a listed hit passes; a paid one is reported, not failed; one with no item fails" {
  add zzother zzother 'zzlow list'
  printf 'packages/zzother/home/.local/bin/zzother:zzlow:call anfs-zz001 # a known debt\n' > "$R/.calls-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  printf 'packages/zzother/home/.local/bin/zzother:zzlow:call anfs-zz001\npackages/zzhigh/home/.local/bin/zzhigh:zzlow:library anfs-zz001\n' > "$R/.calls-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no longer match"*"zzhigh:zzlow:library"* ]]
  printf 'packages/zzother/home/.local/bin/zzother:zzlow:call\n' > "$R/.calls-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"name no item"* ]]
  # an item's id as dsm gives it now, no prefix (ids carry no meaning); a word is no id
  printf 'packages/zzother/home/.local/bin/zzother:zzlow:call 1z8u88k7lm\n' > "$R/.calls-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  printf 'packages/zzother/home/.local/bin/zzother:zzlow:call because\n' > "$R/.calls-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"name no item"* ]]
}

@test "scoped to paths (the hook's staged files): only those files, and a staged package.yml's package" {
  add zzother zzother 'zzlow list'
  run "$CHECK" --cached "$R" -- ':(literal)packages/zzhigh/home/.local/bin/zzhigh'
  [ "$status" -eq 0 ]
  run "$CHECK" --cached "$R" -- ':(literal)packages/zzother/home/.local/bin/zzother'
  [ "$status" -eq 1 ]
  # a depends: dropped is checked when only its package.yml is staged
  pkg zzhigh agents
  git -C "$R" add -A
  run "$CHECK" --cached "$R" -- ':(literal)packages/zzhigh/package.yml'
  [ "$status" -eq 1 ]
  [[ "$output" == *"zzhigh:2: calls zzlow"* ]]
  [[ "$output" != *zzother* ]]
}

@test "this checkout and the extensions beside it pass with their .calls-allow" {
  unset CALLS_DECLARED
  run "$CHECK" "$CORE"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  local ext="${ANFS_TEST_EXTENSIONS:-$CORE/../extensions}"
  [[ -d "$ext/packages" ]] || skip "no extensions checkout beside this one (ANFS_TEST_EXTENSIONS)"
  run "$CHECK" "$ext"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}
