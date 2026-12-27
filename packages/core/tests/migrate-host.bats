#!/usr/bin/env bats
# anfs migrate on a whole fake host (anfs-384f5, planet, its first phase): the kernel's own steps
# (pmm's machines and images, pcm's containers), declared as their package.yml's say, run by anfs
# migrate with core's passes after them; the spaces and the jobs stay where they are. Two
# organisations' spaces, a job with worktrees and its test VM, a built image with its key, a
# machine on it, a container's volume, a link and a service's unit naming them. Fakes first on PATH for podman, qemu-img and tart; no service, network or
# real VM is reached.
# Run: bats packages/core/tests/migrate-host.bats

unset ANFS_JOB ANFS_JOB_SAID ANFS_MIGRATE_MAP ANFS_MIGRATE_DRY
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL AI_AGENT $(for _p in ${ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  local k="$BATS_TEST_DIRNAME/../../.." t p
  K="$(cd -P "$k" && pwd -P)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$T/sys"
  export ANFS_LIB="$K/distro/lib/anfs"
  ln -s "$K/distro/bin/anfs" "$HOME/.local/bin/anfs"
  mkdir -p "$HOME/.local/lib"
  for p in pmm pcm; do
    ln -s "$K/packages/$p/home/.local/bin/$p" "$HOME/.local/bin/$p"
    [ ! -d "$K/packages/$p/home/.local/lib/$p" ] || ln -s "$K/packages/$p/home/.local/lib/$p" "$HOME/.local/lib/$p"
  done
  for t in bash git yq jq perl; do ln -s "$(command -v "$t")" "$T/sys/$t"; done
  # the fakes: podman runs what $HOME/up names; qemu-img and tart record what they are asked
  printf '#!/bin/sh\necho "podman $*" >> "$HOME/fakes.log"\n[ -f "$HOME/up" ] && case "$*" in *ps*) cat "$HOME/up" ;; esac\nexit 0\n' > "$T/sys/podman"
  # qemu-img that remembers what a disk stands on (<disk>.backing)
  cat > "$T/sys/qemu-img" <<'EOF'
#!/usr/bin/env bash
echo "qemu-img $*" >> "$HOME/fakes.log"
b="" f=""
case "$1" in
  create|rebase)
    while [[ $# -gt 0 ]]; do case "$1" in -b) b="$2"; shift ;; *.qcow2) f="$1" ;; esac; shift; done
    [[ -e "$f" ]] || : > "$f"; [[ -z "$b" ]] || printf '%s' "$b" > "$f.backing" ;;
  info)
    for f; do :; done
    if [[ -f "$f.backing" ]]; then printf '{"backing-filename": "%s"}\n' "$(cat "$f.backing")"; else echo '{}'; fi ;;
esac
EOF
  printf '#!/bin/sh\necho "tart $*" >> "$HOME/fakes.log"\nexit 0\n' > "$T/sys/tart"
  chmod +x "$T/sys/podman" "$T/sys/qemu-img" "$T/sys/tart"
  export PATH="$HOME/.local/bin:$T/sys:/usr/bin:/bin:/usr/sbin:/sbin"
  [ "$(command -v podman)" = "$T/sys/podman" ] && [ "$(command -v qemu-img)" = "$T/sys/qemu-img" ]
  unset ANFS_JSON COLUMNS ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME ANFS_SOURCES_HOME
  unset $(compgen -v | grep -E '^(ANFS_[A-Z]+_[A-Z]+_HOME|PCM_[A-Z_]+|PMM_[A-Z_]+)$')
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off ANFS_TABLE=tsv ANFS_MACHINE_DEFAULT= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export ANFS_MIGRATE_SERVICES="" PCM_ORG=me PMM_ORG=me PMM_SOCK_DIR="$T/pmm-sock"
  # the steps as the packages declare them
  ANFS_MIGRATE_DECLARED=$(for p in pmm pcm; do
      yq -o json -I0 "{\"package\": \"anfs/$p\", \"status\": \"installed\", \"value\": .meta.migrate}" "$K/packages/$p/package.yml"
    done | jq -sc .)
  export ANFS_MIGRATE_DECLARED
  D="$HOME/.local/share/anfs" C="$HOME/.cache/anfs" O="$HOME/.local/share/anfs/organizations"
}

old_host() {
  printf 'organizations:\n  me: {resolve: auto, priority: 1}\n  o2: {}\n' > "$HOME/.config/anfs/machine.yml"
  git init -q -b main "$D/sources/me/kernel"
  git -C "$D/sources/me/kernel" commit -q --allow-empty -m init
  mkdir -p "$D/spaces/me/tech/sub" "$D/spaces/o2/web"
  printf 'id: meroot0001\n' > "$D/spaces/me/space.yml"
  printf 'id: metech0001\n' > "$D/spaces/me/tech/space.yml"
  printf 'id: mesub00001\n' > "$D/spaces/me/tech/sub/space.yml"
  printf 'id: o2web00001\n' > "$D/spaces/o2/web/space.yml"
  ln -s ../../../sources/me/kernel "$D/spaces/me/tech/kernel"
  git init -q -b main "$D/spaces/me/tech/site"
  git -C "$D/spaces/me/tech/site" commit -q --allow-empty -m init
  git -C "$D/sources/me/kernel" worktree add -q -b j1 "$D/jobs/j1/kernel"
  git -C "$D/spaces/me/tech/site" worktree add -q -b j1 "$D/jobs/j1/site"
  printf 'branch: j1\nnumber: 1\nrepos:\n  - {name: kernel, origin: %s, base: x, main: main}\n  - {name: site, origin: %s, base: x, main: main}\n' \
    "$D/sources/me/kernel" "$D/spaces/me/tech/site" > "$D/jobs/j1/.job.yml"
  mkdir -p "$D/jobs/j1/vms/deb" "$C/jobs/j1/scratch"
  printf 'machines: {deb: {}}\n' > "$D/jobs/j1/vms/deb/pmm.yml"
  echo s > "$C/jobs/j1/scratch/log"
  mkdir -p "$D/tools/pcm/volumes/db/data"
  echo rows > "$D/tools/pcm/volumes/db/data/table"
  # a built image and its key, a machine on it (a qcow2 overlay), the job's VM's machine
  local P="$D/tools/pmm"
  mkdir -p "$P/images/deb/arm64" "$P/keys/deb" "$P/machines/web1" "$P/machines/deb/m"
  printf 'id: anfs/deb\nname: deb\narch: arm64\nbackend: qemu\ncache_key: k1\ndisk: k1.qcow2\n' > "$P/images/deb/arm64/meta.yml"
  : > "$P/images/deb/arm64/k1.qcow2"
  echo priv > "$P/keys/deb/id_ed25519"; echo pub > "$P/keys/deb/id_ed25519.pub"
  printf 'image: anfs/deb\narch: arm64\nbackend: qemu\nkey: k1\nbase: %s\nsshkey: %s\n' "$P/images/deb/arm64/k1.qcow2" \
    "$P/keys/deb/id_ed25519" > "$P/machines/web1/state.yml"
  qemu-img create -q -f qcow2 -b "$P/images/deb/arm64/k1.qcow2" -F qcow2 "$P/machines/web1/disk.qcow2"
  printf 'image: anfs/deb\nbackend: qemu\nfile: %s\nproject: deb\n' "$D/jobs/j1/vms/deb/pmm.yml" > "$P/machines/deb/m/state.yml"
  mkdir -p "$HOME/.local/share/gems" "$HOME/Library/LaunchAgents"
  ln -s "$D/spaces/me/tech/site" "$HOME/.local/share/gems/site"
  ln -s "$D/tools/pcm/volumes/db/data" "$HOME/.local/share/db-data"
  printf '<string>%s</string>\n<string>%s</string>\n' "$D/spaces/me/tech" "$D/tools/pcm/volumes/db/data" > "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
}

@test "the host: -n lists every move; the run moves the machines and containers, every reference follows; again, nothing" {
  old_host
  run --separate-stderr anfs migrate -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"volumes/db"*"organizations/me/containers/db/volumes/db"* ]]
  [[ "$output" == *"images/deb"*"images/anfs/deb"* && "$output" == *"machines/web1"*"organizations/me/machines/web1"* ]]
  [[ "$output" != *"spaces/me"*" move "* && "$output" != *"jobs/j1 move"* ]]
  [ -d "$D/tools/pcm/volumes/db" ] && [ -d "$D/tools/pmm/machines/web1" ] && [ ! -e "$O" ] && [ ! -e "$C/images" ]
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  # the spaces, the job, its VM's project and scratch where they were
  [ -f "$D/spaces/me/tech/sub/space.yml" ] && [ -f "$D/spaces/o2/web/space.yml" ] && [ -d "$D/jobs/j1/kernel" ]
  [ -f "$D/jobs/j1/vms/deb/pmm.yml" ] && [ "$(cat "$C/jobs/j1/scratch/log")" = s ]
  [ ! -e "$O/me/spaces" ] && [ ! -e "$O/me/jobs" ]
  # the container's data
  [ "$(cat "$O/me/containers/db/volumes/db/data/table")" = rows ] && [ ! -e "$D/tools/pcm/volumes" ]
  # the image by its definition in the cache, the machine in its organisation on it, its own key
  [ -f "$C/images/anfs/deb/arm64/k1.qcow2" ] && [ -f "$O/me/machines/web1/state.yml" ]
  [ "$(cat "$O/me/machines/web1/disk.qcow2.backing")" = "$C/images/anfs/deb/arm64/k1.qcow2" ]
  [ "$(cat "$(yq -r .sshkey "$O/me/machines/web1/state.yml")")" = priv ]
  [[ "$(yq -r .sshkey "$O/me/machines/web1/state.yml")" == "$O/me/machines/web1/"* ]]
  # the job's test VM's machine in this host's organisation, its project's file named as it is
  [ "$(yq -r .file "$O/me/machines/deb/m/state.yml")" = "$D/jobs/j1/vms/deb/pmm.yml" ]
  # nothing names the old places
  ! grep -rq "$D/tools/pmm/\|$D/tools/pcm/" "$O" "$C/images" "$HOME/Library/LaunchAgents" 2>/dev/null
  [ ! -e "$D/tools/pmm/machines" ] && [ ! -e "$D/tools/pmm/images" ] && [ ! -e "$D/tools/pmm/keys" ]
  [ "$(readlink "$HOME/.local/share/db-data")" = "$O/me/containers/db/volumes/db/data" ]
  [ "$(readlink "$HOME/.local/share/gems/site")" = "$D/spaces/me/tech/site" ]
  grep -qx "<string>$O/me/containers/db/volumes/db/data</string>" "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
  grep -qx "<string>$D/spaces/me/tech</string>" "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
  # the tools find them
  run pmm list --json </dev/null
  [[ "$output" == *web1* ]]
  [ "$(anfs path show machine me/web1 </dev/null)" = "$O/me/machines/web1" ]
  [ "$(anfs path show job j1 </dev/null)" = "$D/jobs/j1" ]
  # again: nothing
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *moved* && "$output" != *relinked* && "$output" != *rewritten* ]]
}

@test "the host: refused while a container runs, nothing moved" {
  old_host
  echo db > "$HOME/up"
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"stop: the container db (pcm down db)"* ]]
  [ -d "$D/tools/pcm/volumes/db" ] && [ -d "$D/tools/pmm/machines/web1" ] && [ ! -e "$O" ]
}
