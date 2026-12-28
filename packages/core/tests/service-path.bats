#!/usr/bin/env bats
# lib/anfs/paths.sh's anfs_service_path (anfs-k61py, task 1): the PATH the services' units are
# written with is a fixed one (the package root's bin, ~/.local/bin, the installed anfs's bin,
# Homebrew's, the system's) or the setting ANFS_SERVICE_PATH, then what installed packages
# declare (meta: service_path, from ppm list --meta service_path); never the installing shell's
# PATH. A temp HOME with its XDG homes inside; ppm is a stub in a distro tree of the test's own.
# Run: bats packages/core/tests/service-path.bats </dev/null

load not

unset ANFS_JOB _ANFS_JOB_SAID ANFS_SERVICE_PATH _ANFS_SERVICE_PATH_DECLARED ANFS_PACKAGE_ROOT HOMEBREW_PREFIX
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" \
    XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  unset ANFS_STATE_HOME ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_CACHE_HOME
  export ANFS_LOG=off ANFS_EVENT_LOG=off
  mkdir -p "$HOME/.config/anfs" "$T/distro/bin" "$T/distro/lib"
  ln -s "$REPO/distro/lib/anfs" "$T/distro/lib/anfs"
  export ANFS_LIB="$T/distro/lib/anfs"
  # ppm list --meta service_path --json: $T/declared, or nothing
  cat > "$T/distro/bin/ppm" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == "list --meta service_path --json" ]] || exit 64
cat "$T/declared" 2>/dev/null || echo '[]'
STUB
  chmod +x "$T/distro/bin/ppm"
  export T
}

# anfs_service_path, printed, run under a PATH no service should get
spath() {
  PATH="/the/shell/mise/installs:$HOME/.agent/rm-guard/abc:$PATH" bash -c 'source "$ANFS_LIB/paths.sh"; anfs_service_path; printf "%s\n" "$REPLY"'
}

@test "the fixed PATH: ~/.local/bin, anfs's bin, the system's; nothing of the installing shell's" {
  run spath
  [ "$status" -eq 0 ]
  [[ "$output" == "$HOME/.local/bin:$T/distro/bin:"* ]]
  [[ "$output" == *":/usr/bin:/bin:/usr/sbin:/sbin" ]]
  [[ "$output" != *"/the/shell"* && "$output" != *rm-guard* ]]
}

@test "Homebrew's bin and sbin from HOMEBREW_PREFIX, before the system's" {
  mkdir -p "$T/brew/bin"
  HOMEBREW_PREFIX="$T/brew" run spath
  [[ "$output" == *":$T/brew/bin:$T/brew/sbin:/usr/local/bin:/usr/bin:"* ]]
}

@test "the package root's bin first when it is not the home's" {
  printf 'ANFS_PACKAGE_ROOT=%s\n' "$T/root" > "$HOME/.config/anfs/anfs.local.env"
  run spath
  [[ "$output" == "$T/root/.local/bin:$HOME/.local/bin:"* ]]
}

@test "what installed packages declare comes after it (~ is the home), each directory once" {
  cat > "$T/declared" <<'JSON'
[{"package":"acme/harness-a","status":"installed","value":"[\"~/.local/share/mise/shims\"]"},
 {"package":"acme/harness-b","status":"installed","value":"[\"~/.local/share/mise/shims\", \"/opt/x/bin\"]"},
 {"package":"anfs/gone","status":"gone","value":"[\"/nope\"]"}]
JSON
  run spath
  [[ "$output" == *":/sbin:$HOME/.local/share/mise/shims:/opt/x/bin" ]]
  [[ "$output" != */nope* ]]
}

@test "the setting ANFS_SERVICE_PATH replaces the fixed one; the declared still follow" {
  printf 'ANFS_SERVICE_PATH=/a/bin:/b/bin\n' > "$HOME/.config/anfs/anfs.local.env"
  printf '[{"package":"acme/harness-a","status":"installed","value":"[\\"/opt/x/bin\\"]"}]\n' > "$T/declared"
  run spath
  [ "$output" = "/a/bin:/b/bin:/opt/x/bin" ]
}

@test "no ppm: the fixed PATH alone" {
  rm -f "$T/distro/bin/ppm"
  run spath
  [ "$status" -eq 0 ]
  [[ "$output" == "$HOME/.local/bin:$T/distro/bin:"*":/sbin" ]]
}
