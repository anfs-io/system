#!/usr/bin/env bats
# anfs migrate on a whole fake host (anfs-384f5, planet): the kernel's own steps (wsm's spaces,
# agm's jobs, pmm's machines and images, pcm's containers), declared as their package.yml's say,
# run by anfs migrate with core's passes after them. Two organisations' spaces with subspaces and
# links to the sources, a space's clone, a job with worktrees of a source's clone and of the space's
# clone, its scratch and test VM, a library's absolute link into a space, a service's unit, a
# container's volume. Fakes first on PATH for podman, qemu-img and tart; no service, network or
# real VM is reached.
# Run: bats packages/core/tests/migrate-host.bats

unset ANFS_JOB _ANFS_JOB_SAID _ANFS_MIGRATE_MAP _ANFS_MIGRATE_DRY
unset ANFS_RUN ANFS_ACTOR ANFS_SPACE ANFS_EVENT_SPOOL_DIR AI_AGENT $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)

bats_require_minimum_version 1.5.0

setup() {
  local k="$BATS_TEST_DIRNAME/../../.." t p
  K="$(cd -P "$k" && pwd -P)"
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  export HOME="$T/home"
  mkdir -p "$HOME/.config/anfs" "$HOME/.local/bin" "$T/sys"
  export ANFS_LIB="$K/distro/lib/anfs"
  ln -s "$K/distro/bin/anfs" "$HOME/.local/bin/anfs"
  mkdir -p "$HOME/.local/lib/anfs/tools"
  for p in wsm agm pmm pcm; do
    ln -s "$K/packages/$p/home/.local/bin/$p" "$HOME/.local/bin/$p"
    [ ! -d "$K/packages/$p/home/.local/lib/anfs/tools/$p" ] || ln -s "$K/packages/$p/home/.local/lib/anfs/tools/$p" "$HOME/.local/lib/anfs/tools/$p"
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
  unset ANFS_JSON COLUMNS ANFS_CONFIG_HOME ANFS_DATA_HOME ANFS_STATE_HOME ANFS_CACHE_HOME _ANFS_SOURCES_DIR
  unset $(compgen -v | grep -E '^(ANFS_[A-Z]+_[A-Z]+_HOME|PCM_[A-Z_]+|PMM_[A-Z_]+)$')
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
  export XDG_CACHE_HOME="$HOME/.cache" XDG_RUNTIME_DIR="$T/run"
  mkdir -p -m 700 "$XDG_RUNTIME_DIR"
  export ANFS_LOG=off ANFS_EVENT_LOG=off _ANFS_TABLE=tsv _ANFS_MACHINE_DEFAULT= GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export _ANFS_MIGRATE_SERVICES="" PCM_ORG=me PMM_ORG=me _PMM_SOCK_DIR="$T/pmm-sock"
  # the steps as the packages declare them
  _ANFS_MIGRATE_DECLARED=$(for p in wsm agm pmm pcm; do
      yq -o json -I0 "{\"package\": \"anfs/$p\", \"status\": \"installed\", \"value\": .meta.migrate}" "$K/packages/$p/package.yml"
    done | jq -sc .)
  export _ANFS_MIGRATE_DECLARED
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
  printf '<string>%s</string>\n' "$D/spaces/me/tech" > "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
}

