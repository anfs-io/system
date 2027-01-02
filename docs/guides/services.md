# Run services on your machine

So you're building an app and it needs a database, a cache or a job queue, or you want to run a
ready-made program (GitLab, GlitchTip, n8n) on your machine without installing it by hand. You
want each one started the same way, given its own database, reachable at a name you can type,
and upgraded without losing its data.

**At the end** you have the shared PostgreSQL and Valkey running on your machine, your app
started beside them with a database and a key-value store of its own, reached in a browser at
`http://myapp.localhost:8088`, and a way to upgrade the shared services that carries their data
over.

**What you need first:** anfs installed (any door: [Just the package manager](core-alone.md)
is enough), on a Mac or a Linux machine.

**The tool you'll use** is **pcm**, which runs containers for you: each one a program described
by a compose file, run in podman, with its settings checked before it starts. pcm finds
containers by name in the catalog, as ppm finds packages (`pcm up postgres` runs anfs's
`postgres` unless one of your own sources has one of that name). Its full reference is
[pcm's README](../../packages/pcm/README.md) and `pcm help <topic>`.

```mermaid
flowchart LR
  B["browser<br/>myapp.localhost:8088"] --> T["traefik<br/>the proxy"]
  E["an edge<br/>(Cloudflare Tunnel)"] -.-> T
  subgraph N["the shared network (dev-net)"]
    T --> A["your app"]
    A -->|ANFS_PCM_POSTGRES_URL| P[("postgres<br/>a database and role per app")]
    A -->|ANFS_PCM_VALKEY_URL| V[("valkey<br/>a database number per app")]
  end
```

## 1. Install pcm

```sh
ppm install anfs/pcm
```

pcm is not in the toolkit the installer puts on a machine: it is a package of its own, because it
brings podman and varlock (which checks each container's settings against its schema). On
a Mac, containers run in a podman machine, a small Linux VM: the first `pcm up` makes it
(`podman machine init`, once) and starts it. `pcm list` then shows every container you can
run and its state.

## 2. The shared PostgreSQL and Valkey

One PostgreSQL and one Valkey (a Redis-compatible key-value store) run per machine, shared by
everything that needs them:

```sh
pcm up -n postgres valkey     # the plan: what starts, what is made, and why
pcm up postgres valkey
pcm show postgres             # its image, ports, data and the settings it reads
pcm exec postgres -- psql -U postgres
```

You rarely start them yourself: a container that depends on one starts it. Postgres is on host
port 5432 and Valkey on 6379. Their settings are in each one's `.env.schema` with its default;
change one for this machine in `~/.config/anfs/tools/pcm/containers/<name>/local.env` (for example
`POSTGRES_PORT=5433`), never in the source's clone. The superuser's password defaults to
`postgres`, fine for a laptop: set a real one before anything else can reach it.

## 3. Bind your app to them

Binding is how one container is given another: your app names what it needs in a `container.yml`
beside its compose file (which stays plain Compose), and pcm starts those first, waits until they are healthy, puts both on the
shared network and runs each one's **bind hook**, a script beside its compose file that makes
what your app needs and prints how to reach it.

In your app's directory, `pcm init` writes a starter `compose.yml` (any compose file there is a
pcm project, run as compose project `myapp`). Fill it in, and write pcm's keys beside it:

```yaml
# ~/code/myapp/compose.yml
name: myapp
services:
  web:
    build: .
    environment:
      DATABASE_URL: ${ANFS_PCM_POSTGRES_URL}
      REDIS_URL: ${ANFS_PCM_VALKEY_URL}
```

```yaml
# ~/code/myapp/container.yml
depends_on:
  postgres: {database: myapp}   # its own database
  valkey: {}                    # its own database number
ingress: {service: web, port: 3000, hosts: [myapp.localhost]}
```

```sh
cd ~/code/myapp
pcm up -n        # the plan: postgres and valkey started, the binds, the route
pcm up
pcm logs web -f
```

What each bind gives you:

| Dependency | Its bind hook | Your app gets |
| --- | --- | --- |
| postgres | a login role and database `myapp`, the role's (never the superuser); `extensions=a,b` adds extensions only a superuser may create | `ANFS_PCM_POSTGRES_URL`, `_HOST`, `_PORT`, `_USER`, `_PASSWORD`, `_DATABASE` |
| valkey | a logical database number of its own, kept across restarts | `ANFS_PCM_VALKEY_URL`, `_HOST`, `_PORT`, `_DATABASE` |
| the proxy (from `ingress:`) | a route for each host | `ANFS_PCM_INGRESS_URL` |

The host in these URLs is `postgres` or `valkey`, the service's name on the shared network. The
role's password is made once and kept by pcm for this machine, so it is the same at every `up`;
a value you set in your shell before `pcm up` wins over the bound one. With no `database:`, the
app shares postgres's admin database, with a role and a schema named for it.

Valkey's database numbers keep apps' keys apart; they are not a security boundary, and any
client can read another's. `pcm run web -- bin/rails db:migrate` runs a one-off command with
the same env and network.

For a container you keep in a source (your own, or `~/.config/anfs/tools/pcm/containers/<name>/`) rather
than a project, the same keys go in its `container.yml` (which it must have, with a `version:`),
and every variable it uses goes
in its `.env.schema`: add the injected ones under `## Injected by pcm — do not set` as
`@optional`. `pcm validate <name>` checks it. The `pcm-containers` skill has your
agents write one.

### An app run on the host

An app you run outside podman (`bin/rails server` in a terminal) is bound with `pcm bind`,
which starts the service if it is not running and prints what the hook makes:

```sh
pcm bind postgres --as myapp database=myapp     # URL=... HOST=... PASSWORD=...
pcm unbind postgres --as myapp database=myapp   # drops that database and role
```

The printed host is the shared network's name, `postgres`, which your machine itself does not
resolve: from the host, connect to `localhost` on the published port (5432) with the printed
role, password and database.

## 4. How a service is reached

A service is reached in one of two ways.

- **A host port**: `ports:` in its compose file, as with postgres's 5432. Simple, and each port
  is one service's on an address, for a protocol: `172.31.1.14:53:53/udp` and another program's
  `172.31.1.11:53` do not clash; a port published on no address (or `0.0.0.0`, `::`) clashes
  with the same port on any. `pcm up` refuses a service whose port something else holds, and
  `pcm validate` warns when another service publishes it.
- **A hostname, through the proxy**: `ingress:` (container.yml) names the compose service and its
  container port; `hosts:` defaults to `<name>.localhost`, and `healthcheck:` to `/up`. The
  service never names the proxy. pcm starts the proxy first (anfs's `traefik` container) and
  sets labels on your container from which Traefik builds the
  route; the route goes when the container stops.

Traefik answers on `127.0.0.1:8088`, so `http://myapp.localhost:8088` works in a browser and
curl with no DNS: `*.localhost` is always this machine. Its own dashboard is
`http://traefik.localhost:8088/dashboard/`. Routes are plain HTTP: Traefik also publishes 8443,
but no route uses it, so HTTPS comes only from an edge (below). To answer other machines on port
80, set `PROXY_HTTP_PORT=80` and `PROXY_BIND=0.0.0.0` in
`~/.config/anfs/tools/pcm/containers/traefik/local.env` (rootless podman needs the sysctl in Traefik's
README first).

**From the internet**, an edge publishes a host. `~/.config/anfs/tools/pcm/edges.yml` maps a domain to an
edge provider, and a host under that domain is published at `pcm up` and taken down at `pcm
remove`:

```yaml
# ~/.config/anfs/tools/pcm/edges.yml
example.com: { provider: cloudflare-tunnel }
```

The `cloudflare-tunnel` provider runs the `cloudflared` container, one tunnel per machine, and
makes a DNS record for each host; Cloudflare terminates TLS, so `ANFS_PCM_INGRESS_URL` is `https://`.
It needs `CLOUDFLARE_API_TOKEN` (from fnox, if you keep secrets there). The `local` provider
publishes nothing, for names your LAN already resolves. These two are the only providers built.

## 5. Stop, or remove

In your app's directory:

```sh
pcm down myapp       # stops it; its database, data and credentials stay
pcm down postgres    # refused while a dependent runs (--force stops them first)
pcm remove -n myapp  # the plan
pcm remove myapp     # stops it, runs postgres's unbind hook, deletes what pcm made for it
```

`pcm remove` of an app drops its postgres database and role. Valkey has no unbind hook, so its
database number and keys stay. `pcm remove postgres` deletes all of postgres's data. Before
anything risky, `pcm snapshot create <service>` saves its images and data, and `pcm reset
<service> <snapshot>` puts them back.

## 6. Upgrades

```sh
pcm upgrade -n                 # each image tag: current, minor, major or blocked; and its support
pcm upgrade -n postgres      # what an upgrade would do
pcm down myapp               # dependents must be stopped first
pcm upgrade postgres
pcm up myapp
```

`pcm upgrade` picks the newest tag that every dependent allows (a dependent says which versions
it supports in its `container.yml`, as `requires: {postgres: "17-18"}`; `--to <tag>` picks one).
It pulls the image, stops the service, backs up its data under
`~/.local/share/anfs/tools/pcm/upgrades/<name>/`, pins the tag in the service's `local.env`, runs its
**upgrade hook** and starts it; if anything fails, the backup and the old tag go back.

A minor version is the new image and a restart. A new major needs the container's upgrade hook
to carry the data over, and is refused without one. Postgres has one: it dumps the old cluster,
restores it into the new major, gives each database its role again, and moves the old cluster
aside rather than deleting it. Valkey has no upgrade hook yet, so a new Valkey major is refused.

## When something is wrong

- `pcm show <service>`: where its data and settings are, its containers and ports.
- `pcm logs <service>`; `pcm up -v` shows what podman compose and the hooks print.
- `pcm validate`: every container's definition; `pcm installation validate <service>`: this
  machine's settings for one.
- Each container's README, in the directory `pcm path <service>` prints, has its particulars.
