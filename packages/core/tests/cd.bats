#!/usr/bin/env bats
# Every tool's `cd` (anfs-glxb9): core's shell init reads a tool's cd commands from its __schema
# (sh/10-lib/anfs-shell.sh's anfs_complete, _anfs_cd_load), caches them, and gives the tool a
# function when it has none of its own; each cd goes through _anfs_cd (sh/10-lib/anfs.sh), to where
# its resolver (its noun's path, else its show) prints. Stub tools on a temp PATH answer __schema
# and path; the packages' own snippets are sourced in bash and (when present) zsh. Exit 0 cds,
# exit 3 (stale, the path still printed) cds, any other exit is returned without moving; no
# argument goes where the resolver with none says (the tool's default, never the shell's).
# Run: bats packages/core/tests/cd.bats

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR ANFS_AGM_SANDBOX $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (_ANFS_TEST_UNSET)

# A stub tool: <tool> then its methods, one `<full name>|<typed command>` each (the full name's
# words dotted, as __schema's method names). `[words] path|show ARG`: ok -> target (0), stale ->
# stale (3), file -> a file in target, nothing -> def-<tool> (its default), else 4.
stub() {
  local tool="$1" m ms="" full typed
  shift
  for m in "$@"; do
    full="${m%%|*}" typed="${m#*|}"
    ms+="${ms:+,}{\"name\":\"$tool.$full\",\"x-anfs-command\":\"$typed\",\"params\":[]}"
  done
  mkdir -p "$T/def-$tool"
  cat > "$H/.local/bin/$tool" <<STUB
#!/bin/sh
[ "\$1" = __schema ] && { printf '%s\n' '{"tool":"$tool","methods":[$ms]}'; exit 0; }
[ "\$1" = completion ] && exit 0
[ "\$1" = exec ] && { [ -z "\${EXECLOG:-}" ] || echo "exec \$*" >> "\$EXECLOG"; exit 0; }
# the key: the last word after the verb (path, or show) that is no option
k=""; v=""
for a in "\$@"; do
  if [ -z "\$v" ]; then case "\$a" in path|show) v=1 ;; esac; continue; fi
  case "\$a" in -*) ;; *) k="\$a" ;; esac
done
case "\$k" in
  "") echo "$T/def-$tool" ;;
  ok) echo "$T/target" ;;
  stale) echo "$T/stale"; echo "$tool: stale" >&2; exit 3 ;;
  file) echo "$T/target/doc.md" ;;
  *) echo "$tool: no \$k" >&2; exit 4 ;;
esac
STUB
  chmod +x "$H/.local/bin/$tool"
}

setup() {
  PKGS="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  LIB="$(cd "$BATS_TEST_DIRNAME/../../../distro/lib/anfs" && pwd)"
  T="$BATS_TEST_TMPDIR" H="$T/home"
  mkdir -p "$T/bin" "$H/.local/bin" "$H/.cache" "$T/target" "$T/stale"
  : > "$T/target/doc.md"
  # jq reads __schema; the fakes come first on PATH, nothing else of the machine's
  local j; j=$(command -v jq) || skip "no jq"
  ln -s "$j" "$T/bin/jq"
  stub ppm "package.list|list" "package.path|path" "package.cd|cd"
  stub pcm "container.path|path" "container.cd|cd"
  stub pmm "machine.path|path" "machine.cd|cd" "image.path|image path" "image.cd|image cd"
  stub psm "skill.path|path" "skill.cd|cd"
  stub wsm "space.path|path" "space.cd|cd" "repo.path|repo path" "repo.cd|repo cd"
  stub agm "job.path|job path" "job.cd|job cd"
  stub dsm "store.path|store path" "store.cd|store cd"
  stub anfs "source.path|source path" "source.cd|source cd" "path.show|path show" "path.cd|path cd" \
    "organization.path|organization path" "organization.cd|organization cd"
  stub vlt "vault.path|path" "vault.cd|cd"
  stub plain "list|list"
  SCRIPT="$T/probe"
  cat > "$SCRIPT" <<PROBE
PATH="$H/.local/bin:$T/bin:/usr/bin:/bin"; HOME="$H"; XDG_CACHE_HOME="$H/.cache"; _ANFS_SHELL_LIB="$LIB"
unset CDPATH
[ -n "\${ZSH_VERSION:-}" ] && ANFS_CLI_SHELL=zsh || ANFS_CLI_SHELL=bash
for f in "$PKGS"/core/home/.config/sh/10-lib/anfs-shell.sh "$PKGS"/core/home/.config/sh/10-lib/anfs.sh \\
         "$PKGS"/ppm/home/.config/sh/20-tools/ppm.sh "$PKGS"/pcm/home/.config/sh/20-tools/pcm.sh \\
         "$PKGS"/pmm/home/.config/sh/20-tools/pmm.sh "$PKGS"/psm/home/.config/sh/20-tools/psm.sh \\
         "$PKGS"/wsm/home/.config/sh/20-tools/wsm.sh "$PKGS"/agm/home/.config/sh/20-tools/agm.sh \\
         "$PKGS"/dsm/home/.config/sh/20-tools/dsm.sh "$PKGS"/core/home/.config/sh/20-tools/anfs.sh; do
  . "\$f"
done
anfs_complete vlt
anfs_complete plain
try() { builtin cd "$H"; "\$@"; rc=\$?; echo "\$rc \$(pwd)"; }
PROBE
}

