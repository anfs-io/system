#!/usr/bin/env bash
# pcm library: the help topics (`pcm help <topic>`, cli.sh's cli_topic): the concepts too
# long for --help (units/cli/06-ux-review, H4). Sourced by bin/pcm and the tests.

cli_topic services "What a <service> is: names, sources, labels, logs"
cli_topic projects "A compose.yml of your own: a project, <project>/<service>"
cli_topic manifest "container.yml: a service's manifest, all of pcm's keys"
cli_topic dependencies "depends_on, and the bind hooks that feed a service"
cli_topic ingress "ingress: a hostname route through the proxy"
cli_topic one-offs "pcm run: a one-off container of a service"
cli_topic configuration ".env.schema, varlock, local.env and fnox"
cli_topic validation "What pcm validate and installed (and so pcm up) check"

topic_services() {
  cat <<'EOF'
A <service> is `name` or `<org>/name`. A plain name resolves to the
highest-priority origin that defines it: local ($_PCM_CONTAINERS_DIR), then
the organisations of the anfs sources in order (all of an organisation's
sources are one namespace). Only one service of a name runs at a time;
`<org>/name` picks which resource. A name in its depends_on resolves
in the service's own source or a lower-priority one (local's: anywhere).

Sources:
  local  $_PCM_CONTAINERS_DIR/<name>/compose.yml (a directory there without
         compose.yml is only settings, local.env, for a <name> defined
         elsewhere)
  anfs   ~/.local/share/anfs/sources/<org>/<source>/containers/<name>/compose.yml
         (every anfs source with a containers/ directory: anfs source list; an
         organisation's default source is its <org>/anfs)

Runtime: every service runs as compose project <name> (a resource's
top-level name: is ignored) and its containers carry the labels io.pcm.id
(source/name), io.pcm.name and io.pcm.source; ps, list, show and remove find
them by those.

Data: a service's is in the organisation that runs it, this host's own:
~/.local/share/anfs/organizations/<org>/containers/<name>/, its volumes/
(what its ${ANFS_PCM_VOLUMES_DIR} is) and state.yml (definition: the address
it runs, anfs/postgres). One organisation runs a shared service; the
others name it by its address.

Logs: `pcm logs <service> [-s NAME] [-f] [--tail N]`, from any shell. Other
compose subcommands work in zsh and bash through the podman wrapper in pcm.sh
(its logs is pcm logs):

  podman compose --pcm restart postgres

What `pcm up` and `pcm down` run (podman compose, varlock, the hooks) goes to
the run's log, ~/.local/state/anfs/runs/; `pcm up -v` shows it.
EOF
}

topic_projects() {
  cat <<'EOF'
Any Compose file is a pcm project: compose.yaml, compose.yml,
docker-compose.yaml or docker-compose.yml in the current directory or the
nearest parent (short of $HOME), or the one -f FILE names before the command
(_PCM_FILE). A pcm resource's own directory (in the catalog, or a
containers/<name>/ with a container.yml) is not a project. pcm init writes a
starter. The file stays plain Compose: pcm's keys are in an optional
container.yml beside it (pcm help manifest), such as

  depends_on: {postgres: {database: myapp}}

and the Compose file:

  name: myapp                     # optional: else the directory's name
  services:
    web: {image: docker.io/library/nginx:alpine, ports: ["8080:80"]}
    cache: {image: docker.io/library/valkey:8, volumes: ["data:/data"]}
  volumes:
    data: {}                      # podman's, myapp_data

The project is its directory's name (Compose's rule: lowercase letters,
digits, _ and -), or its top-level name:. It runs as compose project
<project>, as `podman compose` there would, so either may start or stop it.
Its compose services are <project>/<service>; in the directory and below a
plain name is the file's service first, then the catalog's. With none
named, up, down and validate act on the project; list and ps show only its
services (-a: everything).

Its volumes are its own: named volumes as Compose makes them
(<project>_<name>) and bind mounts where the file says; pcm remove takes the
named ones. Only an anonymous volume is refused. Its variables are Compose's
(.env), or an .env.schema beside the file. Its depends_on may name
anything in the catalog; nothing in the catalog depends on a project.
Snapshots and reset are the catalog's.
EOF
}

