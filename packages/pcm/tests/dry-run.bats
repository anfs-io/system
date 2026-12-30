#!/usr/bin/env bats
# -n, --dry-run on what changes the machine (lib/anfs/tools/pcm/plan.sh; core AGENTS.md, "Every change to the
# machine is shown and reversible"): install, up, build, down, bind, unbind, snapshot create and
# remove, reset, machine resize print the plan and change nothing; without -y the plan comes
# before the question. podman, ppm and varlock are fakes on PATH that record every call: under -n
# only reads (ps, inspect, machine list, images, network exists...) are made, and no file under
# the test's directories changes.
# Run: ANFS_TESTS_PMM_PCM=1 bats packages/pcm/tests/dry-run.bats

load helper

setup() {
  pcm_setup
  unset -f podman  # the helper's stub: the fake on PATH answers here
  REC="$T/rec"
  mkdir -p "$REC" "$T/bin"
  CALLS="$REC/calls" FAKE_PS="$REC/ps" FAKE_MACHINE="$REC/machine"
  export CALLS FAKE_PS FAKE_MACHINE
  : > "$CALLS"
  : > "$FAKE_PS"
  # podman: answers the reads from $FAKE_PS ("<pcm name> <container> <compose service> <state>"
  # lines) and $FAKE_MACHINE ("<MiB> <state>"); anything else is recorded and fails
  cat > "$T/bin/podman" <<'EOF'
#!/usr/bin/env bash
echo "podman $*" >> "$CALLS"
names() {
  local want="" svc="" all=false a n c s st
  for a in "$@"; do
    case "$a" in
      -a) all=true ;;
      label=io.pcm.name=*) want=${a#label=io.pcm.name=} ;;
      label=com.docker.compose.service=*) svc=${a#label=com.docker.compose.service=} ;;
    esac
  done
  while read -r n c s st; do
    [[ -n "$n" ]] || continue
    [[ -z "$want" || "$n" == "$want" ]] || continue
    [[ -z "$svc" || "$s" == "$svc" ]] || continue
    $all || [[ "$st" == running ]] || continue
    echo "$c"
  done < "$FAKE_PS"
}
case "$1" in
  ps) names "$@" ;;
  machine)
    case "$2" in
      list) [[ ! -f "$FAKE_MACHINE" ]] || echo podman-machine-default ;;
      inspect) read -r mem st < "$FAKE_MACHINE"; if [[ "$*" == *Memory* ]]; then echo "$mem"; else echo "$st"; fi ;;
      *) exit 1 ;;
    esac ;;
  info) [[ -f "$FAKE_MACHINE" ]] && read -r mem st < "$FAKE_MACHINE" && [[ "$st" == running ]] ;;
  images) [[ "$*" != *"io.pcm.snapshot=db/s1"* ]] || echo localhost/pcm-snapshot/db-db:s1 ;;
  inspect) exit 0 ;;
  network|volume) [[ "$2" == ls ]] ;;
  *) exit 1 ;;
esac
EOF
  # ppm: list is empty; install -n prints its own plan
  cat > "$T/bin/ppm" <<'EOF'
#!/usr/bin/env bash
echo "ppm $*" >> "$CALLS"
case "$1" in
  list) echo "[]" ;;
  install) [[ " $* " != *" -n "* ]] || echo "ppm's plan: $*" ;;
esac
EOF
  cat > "$T/bin/varlock" <<'EOF'
#!/usr/bin/env bash
echo "varlock $*" >> "$CALLS"
[[ "$1" == load ]]
EOF
  chmod +x "$T/bin/"*
  PATH="$T/bin:$PATH"
  OSTYPE=linux-gnu
  ANFS_PCM_ATTACHED_SERVICES=""

  add_source a
  # db: data in a bind mount under its volumes, a bind hook
  define "$T/src/a/containers" db 'services:
  db:
    image: docker.io/library/postgres:17
    volumes:
      - ${ANFS_PCM_VOLUMES_DIR}/db/data:/var/lib/postgresql/data'
  printf '#!/usr/bin/env bash\necho URL=postgres://db\n' > "$T/src/a/containers/db/bind"
  printf '#!/usr/bin/env bash\ntrue\n' > "$T/src/a/containers/db/unbind"
  chmod +x "$T/src/a/containers/db/bind" "$T/src/a/containers/db/unbind"
  printf '# @type=string\nPOSTGRES_DB=db\n' > "$T/src/a/containers/db/.env.schema"
  printf 'version: 0.1.0\nbind:\n  settings: {database: {type: string}}\n  outputs: {URL: {sensitive: true}}\n' \
    > "$T/src/a/containers/db/container.yml"
  # app: depends on db and on a package (container.yml depends:); builds its image
  define "$T/src/a/containers" app 'x-pcm:
  depends_on:
    db:
      database: app