# Run the probe and then <lines> in <shell>
probe() { # <shell> <lines>
  local sh="$1"
  shift
  printf '%s\n' "$@" >> "$SCRIPT"
  case "$sh" in
    bash) run bash --norc --noprofile "$SCRIPT" ;;
    zsh) command -v zsh >/dev/null || skip "no zsh"; run zsh -f "$SCRIPT" ;;
  esac
}

expected() {
  local cmd
  for cmd in "ppm cd" "ppm package cd" "pcm cd" "pmm cd" "pmm image cd" "psm cd" "wsm cd" "wsm repo cd" \
             "agm job cd" "dsm store cd" "anfs source cd" "anfs organization cd" "anfs path cd scratch" "vlt cd"; do
    echo "0 $T/target"; echo "0 $T/stale"; echo "4 $H"
  done
}
tries() {
  local cmd
  for cmd in "ppm cd" "ppm package cd" "pcm cd" "pmm cd" "pmm image cd" "psm cd" "wsm cd" "wsm repo cd" \
             "agm job cd" "dsm store cd" "anfs source cd" "anfs organization cd" "anfs path cd scratch" "vlt cd"; do
    printf 'try %s ok; try %s stale; try %s nope\n' "$cmd" "$cmd" "$cmd"
  done
}

t_every() {
  probe "$1" "$(tries)"
  [ "$status" -eq 0 ]
  diff <(expected) <(printf '%s\n' "$output" | grep -Ev ': (stale|no nope)$')
}
t_none() {
  probe "$1" 'try ppm cd' 'try pcm cd' 'try pmm image cd' 'try wsm cd' 'try anfs source cd'
  [ "$status" -eq 0 ]
  [ "$output" = "0 $T/def-ppm
0 $T/def-pcm
0 $T/def-pmm
0 $T/def-wsm
0 $T/def-anfs" ]
}
t_generated() {
  probe "$1" 'typeset -f pcm >/dev/null && echo pcm-fn' 'typeset -f plain >/dev/null || echo plain-none' \
    'plain list' 'try pcm list'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = pcm-fn ]
  [ "${lines[1]}" = plain-none ]
  [ "${lines[2]}" = "$T/def-plain" ]
  [ "${lines[3]}" = "$T/def-pcm" ]
  [ "${lines[4]}" = "0 $H" ]
}
t_file() {
  probe "$1" 'try vlt cd file'
  [ "$status" -eq 0 ]
  [ "$output" = "0 $T/target" ]
}
t_cache() {
  local tab=$'\t' sh="$1"
  probe "$sh" 'cat "$XDG_CACHE_HOME/anfs/shell/cd/pmm"'
  [ "$status" -eq 0 ]
  [ "$output" = "cd${tab}machine cd${tab}machine path
image cd${tab}image cd${tab}image path" ]
  stub pmm 'machine.path|path' 'machine.cd|cd' 'image.path|image path' 'image.cd|image cd' 'net.show|net show' 'net.cd|net cd'
  touch -t 203001010000 "$H/.local/bin/pmm"
  sed -i.bak '/^cat /d' "$SCRIPT"
  probe "$sh" 'try pmm net cd ok'
  [ "$status" -eq 0 ]
  [ "$output" = "0 $T/target" ]
}

@test "bash: every tool's cd, declared, goes where its path says: 0 and 3 move, another exit does not" { t_every bash; }
@test "zsh: every tool's cd, declared, goes where its path says: 0 and 3 move, another exit does not" { t_every zsh; }
@test "bash: no argument: where the tool's path with none says" { t_none bash; }
@test "zsh: no argument: where the tool's path with none says" { t_none zsh; }
@test "bash: a tool with a cd and no function of its own gets one; one with none does not" { t_generated bash; }
@test "zsh: a tool with a cd and no function of its own gets one; one with none does not" { t_generated zsh; }
@test "bash: a file's path goes to its directory" { t_file bash; }
@test "zsh: a file's path goes to its directory" { t_file zsh; }
@test "bash: the cd list is cached, and read again when the tool is newer" { t_cache bash; }
@test "zsh: the cd list is cached, and read again when the tool is newer" { t_cache zsh; }

@test "bash: the directory hooks run at once after a cd (chpwd_functions), before the next command" {
  probe bash 'hook() { echo "hook $PWD"; }' 'chpwd_functions=(hook)' 'pcm cd ok && echo after'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "hook $T/target" ]
  [ "${lines[1]}" = after ]
}

