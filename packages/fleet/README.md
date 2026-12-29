# fleet

The fleet tool: a fleet's nodes, and this machine's place in its organisation's fleet
(anfs-k61py, task 5; anfs-gu7u9). A fleet is the fleet nodes one organisation holds; a machine is
in one fleet. A fleet is instances, so it is kept in a repository of one of the organisation's
spaces (anfs-mh1cm's rule: `.anfs` the organisation, a source definitions, a space's repository
instances): its operations space's, `<organization>/operations`, unless a setting names another.
wsm installs and clones the space; `fleet pull` pulls the fleet's repository; pushing it is yours.

```bash
anfs organization create acme              # first: the organisation on this machine
wsm install acme/operations                # its operations space, and its repository cloned
fleet join acme                            # this machine, by its name on the bus, into acme/operations
fleet join acme/mbp2 --commit              # named, and the entry committed in the repository (never pushed)
fleet join acme --repository acme/technical/infra   # another space's repository of acme's
fleet show [acme]                          # the fleet: its repository, tailnet, hub, this node, how many nodes
fleet node ls [acme]                       # NODE OS ARCH HOST SINCE REPOSITORY
fleet node show [[acme/]<node>]            # one entry: its facts, its organisations
fleet node validate [acme]                 # the entries and fleet.yml against their rules
fleet pull [acme]                          # bring the fleet's repository up to its upstream
wsm repo push acme/operations              # push it
fleet leave                                # machine.yml a file again; the entry stays
```

Every list and show takes `--json` and is a read in the toolkit API (`anfs rpc`). A list's and a
show's repository is the key `source` in `--json` (the repository's wsm id), the key the ui's
typed reads know until the SDK's next rebuild renames it.

## The doors

fleet is a front door of its own (anfs-k61py; the names, anfs-mku3m): `install.sh --fleet`
installs Homebrew, the anfs-fleet formula (`anfs-io/tap/anfs-fleet`, on `anfs-core`) and runs
`anfs setup`, which installs this package (the formula's `share/anfs/setup.d/fleet.yml`). From
the agents door or core alone, `ppm install anfs/fleet` brings the anfs-fleet formula with it
(`brew:`), so any order ends with the same machine; the agents door from this one is `ppm install
anfs/agents`. `ppm remove anfs/fleet` uninstalls the formula when ppm installed it (from another
door); one install.sh installed is `anfs implode --all`'s.
Where anfs runs from a checkout (`anfs setup --dev`), ppm leaves the formula out and says so: the
checkout has the setup file already. Either door writes the same repository: the organisation's operations space's.

## The fleet's repository

```
fleet/fleet.yml                  the fleet: tailnet (name, target: pim's), hub (a node), defaults
                                 for its nodes, rules (the hand-written block of tailnet rules)
fleet/nodes/<node>/node.yml      a node's entry: host, os, arch, joined
fleet/nodes/<node>/machine.yml   its machine.yml, anfs's format, adopted at join
```

The repository: `fleet join --repository`, else `ANFS_FLEET_REPOSITORY`, else
`<organization>/operations`; each a space of the organisation with one repository, or a
repository's id (`wsm repo list`), the organisation's own (the setting names one organisation's:
any other's fleet is in its operations space). It is found through wsm (`wsm repo list --json`),
as pim finds its deployments; fleet's layer may not depend on wsm's, so it calls it when it is
installed and says how to install it when it is not. References only, never a secret. The node's
id is its folder's name (`a-z0-9-`), by default this host's name on the bus (`ANFS_HOST`, else the
short host name). A node in two of the organisation's repositories is an error (`fleet node list`,
`join` and `node validate` name both): one physical machine, one entry. The nodes are no catalog
kind (instances, not definitions): `fleet node list` counts them.

`fleet.yml` is read (`fleet show`'s tailnet and hub) and validated (`fleet node validate`: its
keys, the tailnet a map of name and target, the target `<organization>/<name>`, the hub one of the
fleet's nodes); none is no error. Nothing is derived from it yet: the tailnet's policy, each
node's `serve.yml` and a service's public DNS are badger's later parts.

A machine that has not installed the operations space has no view of the fleet: `fleet node list`
says so, with the `wsm install` that gives it one.

## Joining

`join` needs the organisation on this machine (`anfs organization create`) and the operations
space installed (`wsm install <organization>/operations`; not defined: `wsm create -i`). It
writes the node's entry, moves `~/.config/anfs/machine.yml` into it and links it back. `anfs
organization` and `anfs source` write that file in place, so they write the entry from then on;
commit it (`--commit`) and push it. Nothing else moves: the `*.local.env` files and agm's
`hooks.override.yml` are this machine's overrides and stay local.

A repository that is public is said, and asked first (`-y`): a node's entry names its host, its
OS and every organisation and source this machine has. fleet asks GitHub's API, unauthenticated
(`ANFS_FLEET_GITHUB_API`), for the URL wsm gives: a public repository answers `private: false`, a
private one is not found. A local directory is not public; a repository GitHub does not answer for
(another host, no network, the rate limit) is asked about too.

The link is the membership: no other record says which fleet this machine is in. An entry already
there, in any of the organisation's repositories (a node rebuilt), wins and stays where it is; a
local `machine.yml` that differs is kept as `machine.yml.before-fleet`, asked first (`-y`). Joining
another fleet or node needs `fleet leave` first.

## Pulling

wsm clones a space's repositories and never pulls them. `fleet pull` brings the fleet's
repositories (the operations space's, and any other of the organisation's holding `fleet/`) up to
their upstream as `anfs source pull` does a source (core's `anfs_repo_update`): fast-forwarded, or
this machine's commits rebased onto it when that applies cleanly, else nothing changed and they
are named; one with uncommitted changes is refused. `-n` is the plan, as of the last fetch.

## Undoing it

`fleet leave` makes `machine.yml` a file again, the entry's content (its entry gone: the
`machine.yml.before-fleet` join kept, else no organisations); the entry stays in the repository.
`anfs implode` with the fleet joined removes `~/.config/anfs`, as with no fleet: the machine is as
before anfs, and the fleet keeps the node's pushed entry.

## Settings

`ANFS_FLEET_REPOSITORY` (the space or repository a new entry goes to), `ANFS_FLEET_GITHUB_API` and
`ANFS_FLEET_GITHUB_TIMEOUT` (whether a repository is public): `fleet config list`.

## Not yet

No identities (dvm's), tailnet render (pim's `anfs/tailnet`), services, fleet devices, secrets
backend or bootstrap credential's reference, no fleet-wide defaults in the machine's cascade, no
federation: badger (anfs-gu7u9) and the fleet design (the document store's
`items/anfs-k61py-*.fleet.md`) have them, in order.

## Tests

```bash
bats packages/fleet/tests </dev/null
anfs tool validate packages/fleet
containers/ui/bin/plugin-test packages/fleet/ui
```