@test "the host: -n lists every move; the run moves it and every reference follows; again, nothing" {
  old_host
  run --separate-stderr anfs migrate -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"spaces/me"*"organizations/me/spaces"* && "$output" == *"spaces/o2"*"organizations/o2/spaces"* ]]
  [[ "$output" == *"jobs/j1"*"organizations/me/jobs/j1"* ]]
  [[ "$output" == *"volumes/db"*"organizations/me/containers/db/volumes/db"* ]]
  [ -d "$D/spaces/me/tech" ] && [ -d "$D/jobs/j1/kernel" ] && [ -d "$D/tools/pcm/volumes/db" ]
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  # spaces, the job, its VM and scratch, the container's data
  [ -f "$O/me/spaces/tech/sub/space.yml" ] && [ -f "$O/o2/spaces/web/space.yml" ]
  [ -f "$O/me/jobs/j1/machines/deb/pmm.yml" ] && [ ! -e "$O/me/jobs/j1/vms" ]
  [ "$(cat "$C/organizations/me/jobs/j1/scratch/log")" = s ]
  [ "$(cat "$O/me/containers/db/volumes/db/data/table")" = rows ]
  [ ! -e "$D/spaces" ] && [ ! -e "$D/jobs" ] && [ ! -e "$D/tools/pcm/volumes" ]
  # the image by its definition in the cache, the machine in its organisation on it, its own key
  [ -f "$C/images/anfs/deb/arm64/k1.qcow2" ] && [ -f "$O/me/machines/web1/state.yml" ]
  [ "$(cat "$O/me/machines/web1/disk.qcow2.backing")" = "$C/images/anfs/deb/arm64/k1.qcow2" ]
  [ "$(cat "$(yq -r .sshkey "$O/me/machines/web1/state.yml")")" = priv ]
  [[ "$(yq -r .sshkey "$O/me/machines/web1/state.yml")" == "$O/me/machines/web1/"* ]]
  # nothing names the old places
  ! grep -rq "$D/jobs/\|$D/tools/pmm/\|$D/spaces/" "$O" "$C/images" 2>/dev/null
  [ ! -e "$D/tools/pmm/machines" ] && [ ! -e "$D/tools/pmm/images" ] && [ ! -e "$D/tools/pmm/keys" ]
  # every link resolves, the space's made again from its deeper place
  [ "$(cd -P "$O/me/spaces/tech/kernel" && pwd -P)" = "$(cd -P "$D/sources/me/kernel" && pwd -P)" ]
  [ "$(readlink "$HOME/.local/share/gems/site")" = "$O/me/spaces/tech/site" ]
  # every worktree works, both ends
  [ "$(git -C "$O/me/jobs/j1/kernel" rev-parse --abbrev-ref HEAD)" = j1 ]
  [ "$(git -C "$O/me/jobs/j1/site" rev-parse --abbrev-ref HEAD)" = j1 ]
  [[ "$(git -C "$O/me/spaces/tech/site" worktree list)" == *"$O/me/jobs/j1/site"* ]]
  [[ "$(git -C "$D/sources/me/kernel" worktree list)" != *prunable* ]]
  grep -q "origin: $O/me/spaces/tech/site" "$O/me/jobs/j1/.job.yml"
  grep -qx "<string>$O/me/spaces/tech</string>" "$HOME/Library/LaunchAgents/io.anfs.ui.plist"
  # the tools find them
  [ "$(anfs path show job j1 </dev/null)" = "$O/me/jobs/j1" ]
  run agm job path j1 kernel </dev/null
  [ "$output" = "$O/me/jobs/j1/kernel" ]
  # again: nothing
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *moved* && "$output" != *relinked* && "$output" != *rewritten* ]]
}

@test "the host, its tools' libraries still flat (the merge before the relink): every step's check and plan finds its library; the relink is said" {
  old_host
  local p
  for p in pmm pcm; do
    rm -f "$HOME/.local/lib/anfs/tools/$p"
    # the link an install of the code before weasel (anfs-3bcqh) made, dangling once it is merged
    ln -s "$K/packages/$p/home/.local/lib/$p" "$HOME/.local/lib/$p"
  done
  run --separate-stderr anfs migrate -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output $stderr"; false; }
  [[ "$stderr" != *"libraries not found"* && "$stderr" != *"check failed"* ]] || { echo "$stderr"; false; }
  [[ "$output" == *"~/.local/lib/pmm"*relink*"~/.local/lib/anfs/tools/pmm ("*"/pmm)"* ]] || { echo "$output"; false; }
  [[ "$output" == *"~/.local/lib/pcm"*relink*"~/.local/lib/anfs/tools/pcm ("*"/pcm)"* ]]
  [[ "$output$stderr" == *"relink: ppm install -r -c -s -y"*"/pcm"*"/pmm"* ]]
  # nothing relinked, nothing moved
  [ -L "$HOME/.local/lib/pmm" ] && [ ! -e "$HOME/.local/lib/anfs/tools/pmm" ]
  [ -d "$D/spaces/me/tech" ]
}

