# Fixtures for the space-sections contract (lib/anfs/sections.sh): contributor tools on cli.sh,
# and the declarations ppm would give (load ../../core/tests/sections, then sections_setup).
#
#   sections_setup                 ppm a stub at ~/.local/bin/ppm answering `list --meta section
#                                  [--all] --json` from $SEC_META (--all: $SEC_META_ALL, else the
#                                  same), the distro its (stub_distro), the tracker
#   contributor <tool> <default JSON> <questions JSON> <value expr>
#                                  ~/.local/bin/<tool>, its block's contributor: its value is the yq
#                                  <expr> over $a (the answers) and $d (the default in force); in
#                                  the questions, __DEFAULT__ is the default in force
#   declares <package> <status> [<title>] [<tool>] [<command>]
#                                  a package's meta: section: {schema, command} (its schema at
#                                  $SEC_PKGS/<name>/section.schema.yml, titled <title>; command
#                                  true, the default, or false: the schema alone) and its tracker,
#                                  linking .local/bin/<tool> (default the package's name)
#
# Every call the stub ppm answers is counted in $SEC_CALLS.

load "${BASH_SOURCE[0]%/*}/distro.bash"

sections_setup() {
  SEC_META="$BATS_TEST_TMPDIR/sections-meta.json" SEC_META_ALL="$BATS_TEST_TMPDIR/sections-meta-all.json"
  SEC_CALLS="$BATS_TEST_TMPDIR/ppm-calls" SEC_PKGS="$BATS_TEST_TMPDIR/pkgs"
  SEC_TRACKER="${XDG_STATE_HOME:-$HOME/.local/state}/anfs/tools/ppm/installed"
  SEC_BIN="$HOME/.local/bin"
  mkdir -p "$SEC_BIN" "$SEC_TRACKER" "$SEC_PKGS"
  echo '[]' > "$SEC_META"
  cat > "$SEC_BIN/ppm" <<SH
#!/usr/bin/env bash
echo "\$*" >> "$SEC_CALLS"
if [[ "\$*" == "list --meta section --all --json" ]]; then
  if [[ -f "$SEC_META_ALL" ]]; then cat "$SEC_META_ALL"; else cat "$SEC_META"; fi
fi
[[ "\$*" == "list --meta section --json" ]] && cat "$SEC_META"
exit 0
SH
  chmod +x "$SEC_BIN/ppm"
  stub_distro
}

contributor() {
  local tool="$1" def="$2" qs="$3" expr="$4" lib="$ANFS_LIB"
  cat > "$SEC_BIN/$tool" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$lib/paths.sh"
source "$lib/log.sh"
source "$lib/table.sh"
source "$lib/cli.sh"
source "$lib/sections.sh"
CLI_TOOL=$tool CLI_VERSION=1.0.0
anfs_section_declare
section_default() { printf '%s\n' '$def'; }
section_questions() { local q='$qs'; printf '%s\n' "\${q//__DEFAULT__/\${_ANFS_SECTION_DEFAULT:-null}}"; }
section_value() {
  A="\$1" D="\${_ANFS_SECTION_DEFAULT:-null}" yq -n -o json -I=0 '(strenv(A) | from_json) as \$a | (strenv(D) | from_json) as \$d | $expr'
}
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$SEC_BIN/$tool"
}

declares() {
  local pkg="$1" status="$2" title="${3:-the ${1#*/} block}" tool="${4:-${1#*/}}" cmd="${5:-true}" dir
  dir="$SEC_PKGS/${pkg//\//-}"
  mkdir -p "$dir"
  printf 'title: %s\ntype: object\nproperties:\n  colour: {type: string}\n' "$title" > "$dir/section.schema.yml"
  P="$pkg" S="$status" D="$dir" C="$cmd" yq -i -p json -o json -I=0 '. += [{"package": strenv(P), "status": strenv(S),
    "value": ({"schema": "section.schema.yml", "command": (strenv(C) == "true")} | to_json(0)), "dir": strenv(D)}]' "$SEC_META"
  mkdir -p "$SEC_TRACKER/${pkg%/*}"
  printf 'files:\n  - ".local/bin/%s"\n' "$tool" > "$SEC_TRACKER/$pkg.yml"
}
