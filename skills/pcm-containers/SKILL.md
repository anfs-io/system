---
name: pcm-containers
description: Create or edit pcm (Personal Container Manager) container resources — the compose.yml, container.yml, .env.schema, optional bind and upgrade hooks and README in an anfs source (a repo's containers/<name>/, or ~/.config/anfs/tools/pcm/containers/<name>/). Use when the user wants to add a new container/service to pcm, wire one service to another (container.yml's depends_on, e.g. "give it a postgres database"), write or fix an .env.schema, or make `pcm validate` pass.
---

# pcm container resources

pcm runs podman compose projects on a dev machine. Each **container resource** is one
directory; pcm's CLI calls it a *service* (`pcm up <service>`). One resource can hold
several compose services (twenty runs `server` and `worker`).

## Shared infrastructure: use it, never bundle it

This is why pcm exists: one of each infrastructure service per machine, not one per app.

- **A service that needs a database or a key-value store uses the shared pcm ones**, through
  container.yml's `depends_on`: `postgres: {database: <name>}` (its own database and a login role of its
  own that owns it, from postgres's `bind`; never the superuser) and `valkey: {}` (its own
  logical db, from valkey's `bind`); it reads the `ANFS_PCM_POSTGRES_*` and `ANFS_PCM_VALKEY_*` values
  bind injects, and only those (no user or password of its own for them). An extension its
  migrations cannot create as a database owner (an untrusted one, e.g. `amcheck`) goes in
  `extensions=` for bind to create. Never its own Postgres, Redis or Valkey compose service,
  and never one bundled in its image.
- **Turn the bundled ones off.** Leave the upstream compose file's `postgres`/`redis` services out.
  An all-in-one ("omnibus") image that starts its own database or Redis inside has a setting
  for it: find it in the upstream's docs for an external database and an external Redis (an
  `enable = false` in its config, an `EXTERNAL_*`/`*_HOST` variable), set it, and point the app's
  connection settings at the injected values.
