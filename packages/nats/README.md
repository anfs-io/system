# nats

NATS with JetStream, the anfs bus: `nats-server` and the `nats` CLI at pinned versions
(`pins.yml`: nats-server v2.15.1, natscli v0.5.0, the releases' own sha256s), run as a service of
yours. anfsd (core/anfsd) publishes the event log to it; programs subscribe. AGENTS.md, "The bus".

```bash
anfs install chorus          # the chorus stack: with core/anfsd, the dashboard and chorus
ppm install core/nats        # alone, or with core/anfsd: ppm install core/nats core/anfsd
anfs bus status
anfs bus nats -- stream info ANFS
```

## What it puts where

- `~/.local/lib/anfs.d/nats/` (one link): `bus.sh`, the bus's definitions (the services, NATS's
  users and `server.conf`, where anfsd is), shared by core/anfsd and `anfs bus`. The base
  (core/system) ships nothing of the bus.
- `~/.local/share/nats/<version>/{nats-server,nats}`, linked from `~/.local/bin`; the downloads
  in `~/.cache/nats/<version>/` (checked against the pins; a mismatch installs nothing).
- `~/.local/state/nats/` (0700): `server.conf` (0600, rendered from the settings: never edit it),
  `users/{anfsd,admin,reader,<layer>...}` (a password each, made once, kept by a reinstall), `port`,
  `jetstream/` (the store), `nats-server.log` (macOS).
- The service: `~/Library/LaunchAgents/io.anfs.nats.plist` (macOS), or
  `~/.config/systemd/user/anfs-nats.service` (Linux), written by the install, removed by `ppm
  remove core/nats` (which keeps STATE and DATA).

NATS listens on `127.0.0.1:47222` (not 4222, which apps in containers publish), its monitoring on
`127.0.0.1:47223`. The users: `anfsd` publishes, `admin` is yours (`anfs bus nats`), `reader`
subscribes to `anfs.>` and keeps its own consumers on `ANFS` (the ui's: `ui`, with the password file mounted read-only into its container), and one publisher per layer in `ANFS_BUS_LAYERS` (`cnfs`, `lgat`), named after its namespace: it publishes only its layer's subjects, `anfs.*.<layer>.>` (never anfs's `anfs.*.anfs.>` or another layer's), and reads and keeps its own consumers as `reader` does, never managing a stream. The subjects are `anfs.<scope>.<type without io.>` for every layer (`anfs.<space id>.anfs.report.filed`, `anfs.host.anfs.container.started`, `anfs.<space id>.cnfs.partitia.report.filed`): the event spec, https://github.com/anfs-io/events (SPEC.md, "Subjects on NATS", "The publisher user per layer").

## Settings

`~/.config/nats/nats.env` (linked) documents them; this machine's values go in
`nats.local.env`, then `anfs bus restart nats`: `ANFS_NATS_PORT`, `ANFS_NATS_HTTP_PORT`,
`ANFS_NATS_MAX_FILE` (JetStream's disk cap), `ANFS_NATS_MAX_MEM`, `ANFS_BUS_LAYERS` (the layers
that publish directly: a user each; none by default).

## Several hosts, one bus

A host is alone (the default), the hub, or a leaf of one hub, over the tailnet (anfs-io/docs
`units/remote-agents/03-one-bus`):

    # the hub (nats.local.env)                 # a leaf
    ANFS_NATS_HUB=true                         ANFS_NATS_LEAF_URL=nats-leaf://<hub>:7422
    ANFS_NATS_LEAF_LISTEN=<tailscale ip -4>
    ANFS_NATS_LEAVES=<leaf host> ...

Each host's NATS is its own JetStream domain, named by `ANFS_HOST` (anfs.env; else the short host
name). The hub's `ANFS` sources every leaf's, and a leaf's anfsd records the hub's. The leaf
listener takes one address and never a wildcard. A leaf host's password is the secret
`ANFS_NATS_LEAF_<HOST>` (`vsm secret add ANFS_NATS_LEAF_<HOST> --vault <vault>`), which is read
with `fnox get` on both hosts and written only into server.conf. `link.env` beside it is what
anfsd and `anfs bus status` (the link rows) read.

**Joins** (core/dvm: `anfs device invite|join|approve|revoke`) replace the shared passwords with a
key per device, and filter the bus by space per join. On the hub, each device with an active join
is an nkey user allowed only its joins' spaces (`anfs.<space id>.>`) and its recorder's consumers
of them; the hub's `ANFS` sources that leaf filtered to those spaces. On the device, a remote per
hub it joined, signed with its key (`~/.local/state/dvm/bus.nk`, never printed); a hub's URL is
`nats-leaf://<hub>:7422` unless `ANFS_NATS_JOIN_URLS=<hub>=<url> ...` or `ANFS_NATS_LEAF_URL`
names it. A host may be a leaf in one join and the hub of another. A host still in
`ANFS_NATS_LEAVES` keeps its password beside its key until you take it out of the list, so the
switch never strands a host. `anfs bus reload nats` applies a change (render, then SIGHUP; a
restart when the leaf listener's shape changed); `ANFS_NATS_JOINS=off` renders as before the
joins, byte for byte.

On Linux, a user service runs only while you are logged in unless systemd lingers for you. The
install turns linger on when it is off (lib/anfs/service.sh): `loginctl enable-linger $USER`
(polkit allows it from your own login), then `sudo -n`, else it prints
`sudo loginctl enable-linger $USER` for you to run; it never prompts or fails. `ANFS_LINGER=false`
in `~/.config/anfs/anfs.local.env` leaves it alone. `anfs bus status`'s `linger` row says whether
it is on, and if not what the install tried and what refused it.

## Bumping a version

Change `version` in `pins.yml`, run `tests/pins --print` (it fetches the assets) and paste the
sums; `tests/pins` checks them. The bats tests (`bats packages/nats/tests`) never reach the
network: curl, launchctl, systemctl, loginctl and sudo are stubs.
