# nats

NATS with JetStream, the anfs bus: `nats-server` and the `nats` CLI at pinned versions
(`pins.yml`: nats-server v2.15.1, natscli v0.5.0, the releases' own sha256s), run as a service of
yours. anfsd (anfs/anfsd) publishes the event log to it; programs subscribe. AGENTS.md, "The bus".

```bash
stm install bus             # the bus stack: with anfs/anfsd and agm (stm install ui: the dashboard)
ppm install anfs/nats        # alone, or with anfs/anfsd: ppm install anfs/nats anfs/anfsd
anfs bus status
anfs bus nats -- stream info ANFS
```

## What it puts where

- `~/.local/lib/anfs.d/nats/` (one link): `bus.sh`, the bus's definitions (the services, NATS's
  users and `server.conf`, where anfsd is), shared by anfs/anfsd and `anfs bus`; `kv.sh`, the
  tools' current state on the bus (anfs-1e99h): `anfs_kv_get <owner> <bucket> <key>`,
  `anfs_kv_put <owner> <key> <value>` (the owner's own bucket, made at its first key),
  `anfs_kv_del`, `anfs_kv_keys`. The base (anfs/system) ships nothing of the bus.
- `~/.local/share/anfs/tools/nats/<version>/{nats-server,nats}`, linked from `~/.local/bin`; the downloads
  in `~/.cache/anfs/tools/nats/<version>/` (checked against the pins; a mismatch installs nothing).
- `~/.local/state/anfs/tools/nats/` (0700): `server.conf` (0600, rendered from the settings: never edit it),
  `users/{anfsd,admin,reader,agm,ppm,<organisation>...}` (a password each, made once, kept by a reinstall), `port`,
  `jetstream/` (the store), `nats-server.log` (macOS).
- The service: `~/Library/LaunchAgents/io.anfs.nats.plist` (macOS), or
  `~/.config/systemd/user/anfs-nats.service` (Linux), written by the install, removed by `ppm
  remove anfs/nats` (which keeps STATE and DATA).

NATS listens on `127.0.0.1:47222` (not 4222, which apps in containers publish), its monitoring on
`127.0.0.1:47223`. The users: `anfsd` publishes, `admin` is yours (`anfs bus nats`), `reader`
subscribes to `anfs.>` and keeps its own consumers on `ANFS` (the ui's: `ui`, with the password file mounted read-only into its container) and reads the KV buckets, a user per bucket's owner (`ANFS_BUS_KV_OWNERS` in bus.sh: `agm`, `ppm`, `wsm`; anfs-1e99h: current state, one KV bucket per owner, named after it, which it alone writes and every owner reads; anfsd keeps its own, `anfsd`, and watches them all), and one publisher per organisation in `ANFS_NATS_ORGANIZATIONS` (`cnfs`, `lgat`: the setting keeps its name for now), named after the organisation's namespace: it publishes only its organisation's subjects, `anfs.*.<organisation>.>` (never anfs's `anfs.*.anfs.>` or another organisation's), and reads and keeps its own consumers as `reader` does, never managing a stream. The subjects are `anfs.<scope>.<type without io.>` for every organisation (`anfs.<space id>.anfs.report.created`, `anfs.machine.anfs.container.started`, `anfs.<space id>.cnfs.partitia.report.filed`): the event spec, https://github.com/anfs-io/events (SPEC.md, "Subjects on NATS", and its section on the publisher user, which still says "per layer").

## Settings

`~/.config/anfs/tools/nats/nats.env` (linked) documents them; this machine's values go in
`nats.local.env`, then `anfs bus restart nats`: `ANFS_NATS_PORT`, `ANFS_NATS_HTTP_PORT`,
`ANFS_NATS_MAX_FILE` (JetStream's disk cap, 2GiB: every stream's size is reserved out of it when
the stream is made, so a hub's ANFS and its leaves' staging streams must fit in it together;
`anfs bus status` says what is reserved), `ANFS_NATS_MAX_MEM`, `ANFS_NATS_ORGANIZATIONS` (the organisations
that publish directly: a user each; none by default).

## Several hosts, one bus

A host is alone (the default), a hub, or a leaf of the hubs it joined, over the tailnet
(anfs-io/docs `units/remote-agents/03-one-bus`). A host reaches a hub only through a join (anfs/dvm:
`anfs device invite|join|approve|revoke`), on its own key: there are no shared passwords.

    # a hub (nats.local.env)
    ANFS_NATS_HUB=true
    ANFS_NATS_LEAF_LISTEN=<tailscale ip -4>

Each host's NATS is its own JetStream domain, named by `ANFS_HOST` (anfs.env; else the short host
name). The leaf listener takes one address and never a wildcard; a hub with no leaf joined takes no
leaf connection at all (its own users connect only as clients). **Each leaf is its own NATS account on the
hub**: the hub's users and streams are in its account `HOST`, a leaf with an active join in
`DEVICE_<device>` (its nkey, leaf connections only), and nothing crosses between them but what
they export and import, all named after the leaf's spaces or itself:

| | |
| --- | --- |
| `HOST` gives `DEVICE_<device>`, per space | its recorder's consumer on `ANFS` (`$JS.API.CONSUMER.CREATE.ANFS.anfsd-recorder-<device>-<space id>.anfs.<space id>.>`, its `MSG.NEXT`, its `INFO`) and that consumer's acks (`$JS.ACK.ANFS.<consumer>.>`) |
| `DEVICE_<device>` gives `HOST` | its stream's API (`$JS.<device>.API.>`: the hub's sourcing of it), its source's deliveries (`$JS.S.<device>.>`, a stream) and their flow control (`$JS.FC.<device>.>`) |
| `NONE` gives `DEVICE_<device>` | `$JS.API.INFO`, which nothing answers: without it NATS gives the leaf's account JetStream's default import, whose "not enabled" answers race `HOST`'s |

