#!/usr/bin/env bats
# Validation rules that need neither podman nor varlock (pcm validate is static; a stub
# where a test of installation validate says so).
# Run: bats packages/pcm/tests/

load helper

setup() {
  pcm_setup
  add_source a
}

# Validate service id $1 in the current shell; the errors are in $output via run
validate() {
  load_sources
  run validate_services "$@"
}

@test "a plain resource is valid" {
  define "$T/src/a/containers" plain
  validate a/plain
  [ "$status" -eq 0 ]
}

@test "variables without an .env.schema are an error" {
  define "$T/src/a/containers" vars 'services:
  app:
    image: ${IMAGE}'
  validate a/vars
  [ "$status" -eq 1 ]
  [[ "$output" == *"uses variables but there is no .env.schema"* ]]
}

@test "volumes: bind under ANFS_PCM_VOLUMES_DIR/<name> is fine, anything else is an error" {
  define "$T/src/a/containers" vols "services:
  app:
    image: docker.io/library/alpine:3
    volumes:
      - $ANFS_PCM_VOLUMES_DIR/vols/data:/data
      - ./conf:/conf:ro
      - named:/named
      - /anon
      - /etc:/host-etc
      - ./rw:/rw"
  validate a/vols
  [ "$status" -eq 1 ]
  [[ "$output" != *"/data"* ]]
  [[ "$output" != *"/conf"* ]]
  [[ "$output" == *"named volume 'named'"* ]]
  [[ "$output" == *"anonymous volume"* ]]
  [[ "$output" == *"'/etc' is outside"* ]]
  [[ "$output" == *"'./rw' is outside"* ]]
}

@test "volumes: the rule uses the name, not the source" {
  define "$T/src/a/containers" pg "services:
  db:
    image: docker.io/library/alpine:3
    volumes:
      - $ANFS_PCM_VOLUMES_DIR/pg:/var/lib/data"
  validate a/pg
  [ "$status" -eq 0 ]
}

@test "depends_on: unknown dependency is an error" {
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [ghost]'
  validate a/app
  [[ "$output" == *"unknown service 'ghost'"* ]]
}

@test "depends_on: the same name twice is an error" {
  add_source b
  define "$T/src/a/containers" db
  define "$T/src/b/containers" db
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on:
  db: {}
  b/db: {}'
  validate a/app
  [[ "$output" == *"depends on 'db' twice"* ]]
}

@test "depends_on: a cycle is an error" {
  define "$T/src/a/containers" one 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [two]'
  define "$T/src/a/containers" two 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [one]'
  validate a/one
  [[ "$output" == *"dependency cycle"* ]]
}

@test "dependencies resolve in the service's own source or a lower one, and dependents are found" {
  add_source b
  define "$T/src/b/containers" db
  define "$_PCM_CONTAINERS_DIR" db
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [db]'
  load_sources
  # local/db is higher than a: the dependency rule (lib/anfs/resolve.sh) passes it by
  [ "$(dep_ids a/app)" = "b/db" ]
  [ "$(service_dependents b/db)" = "a/app" ]
  [ -z "$(service_dependents local/db)" ]
  # a local service may depend on anything below it
  define "$_PCM_CONTAINERS_DIR" mine 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [db]'
  [ "$(dep_ids local/mine)" = "local/db" ]
}

@test "depends_on: a dependency only a higher-priority source has is an error, saying so" {
  add_source b
  define "$T/src/a/containers" db
  define "$T/src/b/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [db]'
  validate b/app
  [ "$status" -eq 1 ]
  [[ "$output" == *"'db' is a/db, above b"* ]]
  define "$T/src/b/containers" app2 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [a/db]'
  validate b/app2
  [ "$status" -eq 1 ]
  [[ "$output" == *"'a/db' is a/db, above b"* ]]
}

@test "dependents are found when the dependency is not the last one listed" {
  define "$T/src/a/containers" db
  define "$T/src/a/containers" cache
  define "$T/src/a/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [db, cache]'
  load_sources
  [ "$(service_dependents a/db)" = "a/app" ]
  [ "$(service_dependents a/cache)" = "a/app" ]
}

