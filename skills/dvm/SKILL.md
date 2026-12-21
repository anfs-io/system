---
name: dvm
description: How to join a device to a hub with dvm (anfs device) - invite on the hub, join on the device, approve and revoke on the hub - and read a device's record (devices/<name>/device.yml in an organisation's source - owner, os, public identities, joins with their spaces and state, posture facts; never a secret). Use when asked to add a machine or laptop to an organisation, share spaces with a host over the bus, approve or revoke a device, find which devices reach a space, or fix what `dvm lint` reports; not for people (hrm) or for running the tailnet's own commands.
---

# dvm: devices and their joins

**dvm** (the device manager, `anfs device <verb>`) owns a device's record and its joins:

- **The record**: `devices/<name>/device.yml` in an organisation's source, a definition like any
  other. The name is the device's host name on the bus (`ANFS_HOST`). One record per
  organisation the device works for, in the source of the spaces it shares there.
- **A join**: a hub (the host the device's NATS leaf connects to), the spaces it shares (one
  source's), and its state, `invited` → `joined` → `active` → `revoked`.

The identity (the OS, the tailnet node, the SSH host key, the bus key) is the device's; the
spaces are each join's. Git is the channel: every step is a commit to the source, pushed, that
the other host pulls. `dvm --help` and `dvm <command> --help` have every option.

## Reading

```bash
anfs device list            # DEVICE STATUS OWNER OS JOINS (--json: identities, path)
anfs device show third      # the record, its identities, joins and posture
dvm lint                    # what is wrong with the records; exit 1 on an error
```

## Joining a device

```bash
# on the hub (the host whose bus the device will share):
anfs device invite third --owner jdoe --spaces acme/ops
# prints the one line for the device:  anfs device join acme/third/<nonce>

# on the device:
anfs device join acme/third/<nonce>

# on the hub again:
anfs src update acme && anfs device approve third

# on the device, once approved (its leaf moves to its key):
anfs src update acme && anfs bus reload nats
```

- **The owner** is an hrm handle (`hrm show <handle>` must find it), or the organisation itself
  (its source's name) for its own hosts.
- **The spaces** are wsm's names (`wsm ls`), of one source, each with an id: a join shares one
  organisation's spaces. A device that works for two organisations joins twice, a record in
  each source.
- **The code is not a credential**: a one-time nonce whose hash only is in the record. Pass it to
  the device's person as is; it is spent at join.
- **Approve only what the person asked for.** Approving gives the device's key the join's spaces
  on this host's bus and authorizes its tailnet node. Read `anfs device show` first (its owner,
  its spaces, its posture) and confirm with the person when it was not their request.
- **Posture is facts only** (disk encryption, the OS's version): it gates nothing yet. Never
  refuse or approve on it unasked; say what it shows.

## Revoking

```bash
anfs device revoke third            # this host's join: revoked, its key off the bus
anfs device revoke third --all      # every join of the record
anfs device revoke third --keep-node
```

The node leaves the tailnet when no join of the device is active any more. A join whose hub is
another host is applied there when that host pulls and runs `anfs bus reload nats`.

## Never

- **Never a secret in a record**: no private key, password or token. The bus key's private half
  stays on the device (`~/.local/state/dvm/bus.nk`, 0600): never read, print or copy it. `dvm
  lint` refuses a field named like a secret.
- **Never edit `state:` by hand** to grant access: use approve and revoke, which commit, apply
  the bus and publish the events.
- **Never run the tailnet's own up, set or serve** for a join: the tailnet adapter (`dvm help
  tailnet`) does what dvm needs.
- **Never a real host or person in a fixture or core's docs**: made-up names, `example.com`.

## The bus behind it

core/nats renders the hub's NATS from `dvm __bus` (plumbing): each device with an active join an
nkey user allowed its own names and its joins' spaces' consumers, nothing else; each device a
remote to every hub it joined. A join is the only way onto a hub: no shared passwords. `anfs bus
reload nats` applies a change (a SIGHUP, or a restart when the leaf listener or the feature
flags changed). Until the devices have their own NATS account on the hub (anfs-u8krt, proposal
12), a device's key can still reach any consumer's acks on the hub: join no real device yet.
