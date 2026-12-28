#!/usr/bin/env bats
# Every tool's `cd` shell function goes through _anfs_cd (sh/10-lib/anfs.sh). Sources the portable sh
# files, with stub tools first on a temp PATH, in bash and (when present) zsh, and checks for each
# tool: exit 0 cds, exit 3 (stale, path still printed) cds, any other exit is returned without
# moving, and no argument goes to the tool's default.
# Run: bats packages/core/tests/cd.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/bin" "$T/home/.local/bin" "$T/target" "$T/stale" "$T/cfg/pcm/containers" \
           "$T/cfg/pmm/machines" "$T/cfg/pmm/images" "$T/data/anfs/sources" "$T/psmcfg" "$T/wsroot" "$T/storehere"
  # A stub prints a path for `[sub] path ARG`: ok -> target (exit 0), stale -> stale (exit 3),
  # anything else -> exit 4, nothing printed. No ARG: the tool's own no-argument answer.
  for tool in ppm pcm pmm psm wsm agm anfs dsm; do
    cat > "$T/bin/$tool" <<STUB
#!/bin/sh
# wsm exec (what wsm cd runs once there, anfs-7lsa5): nothing to complete
[ "\$1" = exec ] && exit 0
[ "\$1" = path ] || { [ "\$2" = path ] && shift; } || { echo "$tool: \$*"; exit 0; }
shift
case "\${1:-}" in
  "") [ "$tool" = psm ] && { echo "$T/psmcfg"; exit 0; }; [ "$tool" = anfs ] && { echo "$T/data/anfs/sources"; exit 0; }; [ "$tool" = wsm ] && { echo "$T/wsroot"; exit 0; }; [ "$tool" = dsm ] && { echo "$T/storehere"; exit 0; }; exit 2 ;;
  ok) echo "$T/target" ;;
  stale) echo "$T/stale"; echo "$tool: stale" >&2; exit 3 ;;
  *) echo "$tool: no \$1" >&2; exit 4 ;;
esac
STUB
    chmod +x "$T/bin/$tool"
  done
  # anfs <name> cd needs ~/.local/bin/anfs-<name> (a package's command: anfs-demo here)
  ln -s "$T/bin/anfs" "$T/home/.local/bin/anfs-demo"
  # anfs.sh last: the wrappers look _anfs_cd up at call time
  SCRIPT="$T/probe"
  cat > "$SCRIPT" <<PROBE
PATH="$T/bin:/usr/bin:/bin"; HOME="$T/home"; XDG_CONFIG_HOME="$T/cfg"; XDG_DATA_HOME="$T/data"
unset _PCM_CONTAINERS_DIR ANFS_PMM_CONFIG_HOME CDPATH
# anfs-shell.sh first, as the rc's 10-lib/ band: the 20-tools/ files call anfs_complete as they load
. "$PKGS"/core/home/.config/sh/10-lib/anfs-shell.sh
for f in "$PKGS"/ppm/home/.config/sh/20-tools/ppm.sh "$PKGS"/pcm/home/.config/sh/20-tools/pcm.sh \
         "$PKGS"/pmm/home/.config/sh/20-tools/pmm.sh "$PKGS"/psm/home/.config/sh/20-tools/psm.sh \
         "$PKGS"/wsm/home/.config/sh/20-tools/wsm.sh "$PKGS"/agm/home/.config/sh/20-tools/agm.sh \
         "$PKGS"/dsm/home/.config/sh/20-tools/dsm.sh \
         "$PKGS"/core/home/.config/sh/10-lib/anfs.sh; do
  . "\$f"
done
try() { cd "$T/home"; "\$@"; rc=\$?; echo "\$rc \$(pwd)"; }
try ppm cd ok;   try ppm cd stale;   try ppm cd nope;   try ppm cd
try pcm cd ok;   try pcm cd stale;   try pcm cd nope;   try pcm cd
try pmm cd ok;   try pmm cd stale;   try pmm cd nope;   try pmm cd
try pmm image cd ok; try pmm image cd stale; try pmm image cd nope; try pmm image cd
try wsm cd ok;   try wsm cd stale;   try wsm cd nope;   try wsm cd
try agm job cd ok; try agm job cd stale; try agm job cd nope
try anfs demo cd ok; try anfs demo cd stale; try anfs demo cd nope
try psm cd
try anfs package cd ok; try anfs space cd
try anfs source cd ok; try anfs source cd stale; try anfs source cd nope; try anfs source cd
try anfs source ls
try dsm store cd ok; try dsm store cd stale; try dsm store cd nope; try dsm store cd
try dsm store ls
PROBE
}

expected() {
  local h="$T/home" tool
  for tool in ppm pcm pmm "pmm image" wsm; do
    echo "0 $T/target"; echo "0 $T/stale"; echo "4 $h"
    case "$tool" in
      ppm) echo "0 $T/data/anfs/sources" ;;
      pcm) echo "0 $T/cfg/pcm/containers" ;;
      pmm) echo "0 $T/cfg/pmm/machines" ;;
      "pmm image") echo "0 $T/cfg/pmm/images" ;;
      wsm) echo "0 $T/wsroot" ;;
    esac
  done
  echo "0 $T/target"; echo "0 $T/stale"; echo "4 $h"
  echo "0 $T/target"; echo "0 $T/stale"; echo "4 $h"
  echo "0 $T/psmcfg"
  echo "0 $T/target"; echo "0 $T/wsroot"
  echo "0 $T/target"; echo "0 $T/stale"; echo "4 $h"; echo "0 $T/data/anfs/sources"
  echo "anfs: source ls"; echo "0 $h"
  echo "0 $T/target"; echo "0 $T/stale"; echo "4 $h"; echo "0 $T/storehere"
  echo "dsm: store ls"; echo "0 $h"
}

@test "bash: every tool's cd goes through _anfs_cd" {
  run bash --norc --noprofile "$SCRIPT"
  [ "$status" -eq 0 ]
  diff <(expected) <(printf '%s\n' "$output" | grep -Ev ': (stale|no nope)$')
}

@test "zsh: the same" {
  command -v zsh >/dev/null || skip "no zsh"
  run zsh -f "$SCRIPT"
  [ "$status" -eq 0 ]
  diff <(expected) <(printf '%s\n' "$output" | grep -Ev ': (stale|no nope)$')
}
