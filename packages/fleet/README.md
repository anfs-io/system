# fleet

The fleet tool: a fleet's nodes, and this machine's place in its organisation's fleet
(anfs-k61py, task 5; anfs-e1qgw). A fleet is the fleet nodes one organisation holds; a machine is
in one fleet. Its nodes are a kind, `nodes`, in the organisation's sources: the same clones,
updates and pushes as every other kind (`anfs source pull`, `anfs source push`).

```bash
anfs organization create acme                  # first: the organisation and its sources on this machine
fleet join acme                             # this machine, by its host name, into acme's default source
fleet join acme --source private            # into acme's source private (or ANFS_FLEET_SOURCE=private)
fleet join acme/roberts-mbp --commit        # named, and the entry committed in the source (never pushed)
fleet show [acme]                           # the fleet: its organisation, this node's source, how many nodes
fleet node ls [acme]                        # NODE OS ARCH HOST SINCE SOURCE
fleet node show [[acme/]<node>]             # one entry: its facts, its organisations
cd "$(fleet path)"                          # the clone holding this node's entry
anfs source push acme/private               # push it
fleet leave                                 # machine.yml a file again; the entry stays
```

Every list and show takes `--json` and is a read in the toolkit API (`anfs rpc`).

## The doors

fleet is a front door of its own (anfs-k61py; the names, anfs-mku3m): `install.sh --fleet`
installs Homebrew, the anfs-fleet formula (`anfs-io/tap/anfs-fleet`, on `anfs-core`) and runs
`anfs setup`, which installs this package (the formula's `share/anfs/setup.d/fleet.yml`). From
the agents door or core alone, `ppm install anfs/fleet` brings the anfs-fleet formula with it
(`brew:`), so any order ends with the same machine; the agents door from this one is `ppm install
anfs/agents`. `ppm remove anfs/fleet` uninstalls the formula when ppm installed it (from another
door); one install.sh installed is `anfs implode --all`'s.
Where anfs runs from a checkout (`anfs setup --dev`), ppm leaves the formula out and says so: the
checkout has the setup file already. Either door writes the same repository: the organisation's.

## The nodes

```
nodes/<node>/node.yml        a node's entry: host, os, arch, joined
nodes/<node>/machine.yml     its machine.yml, anfs's format, adopted at join
```

In any source of the organisation (`anfs source list`): its default source (`.anfs`) unless
`fleet join --source` or `ANFS_FLEET_SOURCE` names another, such as a private one. References only,
never a secret. The node's id is its folder's name (`a-z0-9-`). A node in two of the
organisation's sources is an error (`fleet node list` and `join` name both): one physical machine,
one entry. `anfs catalog list nodes` counts them with every other kind.

A machine that lacks one of the organisation's sources (a private one it may not read) has a
partial view: `fleet node list` says which sources it cannot see.

## Joining

`join` needs the organisation on this machine (`anfs organization create`) and the source cloned. It
writes the node's entry, moves `~/.config/anfs/machine.yml` into it and links it back. `anfs
organization` and `anfs source` write that file in place, so they write the entry from then on;
commit it (`--commit`) and push it (`anfs source push`). Nothing else moves: the `*.local.env`
files and agm's `hooks.override.yml` are this machine's overrides and stay local.

A source whose repository is public is said, and asked first (`-y`): a node's entry names its
host, its OS and every organisation and source this machine has. fleet asks GitHub's API,
unauthenticated (`ANFS_FLEET_GITHUB_API`): a public repository answers `private: false`, a private one
is not found. A local directory is not public; a repository GitHub does not answer for (another
host, no network, the rate limit) is asked about too. When `machine.yml` names a private source
whose name must stay private, join into that source, not the public one.

The link is the membership: no other record says which fleet this machine is in. An entry already
there, in any of the organisation's sources (a node rebuilt), wins and stays where it is; a local
`machine.yml` that differs is kept as `machine.yml.before-fleet`, asked first (`-y`). Joining
another fleet or node needs `fleet leave` first.

## Undoing it

`fleet leave` makes `machine.yml` a file again, the entry's content (its entry gone: the
`machine.yml.before-fleet` join kept, else no organisations); the entry stays in its source.
`anfs implode` with the fleet joined removes `~/.config/anfs` and the sources, as with no fleet:
the machine is as before anfs, and the fleet keeps the node's pushed entry.

## Settings

`ANFS_FLEET_SOURCE` (the source a new entry goes to), `ANFS_FLEET_GITHUB_API` and `ANFS_FLEET_GITHUB_TIMEOUT`
(whether a source is public): `fleet config list`.

## Not yet

No `fleet move` (the nodes from one source to another, with their history: core's
`lib/anfs/move.sh`; until then `fleet leave`, the move by git, `fleet join`), no identities (dvm's), tailnets (tsm's), secrets backend or bootstrap credential's reference, no
fleet-wide defaults in the machine's cascade, no federation: the design (the document store's
`items/anfs-k61py-*.fleet.md`, its repository replaced by anfs-e1qgw's) has them, in order.

## Tests

```bash
bats packages/fleet/tests </dev/null
anfs tool validate packages/fleet
```
