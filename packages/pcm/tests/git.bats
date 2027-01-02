#!/usr/bin/env bats
# pcm git diff (core's git group, lib/anfs/git.sh; pcm's lib/anfs/tools/pcm/git.sh): the containers a range
# changed that run here, and what each needs (down and up; down for one removed), as ppm git diff
# says which packages need an install (anfs-cmkek). pcm runs as a command, its kinds its own
# package.yml's; podman is a stub that says which run.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/git.bats </dev/null

load helper

setup() {
  pcm_setup
  export ANFS_LIB ANFS_PCM_LIB_HOME
  # its real path: the kinds register reads <package>/package.yml beside it (kinds.sh)
  PCM="$(cd "$PCM_PKG" && pwd -P)/home/.local/bin/pcm"
  mkdir -p "$T/bin"
  # podman ps: the containers pcm made, from $T/ps.json
  cat > "$T/bin/podman" <<'SH'
#!/usr/bin/env bash
case "$1" in
  ps) cat "${PS_JSON:-/dev/null}" 2>/dev/null; exit 0 ;;
  network|volume) [[ "$2" == ls ]]; exit ;;
  *) exit 1 ;;
esac
SH
  chmod +x "$T/bin/podman"
  export PATH="$T/bin:$PATH" PS_JSON="$T/ps.json"
  local n
  printf '[' > "$T/ps.json"
  for n in web db; do
    printf '%s{"Id":"%s1","Names":["%s-app-1"],"State":"running","Labels":{"%s":"a/%s"},"Status":"Up"}' \
      "$([ "$n" = web ] || echo ,)" "$n" "$n" "$PCM_LABEL_ID" "$n" >> "$T/ps.json"
  done
  printf ',{"Id":"c1","Names":["cache-app-1"],"State":"exited","Labels":{"%s":"a/cache"},"Status":"Exited"}]' "$PCM_LABEL_ID" >> "$T/ps.json"
  R="$T/repo"
  git init -q -b main "$R"
  for n in web db cache idle; do define "$R/containers" "$n"; done
  echo x > "$R/README.md"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t commit -qm base
  git -C "$R" switch -q -c work
  echo "# web" >> "$R/containers/web/compose.yml"
  echo "# cache" >> "$R/containers/cache/compose.yml"
  echo "# idle" >> "$R/containers/idle/compose.yml"
  git -C "$R" rm -rq containers/db
  echo y >> "$R/README.md"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t commit -qm work
}

@test "git diff: each running container the range changed needs down and up; one removed, down; one not running is left out" {
  run "$PCM" git diff --repo "$R" main..work --json
  [ "$status" -eq 0 ]
  [ "$(jq -c '[.[] | [.container, .status, .note, .files]]' <<< "$output")" = \
    '[["db","down","the range removes it: pcm down db",2],["web","down and up","running: pcm down web && pcm up web",1]]' ]
  run "$PCM" git diff --repo "$R" main..work
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "web	down and up	running: pcm down web && pcm up web" ]
  # nothing that runs: none (a terminal is told so)
  run "$PCM" git diff --repo "$R" work..work --json
  [ "$status" -eq 0 ] && [ "$output" = "[]" ]
  run "$PCM" git diff --repo "$R" main
  [ "$status" -eq 64 ]
  [ "$("$PCM" __grant git diff main..work | tr '\0' ' ')" = "read git diff " ]
}
