---
name: dvm
description: How to join a host to a hub as a leaf with dvm (anfs device) - invite on the hub, join on the leaf, approve and revoke on the hub - and read a host's record (devices/<name>/device.yml in an organisation's source - owner, os, public identities, joins with their spaces and state, posture facts; never a secret). Use when asked to add a machine or laptop to an organisation, share spaces with a host over the bus, approve or revoke a leaf's join, find which hosts reach a space, or fix what `dvm validate` reports; not for people (hrm) or for running the tailnet's own commands.
---

# dvm: hosts and their joins

**dvm** (`anfs device <verb>`; the command and the record's kind, `devices/`, keep their names
for now) owns a host's record and its joins, in which it is a leaf of a hub:

- **The record**: `devices/<name>/device.yml` in an organisation's source, a resource like any
  other. The name is the host's name on the bus (`ANFS_HOST`). One record per organisation the
  host works for, in the source of the spaces it shares there.
- **A join**: a hub (the host the leaf's NATS connects to), the spaces it shares (one source's),
  and its state, `invited` → `joined` → `active` → `revoked`.

The identity (the OS, the tailnet node, the SSH host key, the bus key) is the host's; the
spaces are each join's. Git is the channel: every step is a commit to the source, pushed, that
the other host pulls. `dvm --help` and `dvm <command> --help` have every option.

## Reading

```bash
anfs device list            # DEVICE STATUS OWNER OS JOINS (--json: identities, path)
anfs device show third      # the record, its identities, joins and posture
dvm validate                # what is wrong with the records; exit 1 on a fail
```

## Joining a host to a hub

```bash
# on the hub (the host whose bus the leaf will share):
anfs device invite third --owner jdoe --spaces acme/ops
# prints the one line for the leaf:  anfs device join acme/third/<nonce>

# on the leaf:
anfs device join acme/third/<nonce>

# on the hub again:
anfs source pull acme && anfs device approve third

# on the leaf, once approved (its remote moves to its key):
anfs source pull acme && anfs bus reload nats
```

- **The owner** is an hrm handle (`hrm show <handle>` must find it), or the organisation itself
  (its source's name) for its own hosts.
- **The spaces** are wsm's names (`wsm ls`), of one source, each with an id: a join shares one
  organisation's spaces. A host that works for two organisations joins twice, a record in
  each source.
- **The code is not a credential**: a one-time nonce whose hash only is in the record. Pass it to
  the leaf's person as is; it is spent at join.
- **Approve only what the person asked for.** Approving gives the leaf's key the join's spaces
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

The node leaves the tailnet when no join of the host is active any more. A join whose hub is
another host is applied there when that host pulls and runs `anfs bus reload nats`.

## Never

- **Never a secret in a record**: no private key, password or token. The bus key's private half
  stays on the host (`~/.local/state/anfs/tools/dvm/bus.nk`, 0600): never read, print or copy it. `dvm
  validate` fails a field named like a secret.
- **Never edit `state:` by hand** to grant access: use approve and revoke, which commit, apply
  the bus and log the events.
- **Never run the tailnet's own up, set or serve** for a join: the tailnet adapter (`dvm help
  tailnet`) does what dvm needs.
- **Never a real host or person in a fixture or core's docs**: made-up names, `example.com`.

## The bus behind it

anfs/nats renders the hub's NATS from `dvm __bus` (plumbing): each leaf with an active join its
own NATS account on the hub (`DEVICE_<device>`), given only its joins' spaces' recorder consumers
and their acks; each leaf a remote to every hub it joined. A join is the only way onto a hub:
no shared passwords. `anfs bus reload nats` applies a change (a SIGHUP, or a restart when the
leaf listener, the feature flags or the accounts changed: approve and revoke restart the hub's
NATS).
