# pcm

pcm, the Personal Container Manager: podman compose services, with their configuration schema and
dependencies. Container resources live in the `containers/` directory of any anfs source
([anfs-io/anfs-extensions](https://github.com/anfs-io/anfs-extensions/tree/main/containers) ships the defaults), and resolve
like packages: `pcm up postgres` runs `anfs/postgres` unless a higher-priority source defines
`postgres`. `pcm help` lists the commands. pcm's own settings are `~/.config/anfs/tools/pcm/pcm.env`
(shipped) and `pcm.local.env` beside it: `pcm config list` shows them, `pcm config set` writes.

## Lists that follow the directory

With `ANFS_SCOPE=directory` (anfs's setting; default `all`), `pcm ls` run inside an organisation's
folder (`<spaces>/lgat` or below it) lists only the containers of that organisation's sources
(`lgat/surfpool`, `lgat/twenty`), and says so on stderr; a project's services stay, the local
source's and what the host has that no source defines are left out. `-a` lists every
organisation's. This is a stand-in: containers are not yet scoped to organisations themselves
(anfs-4s9vo), so the source a container comes from decides.

## Layout

```
containers/<name>/
  compose.yml     # the service, plain Compose: it marks the directory
  container.yml   # its manifest: version, description, and every key of pcm's (depends_on,
                  # ingress, allow_mounts, privileges, ...; pcm help manifest)
  .env.schema     # every variable compose.yml uses, with types and defaults (varlock)
  bind            # optional: dependency hook (see stack's postgres); unbind undoes it
  README.md
```

Any git repo with this layout is a pcm source: `anfs source create <org>/<label> [<origin>]`, or an
organisation's `.anfs` (`anfs organization create <name> [<origin>]`).

A container's data on a host is in the organisation that runs it (anfs-384f5), this host's own for
what `pcm up` starts here: `~/.local/share/anfs/organizations/<org>/containers/<name>/`, its
`state.yml` naming the definition it runs (`definition: anfs/postgres`) and `volumes/<name>/`,
what the definition's `${ANFS_PCM_VOLUMES_DIR}/<name>` names (a service's run sets `ANFS_PCM_VOLUMES_DIR` to
its own `volumes/`). One organisation runs a shared service (postgres, valkey) and the others name
it by its address. The setting `ANFS_PCM_VOLUMES_DIR` puts every container's in one tree instead.

## Local overrides

Don't put a `.env` in a source's clone: it is git-ignored, so nothing would show it is there. Use
`~/.config/anfs/tools/pcm/containers/<name>/local.env` instead: pcm exports it before varlock resolves the
schema (the environment > `local.env` > the schema's defaults), for whichever source's `<name>`
runs. That directory holds a local resource only when it has a `compose.yml`; with only
`local.env` it is settings, and `pcm show <name>` names the file.

## Override files

A setting that changes what compose runs, not only a value, picks a compose file of the
resource's own: container.yml's `overrides: [grafana-socket.${GRAFANA_SOCKET}.yml]`. Each name is
expanded with the service's env and merged after `compose.yml` (before pcm's generated override)
by every `up`, `run` and `down`. It holds `services:` alone, of `compose.yml`'s services, without
`image` or `build`; pcm validate checks its mounts, ports and privileges as `compose.yml`'s. Compose
merges by adding and cannot take a key away, so what only one value has (a published port) goes
in that value's file. `pcm help configuration`.

## Starting part of a resource

`pcm up <container> --service <name>...` (`-s`) starts only those compose services of the one
container named, with what they depend on; the others are left as they are. A compose service that
may fail without failing its resource (a backup job on a NAS that is not always there) is marked
optional, by its name in container.yml:

```yaml
services:
  snapshots:
    optional: true      # started when it can; its failure is said, not the container's
```

`pcm up` starts the others first, in one compose up (their failure is the container's), then each
optional one alone: one that does not start is a warning naming its logs (`pcm logs <container> -s
<name>`), and the container is started. Its health is not waited for when another depends on the
container. Named with `--service`, it is what was asked for, and its failure fails the up. `pcm
validate` refuses a `services:` entry compose.yml does not have, one with any other key, an
`optional` that is not true or false, and a service that is not optional with a compose `depends_on` on one that is.

## One-off commands

`pcm run <service> [--] <cmd>...` runs a command in a new container of a service, as `docker
compose run` does: the service's image (pulled or built as `pcm up` gets it), its env with
`local.env`, its network (it reaches the services it depends on) and mounts, and pcm's labels plus
`io.pcm.oneoff=true`. It starts what the service requires (container.yml's `depends_on`, compose
`depends_on`) when it is not running, has a tty at a terminal, and is removed on exit unless
`--keep`. `-s <compose-service>` picks one when the resource has several; with no command it runs
what the service runs.

```sh
pcm run app -- bin/rails db:migrate   # with the app's env, network and database
pcm run app -s worker -- sh            # a shell in a new container of compose service worker
```

There is no `pcm run <image>`. For a throwaway run of a stock image, plain `podman run --rm
<image>` is the right tool; it does not bypass pcm, which manages resources.

## Logs

`pcm logs <service>` prints a service's logs, as `podman compose logs` does for its project: every
compose service's containers, or one with `-s <compose-service>`. It is a plain command, so it
works from bash, scripts and agents (the zsh-only `podman compose --pcm logs` now runs it). `pcm
run`'s one-offs are left out unless `-s` names one (its name is `pcm ps`'s `SERVICE`). It exits 1 when the
service has no containers.

```sh
pcm logs ui --tail 50          # the last 50 lines of each container
pcm logs app -s worker -f      # follow compose service worker
pcm logs app -- -t             # anything after -- goes on to compose logs
```

## Binding a consumer outside pcm

A resource's `bind` hook normally runs for another resource that lists it under its
`depends_on`. `pcm bind` runs it for anything else, such as a Rails app run on the
host, and `pcm unbind` undoes it:

```sh
pcm bind postgres --as partitia/shop database=shop          # URL=... HOST=... PASSWORD=...
pcm bind postgres --as partitia/shop database=shop --json   # JSON Lines: notes, then {"result":{"URL":"...",...}}
pcm unbind postgres --as partitia/shop database=shop
```

`bind` starts the service if it is not running (with what it depends on, as `pcm up` does)
and waits until it is healthy (`ANFS_PCM_HEALTH_TIMEOUT`). Then it runs the hook the way `up` runs it for
a dependent: from the resource's directory under varlock, with `ANFS_PCM_SERVICE`, `ANFS_PCM_PROJECT` and
`ANFS_PCM_DEPENDENT` (the `--as` name, `external` by default). The `key=value` args are passed as the
hook's arguments, just as a dependent's `depends_on` settings are. stdout is only the hook's
`KEY=VALUE` lines, and messages go to stderr. The values are secrets: pcm logs only their names. The
args are part of the command line, which the anfs logs records, so they are settings, not secrets.

`unbind` runs the `unbind` hook with the same env and args. It never starts the service:
when the service is not running, it says what was left in place and exits 1. Both commands exit 1
when the resource has no such hook.

## Validate

```sh
pcm validate                                  # every container pcm resolves (pcm validate)
pcm validate anfs/n8n               # one resource, from one source
pcm validate ./containers/n8n       # a checkout's, by its directory
pcm installation validate n8n                    # what this host has for it: .env through varlock
```

The validate group's rows (THING RULE STATUS DETAIL; `--json`, `--strict`, exit 1 on a fail).
`pcm validate` is static: compose.yml (plain Compose), container.yml (required; pcm's keys),
`.env.schema`'s shape, and
the host ports and hosts it shares with others from the schema's plain defaults and `local.env`
(a value only up knows, a function's or one pcm sets, is left to up). `installation validate` is
this host's: the `.env` load through varlock, the allowed mounts, the pulled images' VOLUMEs, the
edges' providers' checks. `pcm up`, `install`, `build` and `run` run the container rules in-process
first (up and run the installed ones too) and refuse on a fail, naming the command as next:.
A checkout's container (by its directory, and the pre-commit check's staged one) finds what it
`depends:` on in its own checkout first (`packages/<name>/`; the index's at pre-commit), before
the merged sources, so a container and a package new on the same branch land in one merge.

## What a range changed

`pcm git diff [--repo DIR] BASE..HEAD [--json]` (core's git group) lists the containers a range
changed under `containers/<name>/` that run here, and what each needs: `down and up` to run what
changed (`pcm down <name> && pcm up <name>`), `down` for one the range removed. One not running
needs nothing (its next `pcm up` reads the change) and is left out. It is ppm's `git diff` for
containers: anfsd's lander can read it for a merge's next steps.
