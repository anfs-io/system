#!/usr/bin/env bats
# Each core tool's shipped settings file documents every setting the tool reads, and nothing else:
# packages/<tool>/home/.config/<tool>/<tool>.env. A setting is a variable of the tool's prefix the
# code reads with a default (${X:-…}, ${X-…}, ${X:=…}, ${X=…}); not a setting: the paths that
# locate things (*_HOME, *_DIR, and the path variables lib/anfs/tool.sh lists), test hooks and
# internal switches, listed there with why. A tool that gains a setting gains its line; a tool
# without settings (psm) has no file.
# Run: bats packages/anfs/tests/settings.bats

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

# The rule is lib/anfs/tool.sh's, which `anfs tool check` applies to any package: the settings
# the code reads (anfs_tool_read_settings, less the generic exceptions and anfs_tool_not_settings's,
# where core's per-tool exceptions are listed with why) and the names a file has a line for
# (anfs_tool_file_settings).
# shellcheck source=/dev/null
source "$BATS_TEST_DIRNAME/../home/.local/lib/anfs/tool.sh"

# The code of a tool: its command and its libraries
code_files() {
  find "$PKGS/$1/home/.local/bin" "$PKGS/$1/home/.local/lib/$1" -type f ! -path '*/template/*' 2>/dev/null
}

read_settings() {
  local -a files
  mapfile -t files < <(code_files "$1")
  anfs_tool_read_settings "$1" "${files[@]}"
}

file_settings() { anfs_tool_file_settings "$1"; }

check_tool() {
  local t="$1" env="$PKGS/$1/home/.config/$1/$1.env" n missing="" extra=""
  [ -f "$env" ] || { echo "no $env"; return 1; }
  for n in $(read_settings "$t"); do
    file_settings "$env" | grep -qx "$n" || missing="$missing $n"
  done
  for n in $(file_settings "$env"); do
    [[ "$n" == HOMEBREW_* && "$t" == anfs ]] && continue   # brew's, read by brew
    code_files "$t" | xargs grep -qw -- "$n" || extra="$extra $n"
  done
  [ -z "$missing" ] || echo "$t reads, $t.env does not document:$missing"
  [ -z "$extra" ] || echo "$t.env names what $t does not read:$extra"
  [ -z "$missing$extra" ]
}

@test "anfs.env documents every ANFS_ setting, and Homebrew's" {
  run check_tool anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx 'HOMEBREW_NO_AUTO_UPDATE=1' "$PKGS/anfs/home/.config/anfs/anfs.env"
  grep -qx 'HOMEBREW_NO_ENV_HINTS=1' "$PKGS/anfs/home/.config/anfs/anfs.env"
}

@test "ppm.env documents every PPM_ setting" {
  run check_tool ppm
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "pcm.env documents every PCM_ setting" {
  run check_tool pcm
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "pmm.env documents every PMM_ setting" {
  run check_tool pmm
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "wsm.env documents every WSM_ setting" {
  run check_tool wsm
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "psm reads no setting of its own and ships no file" {
  [ ! -e "$PKGS/psm/home/.config/psm/psm.env" ]
  run read_settings psm
  [ -z "$output" ]
}

@test "the rule finds what it is for" {
  # a new setting with a default and no line is caught
  mkdir -p "$BATS_TEST_TMPDIR/p/demo/home/.local/bin" "$BATS_TEST_TMPDIR/p/demo/home/.config/demo"
  printf ': "${DEMO_A:=1}"\nb="${DEMO_B:-x}"\nc="${DEMO_DATA_HOME:-y}"\nd="${DEMO_X_DIR:-z}"\n' \
    > "$BATS_TEST_TMPDIR/p/demo/home/.local/bin/demo"
  printf '#DEMO_A=1\n#DEMO_GONE=1\n' > "$BATS_TEST_TMPDIR/p/demo/home/.config/demo/demo.env"
  PKGS="$BATS_TEST_TMPDIR/p"
  run check_tool demo
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not document: DEMO_B"* ]]
  [[ "$output" == *"does not read: DEMO_GONE"* ]]
}

@test "every shipped setting is named for its tool, and nothing ships anfs.conf" {
  local t f n bad=""
  for t in ppm pcm pmm wsm; do
    f="$PKGS/$t/home/.config/$t/$t.env"
    for n in $(file_settings "$f"); do
      [[ "$n" == "$(printf '%s' "$t" | tr '[:lower:]' '[:upper:]')_"* ]] || bad="$bad $t:$n"
    done
  done
  for n in $(file_settings "$PKGS/anfs/home/.config/anfs/anfs.env"); do
    [[ "$n" == ANFS_* || "$n" == HOMEBREW_* ]] || bad="$bad anfs:$n"
  done
  [ -z "$bad" ] || { echo "$bad"; return 1; }
  run find "$PKGS" -name anfs.conf -o -name anfs.local.conf
  [ -z "$output" ]
}