@test "up: a host port held by another program refuses with its name; podman's own and a running service's are fine" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:3
    ports:
      - "127.0.0.1:9292:9292"'
  load_sources
  port_holders() { [[ "$1" == 9292 ]] && printf '%s\n' "${HOLDERS[@]}"; }
  HOLDERS=("4242 127.0.0.1 ruby")
  run check_ports_free a/web
  [ "$status" -eq 1 ]
  [[ "$output" == *"not starting web: host port 9292 is in use by ruby (pid 4242)"* ]]
  HOLDERS=("10 * gvproxy" "11 * rootlessport" "12 * pasta.avx2")
  run check_ports_free a/web
  [ "$status" -eq 0 ]
  HOLDERS=("4242 127.0.0.1 ruby")
  project_containers() { echo web_app_1; }
  run check_ports_free a/web
  [ "$status" -eq 0 ]
}

# lsof -Fpcn as it answers: -iTCP:<port> from LSOF_TCP's lines, -iUDP:<port> from LSOF_UDP's
ports_lsof() {
  LSOF_TCP=() LSOF_UDP=()
  lsof() {
    local a
    for a; do
      case "$a" in
        -iTCP:*) printf '%s\n' "${LSOF_TCP[@]}" ;;
        -iUDP:*) printf '%s\n' "${LSOF_UDP[@]}" ;;
      esac
    done
  }
}