services:
  app:
    build: .
    image: localhost/app:dev'
  printf 'version: 0.1.0\ndepends: [nats]\n' > "$T/src/a/containers/app/container.yml"
  mkdir -p "$T/src/a/packages/nats"
  echo "version: 0.1.0" > "$T/src/a/packages/nats/package.yml"
  load_sources
  pcm_hv_support() { echo 1; }
}

# Every file under the test's directory but the fakes' records
tree() { find "$T" -path "$REC" -prune -o -print | LC_ALL=C sort; }

# No call that changes anything: only reads were made
only_reads() {
  not grep -E '^podman (compose|rm|rmi|commit|run|start|stop|create|exec|healthcheck|machine (init|start|stop|set)|network (create|rm)|pod rm|volume rm)' "$CALLS"
  not grep -E '^ppm (install|remove)' < <(grep -v -- ' -n ' "$CALLS")
  not grep -E '^varlock run' "$CALLS"
}

@test "up -n: the podman machine, the package (ppm's own plan), the network, the directory, each start and bind hook; nothing changed" {
  OSTYPE=darwin24
  ANFS_PCM_ATTACHED_SERVICES=db
  local before
  before=$(tree)
  run cli_run up -n app
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm up app; nothing is changed (-n):"* ]]
  [[ "$output" == *"create    the podman machine (none yet"* ]]
  [[ "$output" == *"start     the podman machine"* ]]
  [[ "$output" == *"install   nats for a/app (its container.yml depends: on nats; claimed container:a/app): ppm's plan:"*"ppm's plan: install -n --if-missing --by container:a/app nats"* ]]
  [[ "$output" == *"create    network dev-net"* ]]
  [[ "$output" == *"mkdir     "*"/volumes/db/data (db's bind mount /var/lib/postgresql/data)"* ]]
  [[ "$output" == *"start     a/db (a/app depends on it: podman compose up -d)"* ]]
  [[ "$output" == *"bind      a/db for a/app, once healthy (its bind hook: database=app)"* ]]
  [[ "$output" == *"build     localhost/app:dev (a/app's build:, not built yet)"* ]]
  [[ "$output" == *"create    a/app: its containers, started (podman compose up -d)"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ "$(tree)" = "$before" ]
  only_reads
  grep -q "^ppm install -n --if-missing --by container:a/app nats" "$CALLS"

  # a running db is kept, and its hook still binds; the long form is the same
  echo "db db_db_1 db running" > "$FAKE_PS"
  echo "4096 running" > "$FAKE_MACHINE"
  : > "$CALLS"
  run cli_run up --dry-run app
  [ "$status" -eq 0 ]
  [[ "$output" == *"keep      a/db (running; a/app depends on it)"* ]]
  [[ "$output" == *"bind      a/db for a/app"* ]]
  [[ "$output" != *"podman machine"* ]]
  [ "$(tree)" = "$before" ]
  only_reads
}

@test "install -n: up's plan for each; a whole source/ without -y: the plan, then the question" {
  local before
  before=$(tree)
  run cli_run install -n a/
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm install a/; nothing is changed (-n):"* ]]
  # app first (pcm list's order): db starts as its dependency, and is not started twice
  [[ "$output" == *"start     a/db (a/app depends on it"*"create    a/app: its containers, started"*"up        a/db (started above, as a dependency"* ]]
  [ "$(grep -c "mkdir" <<< "$output")" -eq 1 ]
  [ "$(grep -c "Nothing is changed (-n)" <<< "$output")" -eq 1 ]
  run cli_run install a/ </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pcm install a/ will:"*"start     a/db"*"pass -y"* ]]
  [ "$(tree)" = "$before" ]
  only_reads
}

@test "build -n: each image it would build; a service with none is skipped" {
  local before
  before=$(tree)
  run cli_run build -n app db
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm build app db; nothing is changed (-n):"* ]]
  [[ "$output" == *"build     localhost/app:dev (a/app's build:; podman compose build)"* ]]
  [[ "$output" == *"skip      a/db (nothing to build: its images are pulled)"* ]]
  [ "$(tree)" = "$before" ]
  only_reads
}

@test "down -n: what stops, dependents first under -f; refused without it, as the real one" {
  printf 'db db_db_1 db running\napp app_app_1 app running\n' > "$FAKE_PS"
  local before
  before=$(tree)
  run cli_run down -n db
  [ "$status" -eq 1 ]
  [[ "$output" == *"running services depend on it: a/app"* ]]
  run cli_run down -n -f db
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"stop      a/app (running, and it depends on what is stopped: --force)"*"stop      a/db: its containers removed, its data kept"* ]]
  [[ "$output" == *"Nothing is changed (-n)" ]]
  [ "$(tree)" = "$before" ]
  only_reads
}

