# Fixtures for the space-sections contract (lib/anfs/sections.sh): contributor tools on cli.sh,
# and the declarations ppm would give (load ../../anfs/tests/sections, then sections_setup).
#
#   sections_setup                 ppm a stub at ~/.local/bin/ppm answering `list --meta sections
#                                  --json` from $SEC_META, the distro its (stub_distro), the tracker
#   contributor <tool> <key> <default JSON> <questions JSON> <value expr>
#                                  ~/.local/bin/<tool>, owning <key>: its value is the yq <expr>
#                                  over $a (the answers) and $d (the default in force); in the
#                                  questions, __DEFAULT__ is the default in force
#   declares <package> <status> <tool> <key>...   a package's meta: sections: and its tracker
#
# Every call the stub ppm answers is counted in $SEC_CALLS.

load "${BASH_SOURCE[0]%/*}/distro.bash"

sections_setup() {
  SEC_META="$BATS_TEST_TMPDIR/sections-meta.json" SEC_CALLS="$BATS_TEST_TMPDIR/ppm-calls"
  SEC_TRACKER="${XDG_STATE_HOME:-$HOME/.local/state}/ppm/installed"
  SEC_BIN="$HOME/.local/bin"
  mkdir -p "$SEC_BIN" "$SEC_TRACKER"
  echo '[]' > "$SEC_META"
  cat > "$SEC_BIN/ppm" <<SH
#!/usr/bin/env bash
echo "\$*" >> "$SEC_CALLS"
[[ "\$*" == "list --meta sections --json" ]] && cat "$SEC_META"
SH
  chmod +x "$SEC_BIN/ppm"
  stub_distro
}

contributor() {
  local tool="$1" key="$2" def="$3" qs="$4" expr="$5" lib="$ANFS_LIB"
  cat > "$SEC_BIN/$tool" <<SH
#!/usr/bin/env bash
set -euo pipefail
source "$lib/paths.sh"
source "$lib/log.sh"
source "$lib/table.sh"
source "$lib/cli.sh"
source "$lib/sections.sh"
CLI_TOOL=$tool CLI_VERSION=1.0.0
anfs_section_declare $key
section_${key//-/_}_default() { printf '%s\n' '$def'; }
section_${key//-/_}_questions() { local q='$qs'; printf '%s\n' "\${q//__DEFAULT__/\${ANFS_SECTION_DEFAULT:-null}}"; }
section_${key//-/_}_value() {
  A="\$1" D="\${ANFS_SECTION_DEFAULT:-null}" yq -n -o json -I=0 '(strenv(A) | from_json) as \$a | (strenv(D) | from_json) as \$d | $expr'
}
cli_standard
cli_dispatch "\$@"
SH
  chmod +x "$SEC_BIN/$tool"
}

declares() {
  local pkg="$1" status="$2" tool="$3" k v='{}'
  shift 3
  for k in "$@"; do v=$(K="$k" T="$tool" yq -n -o json -I=0 "$v"' | .[strenv(K)] = strenv(T)'); done
  P="$pkg" S="$status" V="$v" yq -i -p json -o json -I=0 '. += [{"package": strenv(P), "status": strenv(S), "value": strenv(V)}]' "$SEC_META"
  mkdir -p "$SEC_TRACKER/${pkg%/*}"
  printf 'files:\n  - ".local/bin/%s"\n' "$tool" > "$SEC_TRACKER/$pkg.yml"
}