- **The same for the other shared infrastructure** the sources hold (`pcm list`): ingress and
  TLS through the proxy (container.yml's `ingress`, traefik), not an image's own Let's Encrypt or a second
  proxy; traces to `telemetry` (OTLP), not a bundled Prometheus, Grafana or Jaeger (turn the
  bundled monitoring off). Before writing a resource, look for a shared one that does what an
  upstream service of the app does.
- **The only exception:** the upstream cannot run against the shared one (it needs a major
  version or an extension the shared one cannot give, and `bind` cannot be extended to give
  it, e.g. a postgres `extensions=` setting), and the person agrees. Then the README says
  which, why, and with what evidence, under a `## Not shared` heading. A version pin in the
  upstream's own compose file is not that: check the upstream's documented requirements against
  the shared version (penpot pins postgres 15 and runs on the shared 18).
- **Say which versions of a shared service it supports.** From the upstream's docs for the
  version pinned (its requirements page, its release notes), the range of each shared service's
  major it supports, with the page: in its README under `## Shared services` (`postgres: 17-18,
  docs.gitlab.com/install/requirements`), and "unstated" where the docs say nothing; and the
  same range in its container.yml, `requires: {postgres: "17-18", valkey: "7-"}` (`"15-"`: no
  upper bound stated; leave a service out where the docs say nothing). `pcm validate` checks
  it; `pcm upgrade` refuses a shared service's new tag that a dependent's range excludes.
  Whether a shared service is behind its upstream, and the upgrade with its data migration, are
  `pcm upgrade -n [<container>]` and `pcm upgrade <container>`'s, never done by hand
  from this skill.
- **Name its endoflife.date product** where it is not the resource's name, so `pcm upgrade -n`
  says when the pinned line is out of support and `pcm validate` warns of it:
  `lifecycle: {product: postgresql}` in container.yml (with several image tag variables, a map:
  `{product: {GRAFANA_TAG: grafana}}`). A pin kept on purpose: `lifecycle: {hold: "<reason>"}`.

## Where resources live

pcm reads resources from **sources**, in priority order; a plain name resolves to the first
source that has it, and `<org>/<name>` picks one explicitly (`pcm list` shows shadowed ones):

1. `local` — `$_PCM_CONTAINERS_DIR/<name>/` = `~/.config/anfs/tools/pcm/containers/<name>/` with a
   `compose.yml`, not in git
2. every anfs source holding a `containers/` directory, in anfs's priority order: the merged
   layers of `~/.config/anfs/machine.yml` (this machine's: `anfs organization create <name> [<origin>]`,
   `anfs source create <org>/<label> [<origin>]`, priorities), the organisations' `organization.yml`
   and the tool's own list (`anfs/kernel`, `anfs/extensions`).
   `anfs source list` shows the order and what each source provides. A source with
   `resolve: explicit` is passed over by a plain name: only `<org>/<name>` reaches it.

A source is cloned once to `~/.local/share/anfs/sources/<org>/<label>/` and may hold `packages/`,
`skills/` and `spaces/` next to its `containers/<name>/`. pcm runs resources straight from the
clone: `pcm cd <name>` lands in the repo, edits are committed there, and `anfs source list` shows
each clone clean, dirty or unpushed. `pcm install <org>/` starts every resource an organisation's sources hold.

- New resource for a repo: create `containers/<name>/` in its clone (`pcm path <other>` then
  `..` finds it) and commit there. Scratch or machine-only: create it in the local source.
- Data: the container's volumes in the organisation that runs it,
  `~/.local/share/anfs/organizations/<org>/containers/<name>/volumes/` (`anfs path show container`;
  never under `tools/pcm`), the definition's address (`<org>/<name>`) recorded there, keyed by name:
  one service of a name runs at a time in an organisation, whichever source it came from
- Runtime: pcm runs each resource as compose project `<name>` and labels its containers
  `io.pcm.id` (`<org>/<name>`), `io.pcm.name` and `io.pcm.source`. Don't set a top-level `name:`
  (it is ignored, and `validate` warns when it differs); don't set `container_name:`.
- Local overrides: `~/.config/anfs/tools/pcm/containers/<name>/local.env` (KEY=VALUE lines), for whichever
  source's `<name>` runs. A directory there with `compose.yml` is a local resource; with only
  `local.env` it is settings, not a resource (no listing, no shadowing)
- Shared settings: `ANFS_PCM_SHARED_NETWORK` and `ANFS_PCM_ATTACHED_SERVICES`, documented in
  `~/.config/anfs/tools/pcm/pcm.env`; this machine's values in `~/.config/anfs/tools/pcm/pcm.local.env`

**Not a resource: a project.** An app's own `compose.yml` (or `compose.yaml`,
`docker-compose.y*ml`) in its repo is a pcm project, found from the current directory upwards
(`pcm help projects`): a `container.yml` beside it is optional, its top-level `name:` (or its directory's name)
is the project, its services `<project>/<service>`, its volumes Compose's own (named volumes,
`<project>_<name>`; only anonymous ones fail validate), its variables Compose's `.env`. Put pcm's
keys in a `container.yml` beside the file, never in it (`depends_on` may name anything in the
catalog, e.g. `postgres: {database: app}`; no `version:` needed), so the file stays plain Compose. `pcm init` writes a starter; `pcm up` there starts it.
Write a resource (below) only for a service shared across apps.

Before writing a new one, read an existing resource as a model:
`postgres` and `valkey` (shared dependencies with bind hooks), `twenty` (depends on
both, several compose services), `dockge` (extra allowed mount).

## Files