topic_manifest() {
  cat <<'EOF'
A service's container.yml beside its compose.yml is its manifest: what it
is and every key of pcm's (compose.yml is plain Compose; pcm validate
refuses an x-pcm in it, saying where the key goes):

  version: 0.1.0
  description: Postgres, shared by the services that need a database
  upstream: docker.io/library/postgres:17   # what it is built from
  license: PostgreSQL
  url: https://www.postgresql.org
  memory: 512m                              # what it needs; also its limit
  depends: [nats, anfsd]                    # packages it needs on the host
  plugins: ui.plugin                        # packages' code it takes (meta: path)
  bind:                                     # what its bind and unbind hooks take,
    settings:                               # and the KEY=VALUE lines bind prints
      database: {type: string, description: Its database, pattern: '^[a-z_]+$'}
      redirect: {type: array, items: {type: string}}   # given more than once
      password: {type: string, sensitive: true}
    outputs:
      URL: {description: Its connection URL, sensitive: true}
  depends_on: {postgres: {database: app}}   # pcm help dependencies
  provides: proxy                           # a role: proxy, edge
  ingress: {service: web, port: 80}         # pcm help ingress
  overrides: [extra.${SETTING}.yml]         # pcm help configuration
  allow_mounts: [${ANFS_PCM_PODMAN_SOCKET}] # pcm help validation
  privileges: {cap_add: "<why>"}            # each elevated compose key
  mounts: [{set: anfs-sources, target: /sources}]
  services: {worker: {optional: true}}      # a compose service's own keys

A container has one; a project (pcm help projects) may. Every key but
version is optional (a project's version too); an unknown one is a
validate fail.
bind: is a service with a bind hook's, required: a setting's words are JSON
Schema's (type: string, integer, boolean or array; description, required,
default, enum, pattern, an extended regular expression; items, an array's;
sensitive), an output's description and sensitive. pcm bind, unbind and up
refuse a setting it does not declare, or a value it does not allow, before
anything starts (a field error); pcm validate checks the hook takes what it
declares, and each dependent's depends_on settings; pcm show --json
gives it as bind.
depends: names packages as a package's depends: does (bare: every layer;
source/name: that one), in its own source or a lower one. pcm up, install and
run have ppm install them first (ppm install --if-missing --by
container:<id>), so whatever it needs from them is there before it starts;
pcm remove lets go of them (each removed once nobody else asks for it).
plugins: is a path under package.yml's meta: (ui.plugin); every installed
package that declares it (meta: {ui: {plugin: ui}}, a directory inside the
package, not home/) has it mounted read-only at /plugins/<source>/<package>,
listed in ANFS_<FIRST>_PLUGINS (_ANFS_UI_PLUGINS); pcm show lists them, and
validate errors on one whose directory is missing. A package installed or
removed takes pcm up again.
memory: is each of its containers' limit whatever compose says (a different
mem_limit is an error), and `pcm up` checks there is room for it: on Linux in
the host's available memory, on macOS in the podman machine beside what
already runs. A machine with nothing running is resized to fit (plus
ANFS_PCM_MACHINE_HEADROOM MiB, default 1024); with something running pcm refuses,
naming what a resize would stop: `pcm machine resize [size]` does it. Nothing
shrinks the machine.
EOF
}

topic_dependencies() {
  cat <<'EOF'
A service's container.yml may declare other pcm services it needs:

  depends_on:
    postgres:
      database: glitchtip

`pcm up` starts any that aren't running, waits for them to be healthy,
attaches the service to the shared network and runs the dependency's
`bind` hook (if present) with the settings as key=value args. Each
KEY=VALUE line the hook prints is exported to the service's compose as
ANFS_PCM_<DEP>_<KEY>, e.g. ANFS_PCM_POSTGRES_URL. A value already set in the
environment wins. `pcm remove` runs the dependency's `unbind` hook (if
present) with the same settings; `pcm down` does not: a stopped service
keeps its data and its credentials.

The hooks are executable files beside the dependency's compose.yml, `bind`
and `unbind` (service binding, as Cloud Foundry and Kubernetes say it).
Until pcm 0.11 they were `provision` and `deprovision`: a resource that
still has one fails validate, naming the new file.

Binding a consumer outside pcm (an app run on the host):

  pcm bind postgres --as partitia/shop database=shop    # URL=... HOST=...
  pcm unbind postgres --as partitia/shop database=shop

bind starts the service if it is not running (as `pcm up` does), waits
for it to be healthy and runs its bind hook as up does for a dependent:
under varlock, with ANFS_PCM_DEPENDENT set to the --as name (default: external)
and the key=value args as its settings. stdout is only the hook's KEY=VALUE
lines (--json: one object); they are secrets, so only their names are
logged. The args are the command line, which the log records: settings, not
secrets. unbind never starts the service: when it is not running, what it
bound is left in place and it exits 1. Either exits 1 with no hook.

Versions and upgrades. A dependent says which versions of a service it
supports in its container.yml:

  requires: {postgres: "17-18", valkey: "7-"}

pcm upgrade -n lists each service whose image tag (${X_TAG}) has a newer
one in its registry; pcm upgrade <service> installs the newest every
dependent allows (pulls, stops, backs up the volume, pins X_TAG in its
local.env, runs its `upgrade` hook, starts it; on a failure, puts the
backup and the old pin back). The hooks, beside compose.yml:
`upgrade <old-tag> <new-tag>` carries the data over (a new major is refused
without one) and `upgrade_check` says, read-only, what it would do (pcm
upgrade -n prints it). Dependents must be stopped first.
EOF
}