@test "service_binds: the address, port and protocol of short and long syntax, IPv6 bracketed or not" {
  define "$T/src/a/containers" binds 'services:
  app:
    image: docker.io/library/alpine:3
    ports:
      - "8080:80"
      - "127.0.0.1:9292:9292"
      - "172.31.1.14:53:53/udp"
      - "[::1]:8443:443"
      - "::1:8444:444/udp"
      - "127.0.0.1::80"
      - "9000"
      - target: 53
        published: 5353
        host_ip: "::1"
        protocol: udp
      - target: 80
        published: "8081"'
  load_sources
  run service_binds a/binds
  [ "$status" -eq 0 ]
  [ "$output" = '* 8080 tcp
127.0.0.1 9292 tcp
172.31.1.14 53 udp
::1 8443 tcp
::1 8444 udp
::1 5353 udp
* 8081 tcp' ] || { echo "$output"; return 1; }
  run service_ports a/binds
  [ "${lines[0]}" = 8080 ] && [ "${#lines[@]}" -eq 7 ]
}

@test "pcm_addrs_clash: a wildcard on either side or the same address clashes; two specific addresses do not" {
  pcm_addrs_clash 172.31.1.14 '*'
  pcm_addrs_clash '*' 172.31.1.11
  pcm_addrs_clash 0.0.0.0 ::1
  pcm_addrs_clash '[::]' 10.0.0.1
  pcm_addrs_clash 172.31.1.14 172.31.1.14
  pcm_addrs_clash ::1 '[::1]'
  pcm_addrs_clash 127.0.0.53 127.0.0.53%lo
  pcm_addrs_clash 127.0.0.1 '[::ffff:127.0.0.1]'
  pcm_addrs_clash fe80::1 '[FE80::1]'
  not pcm_addrs_clash 172.31.1.14 172.31.1.11
  not pcm_addrs_clash ::1 '[::2]'
  not pcm_addrs_clash 127.0.0.1 '[::1]'
}

@test "up: a host port free on its own address starts; a wildcard on either side or the same address refuses" {
  define "$T/src/a/containers" powerdns 'services:
  app:
    image: docker.io/library/alpine:3
    ports:
      - "172.31.1.14:53:53/udp"
      - "172.31.1.14:53:53"'
  load_sources
  ports_lsof
  LSOF_UDP=(p77 cdnsmasq f4 n172.31.1.11:53)
  LSOF_TCP=(p77 cdnsmasq f5 n172.31.1.11:53)
  run check_ports_free a/powerdns
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  LSOF_UDP=(p77 cdnsmasq f4 'n*:53')
  run check_ports_free a/powerdns
  [ "$status" -eq 1 ]
  [[ "$output" == *"not starting powerdns: host port 53/udp is in use by dnsmasq (pid 77)"* ]]
  [[ "$output" != *"host port 53 is"* ]]
  LSOF_UDP=() LSOF_TCP=(p77 cdnsmasq f5 n172.31.1.14:53)
  run check_ports_free a/powerdns
  [ "$status" -eq 1 ]
  [[ "$output" == *"not starting powerdns: host port 53 is in use by dnsmasq (pid 77)"* ]]
  # a client's socket to a remote port 53 holds no port 53 here
  LSOF_TCP=() LSOF_UDP=(p9 cdig f3 'n172.31.1.14:61000->8.8.8.8:53')
  run check_ports_free a/powerdns
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "up: a port published as udp is checked against udp listeners, not tcp ones; a wildcard publish against any address" {
  define "$T/src/a/containers" dns 'services:
  app:
    image: docker.io/library/alpine:3
    ports: ["53:53/udp"]'
  load_sources
  ports_lsof
  LSOF_TCP=(p5 cnamed f3 'n*:53')
  run check_ports_free a/dns
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  LSOF_UDP=(p6 cdnsmasq f4 n127.0.0.1:53)
  run check_ports_free a/dns
  [ "$status" -eq 1 ]
  [[ "$output" == *"host port 53/udp is in use by dnsmasq (pid 6)"* ]]
  [[ "$output" != *"named"* ]]
}

@test "up: IPv6 addresses, from lsof and from ss (Linux): a different one starts, the same or [::] refuses" {
  define "$T/src/a/containers" v6 'services:
  app:
    image: docker.io/library/alpine:3
    ports:
      - "[::1]:8443:443"
      - target: 53
        published: 53
        host_ip: "::1"
        protocol: udp'
  load_sources
  ports_lsof
  LSOF_TCP=(p8 cnginx f3 'n[::2]:8443')
  run check_ports_free a/v6
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  LSOF_TCP=(p8 cnginx f3 'n[::1]:8443')
  run check_ports_free a/v6
  [ "$status" -eq 1 ]
  [[ "$output" == *"host port 8443 is in use by nginx (pid 8)"* ]]

  port_holders() { pcm_holders_ss "$@"; }
  ss() { echo "$*" >> "$T/ss.args"; printf '%s\n' "${SS[@]}"; }
  SS=('UNCONN 0 0 [::2]:53 [::]:* users:(("unbound",pid=31,fd=5))')
  run check_ports_free a/v6
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx -- '-Hlunp sport = :53' "$T/ss.args"
  grep -qx -- '-Hltnp sport = :8443' "$T/ss.args"
  SS=('UNCONN 0 0 [::]:53 [::]:* users:(("unbound",pid=31,fd=5))')
  run check_ports_free a/v6
  [ "$status" -eq 1 ]
  [[ "$output" == *"host port 53/udp is in use by unbound (pid 31)"* ]]
}

@test "port_holders from ss: the local address, the name and pid, and one ss cannot name" {
  ss() { printf '%s\n' "${SS[@]}"; }
  SS=('UNCONN 0 0 127.0.0.53%lo:53 0.0.0.0:* users:(("systemd-resolve",pid=612,fd=13))'
      'UNCONN 0 0 172.31.1.11:53 0.0.0.0:* users:(("dnsmasq",pid=700,fd=4),("dnsmasq",pid=701,fd=4))'
      'UNCONN 0 0 *:53 *:*')
  run pcm_holders_ss 53 udp
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ] || { echo "$output"; return 1; }
  [[ "$output" == *"612 127.0.0.53%lo systemd-resolve"* ]]
  [[ "$output" == *"700 172.31.1.11 dnsmasq"* ]]
  [[ "$output" == *"- * ?"* ]]
  run port_holders 53 sctp
  [ -z "$output" ]
}

@test "container validate: a host port another publishes on another specific address, or for another protocol, is no warning" {
  define "$T/src/a/containers" powerdns 'services:
  app:
    image: docker.io/library/alpine:3
    ports: ["172.31.1.14:53:53/udp", "[::1]:8443:443"]'
  define "$T/src/a/containers" dnsmasq 'services:
  app:
    image: docker.io/library/alpine:3
    ports: ["172.31.1.11:53:53/udp", "53:53", "[::2]:8443:443"]'
  load_sources
  run pcm_validate container a/powerdns
  [ "$status" -eq 0 ]
  [[ "$output" == *"a/powerdns"$'\t'"ports"$'\t'"ok"* ]] || { echo "$output"; return 1; }
  define "$T/src/a/containers" resolver 'services:
  app:
    image: docker.io/library/alpine:3
    ports: ["53:53/udp", "[::1]:8443:443"]'
  load_sources
  run pcm_validate container a/powerdns
  [[ "$output" == *"a/powerdns"$'\t'"ports"$'\t'"warn"$'\t'"host port 53/udp is also published by a/resolver"* ]]
  [[ "$output" == *"host port 8443 is also published by a/resolver"* ]]
  [[ "$output" != *"published by a/dnsmasq"* ]]
}

# --- pcm validate and installed (the validate group's rows) -----------------------------

@test "container validate: a row a rule, ok ones too; a fail exits 1" {
  define "$T/src/a/containers" plain
  define "$T/src/a/containers" bad 'services:
  app:
    image: docker.io/library/alpine:3
    volumes: [named:/data]'
  load_sources
  run pcm_validate container a/plain
  [ "$status" -eq 0 ]
  [[ "$output" == *"a/plain"$'\t'"volumes"$'\t'"ok"$'\t'* ]]
  [[ "$output" == *"a/plain"$'\t'"depends_on"$'\t'"ok"$'\t'* ]]
  run pcm_validate container a/bad
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/bad"$'\t'"volumes"$'\t'"fail"$'\t'"services.app.volumes /data: named volume 'named'"* ]]
}

@test "container validate: static: .env.schema's plain defaults, no varlock; a function's value is up's to check" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:${TAG}
    ports: ["${PORT}:80"]
    volumes:
      - ${DATA}:/data
      - ${PICKED}:/picked'
  printf 'TAG=3\nPORT=8080\nDATA=${ANFS_PCM_VOLUMES_DIR}/web/data\nPICKED=exec('"'"'./where'"'"')\n' > "$T/src/a/containers/web/.env.schema"
  define "$T/src/a/containers" other 'services:
  app:
    image: docker.io/library/alpine:3
    ports: ["8080:80"]'
  varlock() { echo "varlock ran" >&2; return 1; }
  load_sources
  run pcm_validate container a/web
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"varlock ran"* ]]
  [[ "$output" == *"a/web"$'\t'"volumes"$'\t'"ok"* ]]
  [[ "$output" == *"a/web"$'\t'"ports"$'\t'"warn"$'\t'"host port 8080 is also published by a/other"* ]]
}

