#!/usr/bin/env bats
# Each core tool's shipped settings file documents every setting the tool reads, and nothing else:
# packages/<tool>/home/.config/anfs/tools/<tool>/<tool>.env. A setting is a variable of the tool's prefix the
# code reads with a default (${X:-…}, ${X-…}, ${X:=…}, ${X=…}); not a setting: the paths that
# locate things (*_HOME, *_DIR), and what the file lists under its "Internal" heading with why
# (`# NAME: why`: test hooks, internal switches, other paths). A tool that gains a setting gains its line; a tool
# without settings (psm) has no file.
# Run: bats packages/core/tests/settings.bats

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

# The rule is lib/anfs/tool.sh's, which `anfs tool validate` applies to any package: the settings
# the code reads (anfs_tool_read_settings, less the generic exceptions and the file's Internal ones,
# anfs_tool_internal_settings) and the names a file has a line for (anfs_tool_file_settings).
# shellcheck source=/dev/null
source "$BATS_TEST_DIRNAME/../../../distro/lib/anfs/tool.sh"

# The code of a tool: its command and its libraries. anfs's and ppm's are the installed anfs's
# (distro/bin, distro/lib/<tool>), not the package's home.
code_files() {
  local p="$1"
  [[ "$p" != anfs ]] || p=core
  find "$PKGS/$p/home/.local/bin" "$PKGS/$p/home/.local/lib/$1" "$PKGS/../distro/bin/$1" "$PKGS/../distro/lib/$1" \
    -type f ! -path '*/template/*' 2>/dev/null
}

read_settings() {
  local -a files
  mapfile -t files < <(code_files "$1")
  local p="$1" d="anfs/tools/$1"
  [[ "$p" != anfs ]] || { p=core d=anfs; }
  anfs_tool_read_settings "$1" "$PKGS/$p/home/.config/$d/$1.env" "${files[@]}"
}

file_settings() { anfs_tool_file_settings "$1"; }

check_tool() {
  # anfs's own settings are its package's, anfs/core (its name before anfs-mku3m: anfs/anfs)
  local t="$1" p="$1" n missing="" extra="" env d="anfs/tools/$1"
  [[ "$t" != anfs ]] || { p=core d=anfs; }
  env="$PKGS/$p/home/.config/$d/$t.env"
  [ -f "$env" ] || { echo "no $env"; return 1; }
  for n in $(read_settings "$t"); do
    file_settings "$env" | grep -qx "$n" || missing="$missing $n"
  done
  for n in $(file_settings "$env") $(anfs_tool_internal_settings "$env") $(anfs_tool_context_settings "$env"); do
    [[ "$n" == HOMEBREW_* && "$t" == anfs ]] && continue   # brew's, read by brew
    code_files "$t" | xargs grep -qw -- "$n" || extra="$extra $n"
  done
  # an Internal name may be core's shell's instead (_PPM_FPATH: anfs/zsh exports it, anfs_complete writes it)
  local x=""
  for n in $extra; do
    anfs_tool_internal_settings "$env" | grep -qx "$n" &&
      grep -rqw -- "$n" "$PKGS/core/home/.config/sh" "$PKGS/core/home/.config/zsh" && continue
    x="$x $n"
  done
  extra="$x"
  [ -z "$missing" ] || echo "$t reads, $t.env does not document:$missing"
  [ -z "$extra" ] || echo "$t.env names what $t does not read:$extra"
  [ -z "$missing$extra" ]
}

@test "anfs.env documents every ANFS_ setting, and Homebrew's" {
  run check_tool anfs
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx 'HOMEBREW_NO_AUTO_UPDATE=1' "$PKGS/core/home/.config/anfs/anfs.env"
  grep -qx 'HOMEBREW_NO_ENV_HINTS=1' "$PKGS/core/home/.config/anfs/anfs.env"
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
  [ ! -e "$PKGS/psm/home/.config/anfs/tools/psm/psm.env" ]
  run read_settings psm
  [ -z "$output" ]
}

@test "the rule finds what it is for" {
  # a new setting with a default and no line is caught; a register path and the Context and Internal
  # names are not settings
  mkdir -p "$BATS_TEST_TMPDIR/p/demo/home/.local/bin" "$BATS_TEST_TMPDIR/p/demo/home/.config/anfs/tools/demo"
  printf ': "${ANFS_DEMO_A:=1}"\nb="${ANFS_DEMO_B:-x}"\nc="${ANFS_DEMO_DATA_HOME:-y}"\nd="${ANFS_DEMO_RUN:-z}"\ne="${_DEMO_HOOK:-}"\n' \
    > "$BATS_TEST_TMPDIR/p/demo/home/.local/bin/demo"
  printf '#ANFS_DEMO_A=1\n#ANFS_DEMO_GONE=1\n\n# --- Context ---\n# ANFS_DEMO_RUN: a run\x27s own\n\n# --- Internal ---\n# _DEMO_HOOK: a test hook\n# _DEMO_OLD: gone\n' \
    > "$BATS_TEST_TMPDIR/p/demo/home/.config/anfs/tools/demo/demo.env"
  PKGS="$BATS_TEST_TMPDIR/p"
  run check_tool demo
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not document: ANFS_DEMO_B"* ]] || { echo "$output"; false; }
  [[ "$output" == *"does not read: ANFS_DEMO_GONE _DEMO_OLD"* ]]
  # under the headings: accounted for, and no setting
  run file_settings "$BATS_TEST_TMPDIR/p/demo/home/.config/anfs/tools/demo/demo.env"
  [ "$output" = $'ANFS_DEMO_A\nANFS_DEMO_GONE' ]
}

@test "every shipped setting is named for its tool, and nothing ships anfs.conf" {
  local t f n bad=""
  for t in ppm pcm pmm wsm; do
    f="$PKGS/$t/home/.config/anfs/tools/$t/$t.env"
    for n in $(file_settings "$f"); do
      [[ "$n" == "ANFS_$(printf '%s' "$t" | tr '[:lower:]' '[:upper:]')_"* ]] || bad="$bad $t:$n"
    done
  done
  for n in $(file_settings "$PKGS/core/home/.config/anfs/anfs.env"); do
    [[ "$n" == ANFS_* || "$n" == HOMEBREW_* ]] || bad="$bad anfs:$n"
  done
  [ -z "$bad" ] || { echo "$bad"; return 1; }
  run find "$PKGS" -name anfs.conf -o -name anfs.local.conf
  [ -z "$output" ]
}