@test "wsm cd completes the space it enters (wsm exec); wsm repo cd does not" {
  export EXECLOG="$T/exec.log"
  probe bash 'try wsm cd ok' 'try wsm repo cd ok' 'try wsm cd -s ok'
  [ "$status" -eq 0 ]
  [ "$output" = "0 $T/target
0 $T/target
0 $T/target" ]
  [ "$(cat "$EXECLOG")" = "exec exec" ]
}

@test "a tool's own function calls core's cd first: agm job cd, ppm cd" {
  probe bash 'try agm job cd ok' 'try ppm cd ok'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "0 $T/target" ]
  [ "${lines[1]}" = "0 $T/target" ]
}

# The binary's side: cli.sh gives a declared cd with no cmd_ function its line and 69
@test "the binary's cd: the shell function is missing, the cd that works, exit 69" {
  cat > "$T/demo" <<EOF
#!/usr/bin/env bash
source "$LIB/cli.sh"
CLI_TOOL=demo CLI_NOUN=thing CLI_DESCRIPTION="demo" CLI_COMMON="list"
cli_group thing "Things"
cli_cmd "thing list" "Things"
cli_cmd "thing path" "A thing's directory" --arg "[thing]" --result text
cli_cmd "thing cd" "Go to a thing's directory" --arg "[thing]"
cli_group place "Places"
cli_cmd "place show" "A place" --arg "place" --result text
cli_cmd "place cd" "Go to a place" --arg "place"
complete_thing() { echo a; }
complete_place() { echo p; }
cmd_list() { :; }
cmd_path() { echo /; }
cmd_place_show() { echo /; }
cli_dispatch "\$@"
EOF
  chmod +x "$T/demo"
  run "$T/demo" cd "a b"
  [ "$status" -eq 69 ]
  [[ "$output" == *'demo cd needs the shell function: open a new shell (zsh: zsrc), or: cd "$(demo path a\ b)"'* ]]
  run "$T/demo" place cd x
  [ "$status" -eq 69 ]
  [[ "$output" == *'cd "$(demo place show x)"'* ]]
  # the schema says what completes each argument (x-anfs-kind)
  run "$T/demo" __schema
  [ "$status" -eq 0 ]
  [ "$(jq -r '.methods[] | select(.name == "demo.thing.cd") | .params[] | select(."x-anfs-param" == "arg") | .schema."x-anfs-kind"' <<< "$output")" = thing ]
}