@test "container validate: .env.schema's shape, and a variable it does not declare" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:${TAG}
    environment:
      A: ${UNDECLARED}
      B: ${WITH:-default}'
  printf '# @defaultRequired=false\nTAG=3\nnot a line\n' > "$T/src/a/containers/web/.env.schema"
  load_sources
  run pcm_validate container a/web
  [ "$status" -eq 1 ]
  [[ "$output" == *"env.schema"$'\t'"fail"$'\t'".env.schema line 3: 'not a line' is not NAME=value"* ]]
  [[ "$output" == *"env.schema"$'\t'"warn"$'\t'"compose.yml uses \${UNDECLARED} with no default"* ]]
  [[ "$output" != *"WITH"* ]]
}

@test "container validate: a checkout's container by its directory; its dependencies resolve beside it" {
  mkdir -p "$T/co/containers"
  define "$T/co/containers" db
  define "$T/co/containers" app 'services:
  app:
    image: docker.io/library/alpine:3' 'version: 0.1.0
depends_on: [db]'
  load_sources
  run pcm_validate container "$T/co/containers/app"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"$T/co/containers/app"$'\t'"depends_on"$'\t'"ok"* ]]
  run pcm_validate container "$T/co/containers/nope"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is no container"* ]]
}

@test "installation validate: the env through varlock; nothing named is what this host has data for" {
  define "$T/src/a/containers" web 'services:
  app:
    image: docker.io/library/alpine:${TAG}'
  echo 'TAG=' > "$T/src/a/containers/web/.env.schema"
  load_sources
  run pcm_validate installed
  [ "$status" -eq 0 ]
  [[ "$output" == *"pcm"$'\t'"installed"$'\t'"skip"* ]]
  varlock() { [[ "$1" == load && "${2:-}" == --format ]] && return 1; echo "TAG is required" >&2; return 1; }
  run pcm_validate installed a/web
  [ "$status" -eq 1 ]
  [[ "$output" == *"a/web"$'\t'"env"$'\t'"fail"$'\t'"env does not pass .env.schema"* ]]
  mkdir -p "$ANFS_PCM_VOLUMES_DIR/web"
  run pcm_validate installed
  [[ "$output" == *"a/web"$'\t'"env"$'\t'"fail"* ]]
}