@test "bind -n: up's plan when it is not running, then the hook; unbind -n: the hook" {
  local before
  before=$(tree)
  run cli_run bind -n db --as shop database=shop
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm bind a/db --as shop database=shop; nothing is changed (-n):"* ]]
  [[ "$output" == *"create    a/db: its containers, started"*"bind      a/db for shop, once healthy (its bind hook: database=shop)"* ]]
  [[ "$output" != *"URL="* ]]
  # unbind: not running is the real one's refusal; running, its hook
  run cli_run unbind -n db --as shop
  [ "$status" -eq 1 ]
  echo "db db_db_1 db running" > "$FAKE_PS"
  run cli_run unbind -n db --as shop
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"unbind    a/db for shop (its unbind hook): what it bound is taken away"* ]]
  [ "$(tree)" = "$before" ]
  only_reads
}

@test "snapshot create -n, snapshot remove -n, reset -n: the plan, nothing changed; without -y the plan before the question" {
  echo "db db_db_1 db running" > "$FAKE_PS"
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/db/data"
  echo rows > "$ANFS_PCM_VOLUMES_DIR/db/data/table"
  local dir before
  dir=$(_snapshot_dir a/db)
  mkdir -p "$dir" "$ANFS_PCM_DATA_HOME/snapshots/db/s1"
  echo "db localhost/pcm-snapshot/db-db:s1" > "$dir/s1"
  before=$(tree)

  run cli_run "snapshot create" -n db s2
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm snapshot create a/db s2; nothing is changed (-n):"* ]]
  [[ "$output" == *"commit    db_db_1 -> localhost/pcm-snapshot/db-db:s2"* ]]
  [[ "$output" == *"copy      "*"/volumes/db -> "*"/snapshots/db/s2 (its data"* ]]
  [[ "$output" == *"write     "*"/snapshots/db/s2 (the snapshot's record"* ]]
  run cli_run "snapshot create" db s1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pcm snapshot create a/db s1 will:"*"replace   snapshot s1 of a/db"*"pass -y"* ]]

  run cli_run "snapshot remove" -n db s1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"delete    image localhost/pcm-snapshot/db-db:s1"*"delete    "*"/snapshots/db/s1 (its data, as it was)"*"delete    "*"/snapshots/db/s1 (the snapshot's record)"* ]]
  run cli_run "snapshot remove" db s1 </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pcm snapshot remove a/db s1 will:"*"delete    image"* ]]

  run cli_run reset -n db s1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm reset a/db s1; nothing is changed (-n):"* ]]
  [[ "$output" == *"stop      a/db: its containers removed"*"delete    "*"/volumes/db (its data"*"copy      "*"/snapshots/db/s1 -> "*"/volumes/db (snapshot s1's data)"*"write     "*"/active (s1"*"create    a/db: its containers, again, started"* ]]
  [ "$(grep -c "Nothing is changed (-n)" <<< "$output")" -eq 1 ]
  run cli_run reset db </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"pcm reset a/db will:"*"delete    "*"/volumes/db"*"pass -y"* ]]

  [ "$(tree)" = "$before" ]
  only_reads
}

@test "machine resize -n: the stop (and what stops with it), the size, the start; without -y the plan before the question" {
  OSTYPE=darwin24
  echo "2048 running" > "$FAKE_MACHINE"
  echo "db db_db_1 db running" > "$FAKE_PS"
  local before
  before=$(tree)
  run cli_run "machine resize" -n 4g
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Plan for pcm machine resize 4G; nothing is changed (-n):"* ]]
  [[ "$output" == *"stop      the podman machine (running): these containers stop with it: db_db_1"*"set       the podman machine's memory to "*"start     the podman machine"* ]]
  run cli_run "machine resize" 4g </dev/null
  [ "$status" -eq 77 ]
  [[ "$output" == *"will:"*"stop      the podman machine"*"pass -y"* ]]
  [ "$(tree)" = "$before" ]
  only_reads
}
