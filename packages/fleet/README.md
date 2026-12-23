# fleet

The fleet tool: a fleet's nodes, and this machine's place in its owner's `.fleet` repository
(anfs-k61py, task 5; its first version). A fleet is the fleet nodes one owner holds, an account
(a person or an organisation); a machine is in one fleet.

```bash
fleet join rjayroach                        # this machine, as its host name, into github.com/rjayroach/.fleet
fleet join rjayroach/roberts-mbp --commit   # named, and the entry committed in the clone (never pushed)
fleet join acme/node1 --origin ~/src/fleet  # a fleet that is not on GitHub: a git URL or a directory
fleet show                                  # the fleet: owner, origin, clone, this node, how many nodes
fleet node ls                               # NODE OS ARCH HOST SINCE
fleet node show [<node>]                    # one entry: its facts, its organisations
cd "$(fleet path)"                          # the clone, to push or edit
fleet leave                                 # machine.yml a file again; the entry stays
```

Every list and show takes `--json` and is a read in the toolkit API (`anfs rpc`).

## The two doors

fleet is a front door of its own (anfs-k61py): `install.sh --fleet` installs Homebrew, the fleet
formula (`anfs-io/tap/fleet`, on `anfs-core`) and runs `anfs setup`, which installs this package
(the formula's `share/anfs/setup.d/fleet.yml`). From the anfs door, `ppm install anfs/fleet`
brings the fleet formula with it (`brew:`), so either order ends with the same machine; the anfs
door from this one is `ppm install anfs/anfs-temp`. `ppm remove anfs/fleet` uninstalls the formula
when ppm installed it (from the anfs door); one install.sh installed is `anfs implode --all`'s.
Where anfs runs from a checkout (`anfs setup --dev`), ppm leaves the formula out and says so: the
checkout has the setup file already.

## The fleet's repository

```
fleet.yml                    the fleet's own file: owner:
nodes/<node>/node.yml        a node's entry: host, os, arch, joined
nodes/<node>/machine.yml     its machine.yml, anfs's format, adopted at join
```

References only, never a secret. The node's id is its folder's name (`a-z0-9-`).

## Joining

`join` clones the owner's `.fleet` (core's `ANFS_GITHUB` and `ANFS_GITHUB_SSH` make its URL;
`--origin` names another) into `~/.local/share/fleet/<owner>`, or uses the clone there; an empty
repository is a new fleet, its `fleet.yml` written. It writes the node's entry, moves
`~/.config/anfs/machine.yml` into it and links it back. `anfs organization` and `anfs source`
write that file in place, so they write the fleet's copy from then on; commit and push it in the
clone. Nothing else moves: the `*.local.env` files and agm's `hooks.override.yml` are this
machine's overrides and stay local.

The link is the membership: no other record says which fleet this machine is in. An entry already
there (a node rebuilt) wins; a local `machine.yml` that differs is kept as
`machine.yml.before-fleet`, asked first (`-y`). Joining another fleet or node needs `fleet leave`
first.

## Not yet

No kind (the fleet's repository is no source, so `anfs catalog` would find nothing), no pull or
push of its own, no identities (dvm's), tailnets (tsm's), secrets backend or bootstrap
credential's reference, no fleet-wide defaults in the machine's cascade, no federation: the
design (the docs store's `items/anfs-k61py-*.fleet.md`) has them, in order.

## Tests

```bash
bats packages/fleet/tests </dev/null
anfs tool check packages/fleet
```