So a leaf reaches nothing of the hub's JetStream but its own consumers: not another consumer's
acks (NATS checks no permission on a leaf's `$JS.ACK.>`, which is why the leaves have
accounts), not another leaf's deliveries, not the hub's inboxes or any subject. The hub's
anfsd stages each leaf's stream (`ANFS_SRC_<device>`) and its `ANFS` takes only the leaf's
spaces from there (a leaf's deliveries are its own to forge). A hub with no leaves has only
`HOST`; a host that is no hub has no accounts. A host's JetStream store moves into the account's
directory (`jetstream/HOST`, back to `jetstream/$G`) when it becomes a hub or stops being one,
with NATS stopped (`anfs bus reload|restart nats` and the install do it). On the leaf, a
remote per hub it joined, signed with its key (`~/.local/state/anfs/tools/dvm/bus.nk`, never printed), and
NATS's `js_ack_fc_v2` (its source's flow control named by its domain); a hub's URL is
`nats-leaf://<hub>:7422` unless `ANFS_NATS_JOIN_URLS=<hub>=<url> ...` names it. A host may be a
leaf in one join and the hub of another. `link.env` beside server.conf is what anfsd and `anfs
bus status` (the link rows) read. `anfs bus reload nats` applies a change (render, then SIGHUP;
a restart when the leaf listener, the feature flags or the accounts changed: a leaf approved
or revoked, a space added, since NATS's reload keeps a leaf on the account it was bound to). The
old settings (`ANFS_NATS_LEAVES`, `ANFS_NATS_LEAF_URL`, `ANFS_NATS_HUB_NAME`, `ANFS_NATS_JOINS`)
are no longer read: a warning names each.

On Linux, a user service runs only while you are logged in unless systemd lingers for you. That
is the package anfs/linger, which anfs/nats depends on, so the plan shows it: its install turns
linger on when it is off: `loginctl enable-linger $USER` (polkit allows it from your own login),
then `sudo -n`, else it prints `sudo loginctl enable-linger $USER` for you to run; it never prompts
or fails. Its remove (and `anfs implode`) turns linger off again only when anfs turned it on.
`ANFS_LINGER=false` in `~/.config/anfs/anfs.local.env` leaves it alone. `anfs bus status`'s
`linger` row says whether it is on, and if not what the install tried and what refused it.

## Bumping a version

Change `version` in `pins.yml`, run `tests/pins --print` (it fetches the assets) and paste the
sums; `tests/pins` checks them. The bats tests (`bats packages/nats/tests`) never reach the
network: curl, launchctl, systemctl, loginctl and sudo are stubs.