@test "the host: refused while a container runs, nothing moved" {
  old_host
  echo db > "$HOME/up"
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 75 ]
  [[ "$stderr" == *"stop: the container db (pcm down db)"* ]]
  [ -d "$D/spaces/me" ] && [ -d "$D/jobs/j1" ] && [ ! -e "$O" ]
}

# The host as the first phase leaves it (planet-1): its machines, containers and images moved, its
# spaces and jobs at their old roots, a machine's record naming its project's file there
interim_host() {
  old_host
  local P="$D/tools/pmm" M="$O/me/machines"
  mkdir -p "$O/me/containers/db/volumes" "$C/images/anfs/deb" "$M"
  mv "$D/tools/pcm/volumes/db" "$O/me/containers/db/volumes/db"
  printf 'definition: anfs/db\n' > "$O/me/containers/db/state.yml"
  mv "$P/images/deb/arm64" "$C/images/anfs/deb/arm64"
  mv "$P/keys/deb" "$C/images/anfs/deb/.key"
  mv "$P/machines/web1" "$M/web1"
  mkdir -p "$M/deb" && mv "$P/machines/deb/m" "$M/deb/m"
  rm -rf "$P/machines" "$P/images" "$P/keys" "$D/tools/pcm/volumes"
  sed -i.bak "s#$P/images/deb/arm64#$C/images/anfs/deb/arm64#; s#$P/keys/deb/id_ed25519#$M/web1/ssh/id_ed25519#" "$M/web1/state.yml"
  rm -f "$M/web1/state.yml.bak"
  printf '%s' "$C/images/anfs/deb/arm64/k1.qcow2" > "$M/web1/disk.qcow2.backing"
  mkdir -p "$M/web1/ssh" && echo priv > "$M/web1/ssh/id_ed25519"
  mkdir -p "$D/spaces/me/tech/lab" "$M/lab/a"
  printf 'machines: {a: {}}\n' > "$D/spaces/me/tech/lab/pmm.yml"
  printf 'image: anfs/deb\nbackend: tart\nfile: %s\nproject: lab\n' "$D/spaces/me/tech/lab/pmm.yml" > "$M/lab/a/state.yml"
}

@test "the host after the first phase: the spaces and jobs move, the machines' records follow; again, nothing" {
  interim_host
  run --separate-stderr anfs migrate -n </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [[ "$output" == *"spaces/me"*"organizations/me/spaces"* && "$output" == *"jobs/j1"*"organizations/me/jobs/j1"* ]]
  [[ "$output" != *"containers/db"*" move "* && "$output" != *"images/anfs/deb"*" move "* ]]
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 0 ] || { echo "$output"; echo "$stderr"; false; }
  [ -f "$O/me/spaces/tech/sub/space.yml" ] && [ -f "$O/me/jobs/j1/machines/deb/pmm.yml" ] && [ ! -e "$D/spaces" ] && [ ! -e "$D/jobs" ]
  # what the first phase moved is where it put it, its records naming the spaces' and jobs' new places
  [ "$(cat "$O/me/containers/db/volumes/db/data/table")" = rows ] && [ -f "$C/images/anfs/deb/arm64/k1.qcow2" ]
  [ "$(yq -r .file "$O/me/machines/lab/a/state.yml")" = "$O/me/spaces/tech/lab/pmm.yml" ]
  [ "$(yq -r .file "$O/me/machines/deb/m/state.yml")" = "$O/me/jobs/j1/machines/deb/pmm.yml" ]
  ! grep -rq "$D/jobs/\|$D/spaces/\|$D/tools/pmm/\|$D/tools/pcm/" "$O" "$C/images" "$HOME/Library/LaunchAgents" 2>/dev/null
  run pmm list --json </dev/null
  [[ "$output" == *web1* ]]
  run --separate-stderr anfs migrate -y </dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *moved* && "$output" != *relinked* && "$output" != *rewritten* ]]
}
