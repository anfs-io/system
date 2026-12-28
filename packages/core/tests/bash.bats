#!/usr/bin/env bats
# lib/anfs/bash.sh: the bash floor. An entry point started under an older bash re-execs under one
# that meets the floor, or stops with exit 69. Also checks that the bootstrap set (what runs on a
# vanilla Mac before Homebrew's bash exists) still parses under that older bash.
# Run: bats packages/core/tests/
#
# The re-exec cases need a bash below the floor, which is macOS's /bin/bash; elsewhere they skip.

unset ANFS_JOB ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)  # nor a run's (anfsd) or a harness's (ANFS_TEST_UNSET)

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  LIB="$BATS_TEST_DIRNAME/../../../distro/lib/anfs"
  OLD=/bin/bash
  NEW="$BASH"
  SCRIPT="$BATS_TEST_TMPDIR/probe"
  cat > "$SCRIPT" <<PROBE
#!/bin/bash
source "$LIB/bash.sh"
declare -A floor=([met]=yes)
printf 'bash=%s marker=%s args=' "\${BASH_VERSINFO[0]}.\${BASH_VERSINFO[1]}" "\${ANFS_BASH_REEXEC:-unset}"
printf '<%s>' "\$@"
echo
PROBE
  chmod +x "$SCRIPT"
}

# Skip unless $OLD is a bash below the floor
need_old_bash() {
  [[ -x "$OLD" ]] || skip "no $OLD"
  "$OLD" -c '[ "${BASH_VERSINFO[0]}" -lt 5 ] || { [ "${BASH_VERSINFO[0]}" -eq 5 ] && [ "${BASH_VERSINFO[1]}" -lt 2 ]; }' ||
    skip "$OLD meets the floor"
}

@test "floor met: the script runs where it started, and the marker is cleared for children" {
  ANFS_BASH_REEXEC=/stale run "$NEW" "$SCRIPT" a
  [ "$status" -eq 0 ]
  [[ "$output" == *"marker=unset args=<a>"* ]]
}

@test "older bash: re-execs under one that meets the floor, arguments intact" {
  need_old_bash
  ANFS_BASH_CANDIDATES="/nonexistent/bash:$NEW" run "$OLD" "$SCRIPT" one "two words" ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"marker=unset args=<one><two words><>"* ]]
  [[ "$output" != bash=3.* ]]
}

@test "older bash: a candidate below the floor is passed over" {
  need_old_bash
  ANFS_BASH_CANDIDATES="$OLD:$NEW" run "$OLD" "$SCRIPT"
  [ "$status" -eq 0 ]
  [[ "$output" != bash=3.* ]]
}

@test "older bash, nothing newer: exit 69 and how to get one" {
  need_old_bash
  ANFS_BASH_CANDIDATES="$OLD" run "$OLD" "$SCRIPT"
  [ "$status" -eq 69 ]
  [[ "$output" == *"probe: needs bash 5.2 or newer"* ]]
  [[ "$output" == *"install"* ]]
}

@test "older bash after a re-exec: stops instead of looping" {
  need_old_bash
  ANFS_BASH_REEXEC="$NEW" ANFS_BASH_CANDIDATES="$NEW" run "$OLD" "$SCRIPT"
  [ "$status" -eq 69 ]
  [[ "$output" == *"still runs bash"* ]]
}

# A Homebrew-shaped prefix in the test's dir: <brew>/bin/bash and <brew>/opt/bash/bin/bash, both
# this bash; and a script that sources the floor, prints PATH and runs a child by `env bash`
brew_prefix() {
  BREW="$BATS_TEST_TMPDIR/brew"
  mkdir -p "$BREW/bin" "$BREW/opt/bash/bin"
  ln -sf "$NEW" "$BREW/bin/bash"
  ln -sf "$NEW" "$BREW/opt/bash/bin/bash"
  CHILD="$BATS_TEST_TMPDIR/child"
  printf '#!/usr/bin/env bash\necho "child=${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"\n' > "$CHILD"
  PARENT="$BATS_TEST_TMPDIR/parent"
  printf '#!/bin/bash\nsource "%s/bash.sh"\necho "path=$PATH"\n"%s"\nbash "%s"\n' "$LIB" "$CHILD" "$CHILD" > "$PARENT"
  chmod +x "$CHILD" "$PARENT"
}

@test "older bash: the re-exec puts the formula's directory first on PATH, so children meet the floor" {
  need_old_bash
  brew_prefix
  ANFS_BASH_CANDIDATES="$BREW/bin/bash" run env PATH=/usr/bin:/bin "$OLD" "$PARENT"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "path=$BREW/opt/bash/bin:/usr/bin:/bin" ]]
  [[ "${lines[1]}" != child=3.* && "${lines[1]}" == child=* ]]
  [[ "${lines[2]}" != child=3.* && "${lines[2]}" == child=* ]]
}