| File | Required | Purpose |
|------|----------|---------|
| `compose.yml` | yes | The compose project, plain Compose: no `x-pcm` (validate refuses one, naming where each key goes); its own `x-*-env` anchors are fine |
| `container.yml` | yes (validate fails without it) | The manifest, every key of pcm's: `version: 0.1.0`, and when known `description`, `upstream` (the image or base it is built from), `license`, `url`, `memory` (`512m`: what it needs, also its limit; don't set `mem_limit` in compose), `toolkit` (`read`/`write`), `depends` (packages it needs on the host, as a package's `depends:`: `[nats, anfsd]`; pcm has ppm install them before it starts, and `pcm remove` lets go of them), `requires` (the versions of the shared services it depends on that it supports: `{postgres: "17-18"}`, above), `bind` (required with a `bind` hook: `{settings: {<key>: {type, description, required, default, enum, pattern, items, sensitive}}, outputs: {<KEY>: {description, sensitive}}}`, the settings it takes and the keys it prints, `pcm help manifest`; pcm refuses any other setting before the hook runs), `tags` (`[database, area/storage]`: lowercase words, `-`, a `/` namespace; `pcm list --tag`), and pcm's keys below (`depends_on`, `provides`, `ingress`, `overrides`, `allow_mounts`, `privileges`, `mounts`, `services`). No other keys. A file a package makes that the service mounts: depend on the package and mount it plainly (`volumes:` + `allow_mounts`), never make the mount optional |
| `.env.schema` | if `compose.yml` or `container.yml` uses any `${VAR}` | Declares every variable, with type and default |
| `bind` | no, executable | Hook other resources call when they depend on this one |
| `unbind` | with `bind`, if it creates anything | Undoes `bind` when a dependent is removed |
| `upgrade` | only if a new image cannot read its data as it is | `pcm upgrade`'s data migration (below) |
| `upgrade_check` | with `upgrade`, recommended | Read-only: what `upgrade` would do (`pcm upgrade -n`) |
| `README.md` | recommended | What it is, how to start it, anything non-obvious; under `## For consumers`, the `pcm bind` settings to use and any `pcm exec` command another tool may run in it (nothing else may be) |

A hook (`bind`, `unbind`, `upgrade`, `upgrade_check`, ...) is `#!/usr/bin/env bash` and written for
the bash floor, 5.2: pcm passes the floor on (core's `lib/anfs/bash.sh` puts the floor's bash
first on PATH), so it needs no guard and no 3.2 case, in it or in its tests (`pcm validate
container`'s `bash.shebang` and `bash.bootstrap`).

Never ship a `.env`: the user overrides defaults in `~/.config/anfs/tools/pcm/containers/<name>/local.env`,
which pcm exports before varlock runs (a `.env` in a clone would dirty it).

## compose.yml and container.yml

```yaml
# container.yml
version: 0.1.0
description: <Name>, one line on what it is
depends_on:                        # other pcm resources this one needs (name or source/name),
                                   # found in this resource's source or a lower-priority one
  postgres:                        # map form: settings passed to postgres's bind hook
    database: <name>
# depends_on: [postgres]           # list form: no settings
allow_mounts:                      # extra host paths this resource may mount
  - ${ANFS_PCM_PODMAN_SOCKET}
```

```yaml
# compose.yml: plain Compose
# <Name> — one line on what it is (link).
#
# pcm service: `pcm up <name>`. Every variable, with its default, lives in .env.schema.

services:
  app:
    image: ${APP_IMAGE}:${APP_TAG}   # fully qualified image (docker.io/...), set in the schema
    restart: unless-stopped
    ports:
      - "${APP_PORT}:8080"           # every host port comes from the schema
    environment:
      DATABASE_URL: ${ANFS_PCM_POSTGRES_URL}
    volumes:
      - ${ANFS_PCM_VOLUMES_DIR}/<name>/data:/data
      - ./config.toml:/etc/app/config.toml:ro
    healthcheck:                     # add one if anything depends on this resource
      test: ["CMD-SHELL", "..."]
      interval: 10s
      timeout: 5s
      retries: 5
```

### Volume rules (`pcm validate` fails)

- Bind mounts must be under `${ANFS_PCM_VOLUMES_DIR}/<name>/`. pcm creates missing directories there on `up`.
- Read-only mounts (`:ro`) may come from the resource directory (`./file`).
- No named volumes, no anonymous volumes (a bare `/path`), no top-level `volumes:`, no `..`.
- Any other host path must be listed in container.yml's `allow_mounts`. On Linux it must also exist.
- `tmpfs` mounts are fine.

Also:

- **Image VOLUMEs:** if the image declares a `VOLUME`, mount something at that path, or podman
  creates a new anonymous volume on every run (a warning). Postgres 18 mounts
  `${ANFS_PCM_VOLUMES_DIR}/postgres` at the image's `/var/lib/postgresql`, its cluster in `18/docker/`
  (the image's `PGDATA`).
- **Non-root images:** add `:U` so rootless podman chowns the host directory
  (`.../uploads:/code/uploads:U`).

### Privileges (`pcm validate` fails)

A container gets podman's default isolation. Anything beyond it must be declared, with the reason,
under container.yml's `privileges`, or `validate` (and so `up`) refuses it:

```yaml
# container.yml
privileges:
  privileged: "rootless podman runs inside the box"
  devices: "/dev/fuse, which podman's overlay storage needs"
```

```yaml
# compose.yml
services:
  box:
    privileged: true
    devices: ["/dev/fuse"]
```

- **Keys:** `privileged`, `devices`, `cap_add`, `security_opt`, `userns_mode`, and `pid`,
  `network_mode`, `ipc` when they are `host`.
- **Each needs a non-empty reason.** An unknown key is an error, and a declared key that no
  service uses is a warning.
- **Visible:** `pcm up` prints each privilege and its reason as it starts the service, and
  `pcm show` lists them.
- **Use them sparingly.** If a service only needs a host path, `allow_mounts` is enough.

### Mount sets (generated mounts)

When the mounts depend on the machine rather than the resource, declare a mount set and pcm
generates them in its override at every `up` (container.yml):

```yaml
mounts:
  - set: anfs-sources     # every anfs source, at <target>/<org>/anfs or <target>/<org>/<name>
    target: /src
    service: box          # optional: one compose service (default: all of them)
    readonly: false       # optional: read-only unless it says false
```

The only set today is `anfs-sources`, the source repos resolved to their real paths. Generated
mounts are not in `volumes:`, so the volume rules above don't apply to them.

### Override files (a setting that changes the shape)

A variable can set a value, but cannot take a key away (a published port that must go, not
change). For that, the setting picks a compose file of the resource's own, beside compose.yml
(named in container.yml):

```yaml
overrides:
  - grafana-socket.${GRAFANA_SOCKET}.yml   # grafana-socket.false.yml has the port, .true.yml none
```

pcm expands the name with the service's env and merges the file after compose.yml on every
`up`, `run` and `down`. It holds `services:` alone, of compose.yml's services, no `image` or
`build`; `validate` checks its mounts, ports and privileges like compose.yml's, and errors on a
missing file. Compose merges by adding, so what only one value has goes in that value's file,
not in compose.yml. Prefer this to a compose profile for a setting (a profile picks services,
not a service's keys).

### Optional services, and starting one alone

- A compose service that may fail without failing the resource (a backup job on a NAS that is
  not always up) is `services: {<svc>: {optional: true}}` in container.yml: `pcm up` starts the others
  first, then it alone; its failure is a warning (`pcm logs <name> -s <svc>`), and its health is
  not waited for. Nothing that is not optional may `depends_on` it (`pcm validate` fails it).
- `pcm up <name> --service <svc>...` (`-s`) starts only those compose services of the one
  resource named (an optional one named is then required).

### Snapshots, run, exec, shell and logs

- `pcm run <svc> [-s compose-svc] [-u user] [--keep] -- cmd` runs a command in a new one-off
  container of the service (`docker compose run`): its image, env (`local.env` included), network,
  mounts, labels. It starts what the service requires first, needs no running service, and is
  removed on exit unless `--keep`. Use it for migrations, consoles, one-shot tasks.
- For a throwaway run of a stock image with no resource, use plain `podman run --rm <image>`:
  pcm has no `run <image>`, and that is not bypassing pcm.

These work on any running service:
- `pcm exec <svc> [-u user] [-s compose-svc] -- cmd` runs a command in its container. Into
  another's container it is for a person and that container's own hooks; a tool runs there only
  what the container's README lists under `## For consumers` ("README.md", below).
- `pcm shell <svc> [-u user]` opens that user's login shell (`-- cmd` makes it `exec`).
- `pcm logs <svc> [-s compose-svc] [-f] [--tail N] [--since T]` shows its logs (all its compose
  services without `-s`). Use it, not `podman compose --pcm logs` (a zsh function, absent in bash
  and non-interactive shells) or `podman logs <container>`.
- `pcm snapshot create <svc> [name]` saves the service: each container committed to an image,
  plus a copy of its data dir (no name: named for the time). `pcm snapshot list <svc>` lists them
  (`active`: the one it runs from); `pcm snapshot remove <svc> <name>` deletes one. The group is
  pmm's: `pcm snapshot <svc> <name>` is an error now.
- `pcm reset -y <svc> <name>` goes back to a snapshot and keeps running from it.
- `pcm reset -y <svc>` recreates the service from its resource, with fresh data.

Snapshots are made for a dev database before a migration, or a test box with its slow setup
done. `pcm remove` and `pcm implode` delete a service's snapshots with it.

### Dependencies and networking

- **Startup:** for each `depends_on` entry (container.yml), `pcm up` does four things in order:
  1. starts the dependency if it isn't running
  2. waits until its healthchecks pass (`ANFS_PCM_HEALTH_TIMEOUT`, default 120s)
  3. runs its `bind` hook with the map settings as `key=value` args
  4. exports each `KEY=VALUE` the hook prints as `ANFS_PCM_<DEP>_<KEY>` (dep upper-cased, `-`→`_`)
- **Existing values:** a value already in the environment wins over one the hook prints.
- **Shared network:** resources with dependencies, their dependencies (any resource another
  names in its `depends_on`, whichever starts first, and one `up` starts for a dependent), and
  those listed in `ANFS_PCM_ATTACHED_SERVICES` join the shared network (`ANFS_PCM_SHARED_NETWORK`, default
  `dev-net`). They also keep their project's default network. Reach a dependency by the container
  name it gives (e.g. `HOST`); a hook need not check the network.
- **Stopping:** `pcm down` refuses while running resources depend on the target, unless `--force`
  is passed.
- **Rules:** dependencies must name existing resources, with no cycles.

### Binding a consumer outside pcm

When the consumer is not a pcm resource, for example a Rails app run on the host that needs a
postgres database, don't run `./bind` by hand: that skips varlock and pcm's environment. Use:

```sh
pcm bind postgres --as myapp database=myapp           # KEY=VALUE lines on stdout
pcm bind postgres --as myapp database=myapp --json    # JSON Lines; the pairs: {"result":{...}}
pcm unbind postgres --as myapp database=myapp         # when the app is gone
```

- `bind` starts the service if needed, waits for it to be healthy, then runs the hook as `up`
  does for a dependent. `--as` sets `ANFS_PCM_DEPENDENT` (default `external`), and the `key=value` args
  are the hook's settings.
- The keys are the hook's own (`URL`, not `ANFS_PCM_POSTGRES_URL`). The consumer maps them to its own
  variables, e.g. `DATABASE_URL`.
- Treat the output as secrets: don't echo it into logs or commit it. Only `pcm bind`'s key
  names are logged. Don't pass secrets as args, because the command line is logged.
- `unbind` doesn't start a stopped service. It says what was left in place and exits 1.
- Both commands exit 1 if the resource has no such hook.
- It is the only way a consumer puts anything into a container (AGENTS.md "One tool keeps each
  kind"): never its `local.env` (the person's settings), its files or its volumes. A setting the
  hook lacks is added to the hook, and declared.
- The settings a hook takes are the container's declared `bind:`, read with `pcm show <container>
  --json`, never from the hook file.
- A host-run app reaches the service on its published host port, not by the container name in
  `HOST`/`URL`, which only resolves on the shared network. Postgres's hook prints the container
  name, so use the host port (`POSTGRES_PORT`) from the host.

## .env.schema

This is a [varlock](https://varlock.dev) schema. pcm runs compose and bind hooks through
`varlock run` from the resource directory. Values resolve as environment > `.env` > schema
defaults, and invalid values stop the command.

```sh
# <Name> config schema — canonical source of truth for every tunable.
#
# Validate: varlock load --path .
#
# @defaultSensitive=false @defaultRequired=infer
# ---

## Image — fully qualified for Podman (no docker.io assumption).
# @type=string
APP_IMAGE=docker.io/example/app
# @type=string
APP_TAG=1

## Core config
# What it does. The dev default is INSECURE — set a real one for anything shared.
# Generate: openssl rand -hex 32
# @required @sensitive @type=string
APP_SECRET_KEY=dev-insecure-change-me
# Host port.
# @type=port
APP_PORT=8080

## Injected by pcm — do not set
# Connection URL for the shared pcm postgres (depends_on in container.yml).
# Optional because pcm only binds it on `up`; `down`, `logs` etc. run without it.
# @optional @sensitive @type=url
ANFS_PCM_POSTGRES_URL=
# Root of pcm service volumes.
# @required @type=string
ANFS_PCM_VOLUMES_DIR=
```

- **Layout:** each variable gets a comment line, then a `# @...` decorator line, then `NAME=default`.
  Group variables under `## Section` headings.
- **Types used so far:** `string`, `port`, `url`, `ip`, `enum(True, False)`. Add `@required`,
  `@optional` and `@sensitive` as needed. Don't use `@type=email` for a default with no TLD, because
  varlock rejects it.
- **Declare everything:** every `${VAR}` in `compose.yml` must be declared, including pcm's own.
- **Defaults:** they should boot the service untouched on a dev machine. Mark insecure ones.
- **Variables pcm injects:** list them last, empty, under "Injected by pcm — do not set":
  - `ANFS_PCM_VOLUMES_DIR`: always, `@required`.
  - `ANFS_PCM_PODMAN_SOCKET`: the podman API socket, set only when `compose.yml` references it.
    `@required`, and list it in `allow_mounts`.
  - `ANFS_PCM_<DEP>_<KEY>`: from dependency binding, `@optional`.

## bind hook

This is only needed when other resources depend on this one and need something set up or
passed back, like a database and its connection URL. Model it on `postgres/bind`.

- **How it's run:** `#!/usr/bin/env bash`, `set -euo pipefail`, executable (`chmod +x`). pcm runs it
  from this resource's directory under varlock, so this resource's schema variables are set.
- **Inputs:** `key=value` args from the dependent's `depends_on` map, or `pcm bind`'s. Declare
  every setting it takes, and every key it prints, in `container.yml`'s `bind:` (its shape: `pcm
  help`), so a caller learns them from `pcm show <container> --json` and never reads the hook.
  Reject unknown keys and validate values. Accept any `--as` name pcm accepts (`ANFS_PCM_DEPENDENT`,
  `/` included: `cnfs/app`). Extra env:
  - `ANFS_PCM_SERVICE`: this resource
  - `ANFS_PCM_PROJECT`: its compose project, used to find containers with
    `podman ps --filter label=com.docker.compose.project=$ANFS_PCM_PROJECT`
  - `ANFS_PCM_DEPENDENT`: the resource asking
- **Behavior:** it must be idempotent, because it runs on every `pcm up` of a dependent.
- **Output:** `KEY=VALUE` lines on stdout (upper-case keys) and nothing else, each declared in
  `bind:`. Send logs and progress to stderr.

## unbind hook

The mirror of `bind`: `pcm remove <dependent>` runs it after the dependent is down, while
this resource is running, with the same `key=value` args and env. It undoes what `bind`
created for that dependent (postgres drops the dependent's database and its role). Model it on
`postgres/unbind`.

- Never destroy anything shared: when the settings point at a default/shared resource (postgres's
  admin database), log to stderr and exit 0.
- Idempotent (`--if-exists`), output to stderr only. A non-zero exit is reported and the rest of
  the remove still happens.
- If this resource isn't running, pcm skips the hook and says what was left in place.

## upgrade hook

`pcm upgrade <service>` moves a service to a newer image tag (the image's tag must be one schema
variable, `${X_IMAGE}:${X_TAG}`): it pulls the image, stops the service, backs up its volume
(`~/.local/share/anfs/tools/pcm/upgrades/<name>/`), pins `X_TAG` in its `local.env`, runs the `upgrade`
hook if there is one, starts it and waits healthy; on a failure it restores the backup and the
old pin. Without the hook a minor is the new image and a restart, and a new major is refused.
Most apps need none: they migrate their own database on start. Ship one when the new image cannot
read the old data (postgres's majors), or has preconditions (GitLab's required upgrade stops:
`upgrade_check` refuses). Model it on `postgres/upgrade`.

- **How it's run:** `upgrade <old-tag> <new-tag>`, as bind is (from the directory, under varlock,
  this resource's schema set, `#!/usr/bin/env bash`, `set -euo pipefail`, executable), with the
  service stopped and the new tag already in its env. Extra env: `ANFS_PCM_UPGRADE_DATA` (its volume),
  `ANFS_PCM_UPGRADE_BACKUP` (the run's backup dir: keep a dump there), `ANFS_PCM_UPGRADE_SOURCE` (the old
  data, when `pcm upgrade --from <dir>` says it was moved aside; empty: it is in the volume),
  `ANFS_PCM_UPGRADE_FROM_IMAGE`, `ANFS_PCM_UPGRADE_TO_IMAGE`.
- **Behavior:** carries the data over in the volume where the new image reads it, through
  temporary containers of its own (unique names, `--network none`, removed on exit); never
  deletes the old data (move it aside), never starts the old data itself (a copy). Exit non-zero
  on any failure: pcm rolls back. Progress to stderr (the run's log).
- **`upgrade_check`:** the same arguments and env, but `ANFS_PCM_UPGRADE_BACKUP` empty; changes
  nothing; prints a line per thing `upgrade` would do; exits 1, saying why on stderr, when it
  cannot run as things are. `pcm upgrade -n` prints it, and `pcm upgrade` runs it first.
- **Test it** against throwaway containers in a temp dir, never pcm's volumes, under bash 3.2
  and 5: `postgres/tests/upgrade.bats`.

## Secrets

If `fnox` is installed and a `fnox.toml` is in the resource directory or
`$ANFS_PCM_CONFIG_HOME` (or `$_PCM_CONTAINERS_DIR`), pcm wraps each call in `fnox exec` so secrets are in the environment
before varlock resolves.

## Workflow

1. Create `<name>/` with `compose.yml` and `.env.schema`, plus `bind`/`unbind` and
   `README.md` if needed. Its database, key-value store, ingress and telemetry are the shared
   ones ("Shared infrastructure", above): no Postgres, Redis or Valkey of its own, in compose or
   inside its image; anything not shared is under `## Not shared` in its README, with the
   reason and the person's agreement.
2. `cd <name> && varlock load --path .` to check the schema on its own.
3. `pcm validate <name>` (or `pcm validate ./containers/<name>` in a
   checkout): the definition alone, a row a rule. Fix every fail. Treat warnings (host-port
   clashes with other resources, a variable the schema does not declare) as bugs unless there's a
   reason. Then `pcm installation validate <name>`: its `.env` through varlock, its allowed mounts,
   its pulled images' VOLUMEs.
4. `pcm list` shows it (and whether it shadows or is shadowed; `FROM` says which source), then
   `pcm up <name>`. Commit it in its source repo.
5. Check it: `pcm ps <name>` (its running containers and their health), `pcm logs <name> --tail
   50`, then `pcm down <name>`.

Only report the resource as working after `pcm validate` passes and `pcm up` starts it
healthy. If you couldn't run them, say so.
