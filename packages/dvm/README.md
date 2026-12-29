# dvm

dvm keeps the record of a host that joins hubs: its public keys, and its joins to the hubs it
shares spaces through, where it is a leaf. `anfs device <verb>` is dvm (the command and the
record's kind, `devices/`, keep their names for now).

```bash
anfs device invite third --owner jdoe --spaces acme/ops   # on the hub: prints the line for the leaf
anfs device join acme/third/5f0c...                       # on the leaf: its facts and key, joined
anfs device approve third                                 # on the hub: active; the bus takes its key
anfs device revoke third                                  # on the hub: revoked; the key leaves the bus
anfs device list                                          # DEVICE STATUS OWNER OS JOINS
anfs device show third                                    # the record, identities, joins, posture
dvm validate                                              # the records against their rules
```

Every list and show takes `--json`; another tool reads dvm's lists that way, never the files.
The `dvm` skill (core's `skills/dvm`) tells agents how to use it.

## The model

- **The identity is the host's; the spaces are each join's.** A host has one record per
  organisation, in the source of the spaces it shares there (a laptop that works for two
  organisations has a record in each), and one bus key pair, its own.
- **The inviter is the hub.** A join names its hub (the host whose NATS the leaf
  connects to), the spaces it shares (one source per join: one organisation's spaces), and its
  state: `invited` → `joined` → `active` → `revoked`.
- **Git is the channel, public keys only.** Every step is a commit to the organisation's source,
  pushed; the other host pulls it. Nothing secret is ever in a record: the private half of the
  bus key stays on the host (`~/.local/state/anfs/tools/dvm/bus.nk`, 0600), the invitation's code is a
  one-time nonce whose hash only is recorded, and the tailnet's credential is the adapter's.
- **The bus is filtered by space, per join.** anfs/nats renders a hub's NATS from the active
  joins (`dvm __bus`): each leaf its own NATS account on the hub, given only the consumers
  anfsd's recorder makes for its joins' spaces and their acks, and giving the hub only its own
  stream's API and deliveries. A leaf's NATS gets a remote to each hub it joined, signed with
  its key. A host can be a leaf in one join and the hub of another.

## Records: `devices/<name>/device.yml`

```yaml
# devices/third/device.yml (made up)
# third: dvm's record (anfs/dvm, anfs-u8krt). Public facts only: never a secret.
owner: jdoe                     # an hrm handle, or the organisation itself (its source's name)
os: macos                       # macos or linux
identities:
  tailscale: nAbCdEf1CNTRL      # its tailnet node (from the adapter's facts)
  ssh: SHA256:...               # its SSH host key's fingerprint
  bus: UAB...                   # its bus key's public half (a NATS user nkey)
joins:
  - hub: mini
    spaces: [acme/ops]
    state: active
posture:                        # the first facts, from join: they gate nothing yet
  checked: 2026-12-21T09:00:00Z
  disk_encrypted: true
  os_version: "15.2"
```

The name is the host's name on the bus (its `ANFS_HOST`); `join` refuses an invitation for
another name. A resource like any other (core's AGENTS.md, "Resources: the standard"): found
across the sources by priority, a bare name the highest-priority source's, a lower one shadowed
and reached by `<org>/<name>`.

## The flow

1. **invite** (on the hub): checks the owner (`hrm show`, or the source's own name) and the
   spaces (`wsm ls --json`: they must have ids), writes the join `invited` with the nonce's
   hash, commits and pushes, and prints `anfs device join <source>/<device>/<nonce>`. Pass that
   line to the leaf's person.
2. **join** (on the leaf): pulls, matches the code, gathers the facts (the OS, the tailnet node
   from the adapter, the SSH host key's fingerprint, posture), makes the bus key pair once (the
   nats CLI), writes the public half and the facts, sets `joined`, drops the hash, commits and
   pushes.
3. **approve** (on the hub): pulls, checks the record (the key, the owner, the spaces' ids),
   shows the posture, sets `active`, commits and pushes, and
   applies the bus (`ANFS_DVM_BUS_RELOAD`, `anfs bus reload nats`: the leaf's account added; the
   hub's NATS restarts). The
   leaf then pulls and runs `anfs bus reload nats`: its remote moves to its key. Its node's
   approval on the tailnet is no step of dvm's: the tailnet's deployment authorizes it (its
   `anfs/tailnet` blueprint's `authorized_devices`), where the tailnet approves devices (anfs-zob9x Q6 a).
4. **revoke** (on the hub): sets `revoked`, commits and pushes, applies the bus (its account gone; the hub's
   NATS restarts, so its leaf connection goes), and removes the node from the tailnet when no join of the host is active
   any more in any record here (`--keep-node` keeps it). `--all` revokes every join of the
   record.

Each step logs an event in the machine scope: `io.anfs.device.{invited,joined,approved,revoked}`, and
`device.node.{approved,removed}`, `device.bus.applied`.

## The bus (anfs/nats)

`dvm __bus` (plumbing) prints what anfs/nats's `bus.sh` renders from: this host's key and seed
path, the leaves whose active joins name this host (`leaves`, merged by host: key and space
ids), and the hubs this host joined (`hubs`: records named this host whose key is this
host's). An approved join is the only way onto a hub: there are no shared-password leaves. On
the hub each leaf may use only its own names and its spaces' consumers (anfs/nats's README);
a hub stages each leaf's stream and takes only its spaces from it.

## The tailnet adapter

dvm names no provider. A provider's package puts an executable at
`~/.local/lib/dvm.d/<package>/tailnet` (`links:` in its package.yml), which dvm finds; `dvm help
tailnet` is the contract: `facts` (this host's node as JSON) and `remove
<node>`; 69 when it cannot reach the tailnet (dvm warns and goes on; the record is written).
`ANFS_DVM_TAILNET` overrides it; `off` takes none.

## Validate

`dvm validate [device...]` (the default: `dvm validate`): the validate group's rows,
`THING RULE STATUS DETAIL` (`--json` adds `file`, `field`, `fix`), exit 1 on a fail (`--strict`:
a warn too). A device is a name, `<source>/<name>` or a record's directory (a path); `--staged`
and `--at <rev>` validate the records as git's index or a commit holds them (`dvm git check
pre-commit` runs `--staged`). Fails: an owner hrm does not know (asked through `hrm show`, never
its records), a bus key that is not a user nkey, one key claimed by two hosts, a field or
identity that names a secret, a join's space in another source, an unknown state, a hub that is
not a host's name, an active join with no key. Warns: a space with no id here, an invite left on
a join past invited, a key dvm does not read. An ok row for each record with nothing wrong.

## Settings

`~/.config/anfs/tools/dvm/dvm.env` documents each; this machine's values go in `dvm.local.env` beside it
(`dvm config set NAME=value`).

| Setting | Default | What it does |
| --- | --- | --- |
| `ANFS_DVM_TAILNET` | (empty: discovered) | the tailnet adapter's command line; `off`: none |
| `ANFS_DVM_PUSH` | `true` | push each commit; `false` commits only (`--no-push` once) |
| `ANFS_DVM_BUS_RELOAD` | `anfs bus reload nats` | what approve and revoke run to apply the bus; empty: nothing |
| `ANFS_DVM_SSH_HOST_KEY` | `/etc/ssh/ssh_host_ed25519_key.pub` | the host key whose fingerprint join records |
| `ANFS_DVM_POSTURE` | `on` | gather the first posture facts at join (they gate nothing) |
| `ANFS_DVM_NODE_REMOVE` | `last` | revoke removes the node when the last active join goes; `never` |

## Never

dvm never writes a private key, a password or a token into a record or a commit, never prints
the bus seed, never runs the tailnet's own up/set/serve (the adapter only reads facts and calls
the tailnet's API to remove a node), and never restarts a service itself: applying the bus
is `ANFS_DVM_BUS_RELOAD`'s.

## Not built yet

A posture failure policy (posture is facts only), the other recommendations of anfs-6kaf3, and
offboarding a person across hrm and dvm.

## Tests

`timeout 600 bats tests/<file>.bats </dev/null` with `ANFS_PCM_*` unset: `dvm` (the flow between
made-up hosts in temp HOMEs, the fixture organisations in `tests/fixtures` as bare remotes; stub
nats, tailnet and reload) and `bus` (the same flow on real nats-server processes on loopback ports
in the test's temp directory: two hubs, a space not shared does not pass; a leaf's key on a
leaf connection that obeys no permissions of its own, `tests/rawleaf.py`, refused all but its own; skipped
without the pinned nats-server and nats CLI). `anfs tool validate dvm` checks the
tool against the standard.
