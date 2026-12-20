#!/usr/bin/env bats
# tests/layering.sh, the layering ratchet (core AGENTS.md, "Layering"): on a fake repo and a fake
# stack checkout (a temp git repo each), then on this checkout with its .layering-allow.
# A temp HOME; reads nothing outside it but this checkout and the stack checkout beside it.
# Run: bats tests/layering.bats </dev/null

bats_require_minimum_version 1.5.0

setup() {
  CORE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CHECK="$CORE/tests/layering.sh"
  T="$BATS_TEST_TMPDIR"
  # The stack checkout for the real run: the caller's, else the one beside this checkout.
  REAL_STACK=${LAYERING_STACK:-}
  [ -n "$REAL_STACK" ] || { [ -d "$CORE/../stack/packages" ] && REAL_STACK="$CORE/../stack"; }
  export HOME="$T/home" XDG_DATA_HOME="$T/data" XDG_CACHE_HOME="$T/cache" XDG_STATE_HOME="$T/state" \
    XDG_CONFIG_HOME="$T/config" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
  mkdir -p "$HOME"
  S="$T/stack"
  mkdir -p "$S/packages/zzwidget/home/.local/bin" "$S/packages/git" "$S/stacks/zzlab"
  touch "$S/packages/zzwidget/home/.local/bin/zzw"
  export LAYERING_STACK="$S"
  R="$T/repo"
  mkdir -p "$R/lib" "$R/docs"
  git -C "$R" init -q
  echo 'echo hello' > "$R/lib/ok.sh"
  git -C "$R" add -A
}

@test "a clean repo passes" {
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a stack package, its executable and a stack fail, whole words, any case, with what to do" {
  printf 'zzwidget run\nZZW go\nuse zzlab\nzzwidgets are fine\nmy_zzw too\n' > "$R/lib/bad.sh"
  git -C "$R" add lib/bad.sh
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"lib/bad.sh:1 names zzwidget"* ]]
  [[ "$output" == *"lib/bad.sh:2 names zzw"* ]]
  [[ "$output" == *"lib/bad.sh:3 names zzlab"* ]]
  [[ "$output" != *"bad.sh:4"* && "$output" != *"bad.sh:5"* ]]
  [[ "$output" == *"Define a contract in core"* ]]
  [[ "$output" == *".layering-allow"* ]]
}

@test "a harness fails without a stack checkout; an ignored name (git) does not" {
  export LAYERING_STACK="$T/none"
  printf 'claude -p "$x"\nopencode run\ngit status\n' > "$R/lib/run.sh"
  git -C "$R" add lib/run.sh
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"run.sh:1 names claude"* && "$output" == *"run.sh:2 names opencode"* ]]
  [[ "$output" != *"names git"* ]]
}

@test "docs (*.md) and untracked files are not checked" {
  echo 'zzwidget' > "$R/docs/guide.md"
  echo 'zzwidget' > "$R/README.md"
  git -C "$R" add docs/guide.md README.md
  echo 'zzwidget' > "$R/lib/untracked.sh"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
}

@test ".layering-allow: a listed file and term passes; another term in it fails; a stale line is said" {
  printf 'zzwidget\nopencode\n' > "$R/lib/bad.sh"
  git -C "$R" add lib/bad.sh
  printf '# debts\n\nlib/bad.sh:zzwidget anfs-0000 # why\nlib/gone.sh:pi anfs-0000\n' > "$R/.layering-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 1 ]
  [[ "$output" == *"lib/bad.sh:2 names opencode"* ]]
  [[ "$output" != *"names zzwidget"* ]]
  [[ "$output" == *"no longer match"*"lib/gone.sh:pi"* ]]
  echo 'lib/bad.sh:opencode anfs-0000' >> "$R/.layering-allow"
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  [[ "$output" == *"lib/gone.sh:pi"* ]]
}

@test "--cached checks the index; paths limit the scan; --print lists every hit" {
  echo 'zzwidget' > "$R/lib/bad.sh"
  git -C "$R" add lib/bad.sh
  echo 'clean' > "$R/lib/bad.sh"                    # the working tree is clean, the index is not
  run "$CHECK" "$R"
  [ "$status" -eq 0 ]
  run "$CHECK" --cached "$R"
  [ "$status" -eq 1 ]
  run "$CHECK" --cached "$R" docs
  [ "$status" -eq 0 ]
  run "$CHECK" --print --cached "$R"
  [ "$status" -eq 0 ]
  [ "$output" = "lib/bad.sh:zzwidget" ]
}

@test "with paths, only their files' .layering-allow entries can be stale (a pre-commit's staged files)" {
  printf 'zzwidget\n' > "$R/lib/bad.sh"
  echo 'echo fine' > "$R/lib/new.sh"
  git -C "$R" add lib/bad.sh lib/new.sh
  printf 'lib/bad.sh:zzwidget anfs-0000\nlib/gone.sh:pi anfs-0000\nlib/new.sh:pi anfs-0000\n' > "$R/.layering-allow"
  run "$CHECK" --cached "$R" -- lib/bad.sh
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$CHECK" --cached "$R" -- lib/new.sh
  [ "$status" -eq 0 ]
  [[ "$output" == *"no longer match"*"lib/new.sh:pi"* && "$output" != *"gone.sh"* ]]
  echo 'opencode' >> "$R/lib/new.sh"
  git -C "$R" add lib/new.sh
  run "$CHECK" --cached "$R" -- lib/new.sh
  [ "$status" -eq 1 ]
  [[ "$output" == *"lib/new.sh:2 names opencode"* ]]
}

@test "this checkout names nothing in stack beyond its .layering-allow" {
  [ -n "$REAL_STACK" ] && export LAYERING_STACK="$REAL_STACK" || unset LAYERING_STACK
  run "$CHECK" "$CORE"
  [ "$status" -eq 0 ]
}