topic_ingress() {
  cat <<'EOF'
A service may declare a hostname route instead of (or as well as) a host
port:

  ingress:                 # container.yml
    service: server        # compose service (default: the only one)
    port: 3000             # its container port
    healthcheck: /healthz  # default /up
    hosts: ${APP_HOSTS}    # default <name>.$ANFS_PCM_INGRESS_DOMAIN (localhost)

It is routed by the active proxy: the resource whose container.yml says
`provides: proxy`, or the one ANFS_PCM_PROXY names when several do. The service implicitly
depends on it, so `pcm up` starts the proxy first. The proxy's `labels` hook
gets the ingress as key=value args and prints the labels pcm sets on the
container; its `bind` hook prints the URL, exported as ANFS_PCM_INGRESS_URL.
EOF
}

topic_one_offs() {
  cat <<'EOF'
`pcm run <service> [--] <cmd>...` runs a command in a new container of the
service, as `podman compose run` does: its image, env (with local.env),
network, mounts and labels, plus io.pcm.oneoff=true. It is removed on exit
unless --keep. list, exec, shell and snapshot leave one-offs out; ps shows
them (<name>-run-<hex>), show names the kept ones, remove and implode delete
them. There is no `pcm run <image>`: for a throwaway run of a stock image,
plain `podman run --rm <image>` is the right tool, not a way around pcm.
EOF
}

topic_configuration() {
  cat <<'EOF'
A service's .env.schema declares every variable its compose.yml uses, with
types and defaults. pcm runs compose and the bind hooks through `varlock
run` from the service directory, so values resolve as environment > .env >
.env.schema defaults, and invalid values stop the command.

Put this machine's overrides in $_PCM_CONTAINERS_DIR/<name>/local.env
(KEY=VALUE lines), not next to the schema in a clone: they apply to whichever
source's resource of <name> runs. They are exported before varlock runs,
below anything already in the environment. What pcm records for a service
(the tunnel token, postgres's role passwords) is
$ANFS_PCM_STATE_HOME/containers/<name>/state.env, read below local.env.

If fnox is installed and a fnox.toml is in the service directory or
$ANFS_PCM_CONFIG_HOME, the call is wrapped in `fnox exec` so its secrets are in
the environment first.

A setting that changes what compose runs, not only a value (a published
port that must go, not be set), picks an override file (container.yml):

  overrides:
    - grafana-socket.${GRAFANA_SOCKET}.yml

Each is a compose file beside compose.yml, its name expanded with the
service's env as above, merged after compose.yml (and before pcm's own
override) by every up, run and down. It holds services: alone, of
compose.yml's services, without image or build. Compose merges by adding
and cannot take a key away: what only one value has (the port) goes in
that value's file, not in compose.yml.

A compose service that may fail without failing its resource is optional,
by its name under container.yml's services:

  services:
    snapshots:
      optional: true

up starts the others first, then it alone: its failure is a warning, and
its health is not waited for. pcm up <name> --service <svc> starts only
the compose services named (an optional one named is then required).
EOF
}

topic_validation() {
  cat <<'EOF'
pcm validate [svc|DIR...]: the definition alone (static: no
varlock, .env or podman), a row each: THING RULE STATUS DETAIL. A DIR is
a checkout's container (/, ., ~). Rules:

fail      no container.yml (a project's is optional), or an x-pcm left in
          compose.yml (its keys are container.yml's)
          no .env.schema when compose.yml or container.yml uses variables,
          or a schema line that is not NAME=value
          volumes that aren't bind mounts under ${ANFS_PCM_VOLUMES_DIR}/<service>/
          (read-only :ro mounts from the service directory are allowed);
          unknown or cyclic depends_on; an unknown provides: role; an
          ingress with a bad service, port, healthcheck or host, or with no
          single proxy (or one without a labels hook)
          an overrides file that is missing, not beside compose.yml, or
          holds more than services: of compose.yml's (no image, build)
          a services: entry compose.yml lacks, a key but optional, an
          optional that is not true or false, a service not optional that
          depends_on one that is
warn      a variable compose.yml uses with no default that .env.schema
          does not declare; host ports also published by another pcm
          service; an ingress host also routed to another service; a
          top-level name: other than the service name

pcm installation validate [svc...]: what this host has for it, the same rows:
its env passes .env.schema (varlock loads .env); its allowed mounts exist;
its pulled images' VOLUMEs are mounted (warn); its edges' providers pass
their check. up and run check both first, and refuse on a fail.

Other host paths must be listed in the service's container.yml, and must
exist:

  allow_mounts:
    - ${ANFS_PCM_PODMAN_SOCKET}

ANFS_PCM_PODMAN_SOCKET is set to the podman API socket (inside the podman machine
VM on macOS) for services that reference it.
EOF
}