@test "macOS: a newer bash started by its path, PATH's bash macOS's: the formula's directory goes first" {
  need_old_bash
  [[ "$OSTYPE" == darwin* ]] || skip "macOS only"
  brew_prefix
  run env PATH=/usr/bin:/bin "$BREW/bin/bash" "$PARENT"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "path=$BREW/opt/bash/bin:/usr/bin:/bin" ]]
  [[ "${lines[1]}" != child=3.* && "${lines[2]}" != child=3.* ]]
}

@test "PATH's first bash meets the floor: PATH is left as it is" {
  brew_prefix
  run env PATH="$BREW/bin:/usr/bin:/bin" "$BREW/bin/bash" "$PARENT"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "path=$BREW/bin:/usr/bin:/bin" ]]
}

@test "a newer bash that is no formula's: no shared bin directory goes first on PATH" {
  brew_prefix
  mkdir -p "$BATS_TEST_TMPDIR/other"
  ln -sf "$NEW" "$BATS_TEST_TMPDIR/other/bash"
  run env PATH=/usr/bin:/bin "$BATS_TEST_TMPDIR/other/bash" "$PARENT"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "path=/usr/bin:/bin" ]]
}

@test "a tool started under the older bash runs" {
  need_old_bash
  mkdir -p "$BATS_TEST_TMPDIR/home/.local/lib"
  export ANFS_LIB="$(cd "$LIB" && pwd)"
  HOME="$BATS_TEST_TMPDIR/home" ANFS_BASH_CANDIDATES="$NEW" run "$OLD" "$REPO/packages/wsm/home/.local/bin/wsm" --version
  [ "$status" -eq 0 ]
  [[ "$output" == wsm\ * ]]
}

@test "every entry point sources the floor before anything else of lib/anfs" {
  local f first n=0
  # core's own: the tools, anything a package of core runs as anfs <name> (anfs-*), pcm's edge
  # providers, pmm's provisioners, the git hook runner and core/anfs's pieces of it
  for f in "$REPO"/packages/{anfs,pcm,pmm,psm,wsm}/home/.local/bin/* "$REPO"/distro/bin/* \
           "$REPO"/packages/*/home/.local/bin/anfs-* \
           "$REPO"/distro/lib/anfs/git-hooks/run \
           "$REPO"/packages/core/home/.local/lib/anfs.d/anfs/hooks/* \
           "$REPO"/packages/pcm/home/.local/lib/pcm/edges/{local,cloudflare-tunnel} \
           "$REPO"/packages/pmm/home/.local/lib/pmm/provisioners/*; do
    [[ -e "$f" ]] || continue
    n=$((n + 1))
    first=$(grep -n 'lib/anfs}\{0,1\}/\|\$ANFS_LIB/\|\$_anfs_lib/' "$f" | grep -v '^[0-9]*:[[:space:]]*#' | grep 'source ' | head -1)
    [[ "$first" == *bash.sh* ]] || { echo "$f: first lib/anfs source is: $first"; return 1; }
  done
  # the seven tools at least
  (( n >= 7 ))
}

@test "the bootstrap set parses under the older bash" {
  need_old_bash
  local f
  for f in install.sh distro/lib/anfs/{bash,job,platform,link,manifest,files}.sh \
           distro/lib/ppm/{core,platform,file,installer}.sh; do
    "$OLD" -n "$REPO/$f" || { echo "$f does not parse under $("$OLD" -c 'echo $BASH_VERSION')"; return 1; }
  done
}

@test "every lib/anfs file parses under the floor" {
  local f n=0
  for f in "$LIB"/*.sh; do
    "$NEW" -n "$f" || { echo "$f does not parse"; return 1; }
    n=$((n + 1))
  done
  # repo.sh among them: sources.sh loads it, so every tool that sources sources.sh does
  [ -f "$LIB/repo.sh" ]
  [ -f "$LIB/config.sh" ]
  (( n >= 15 ))
}

@test "the bootstrap set is what install.sh sources" {
  # If install.sh starts sourcing another library, it joins the set (and the test above)
  run grep -E '^PPM_BOOTSTRAP_LIBS=' "$REPO/install.sh"
  [ "$output" = 'PPM_BOOTSTRAP_LIBS="core.sh platform.sh"' ]
  # and lib/anfs's platform() and os()
  run grep -E '^ANFS_BOOTSTRAP_LIBS=' "$REPO/install.sh"
  [ "$output" = 'ANFS_BOOTSTRAP_LIBS="platform.sh"' ]
}
