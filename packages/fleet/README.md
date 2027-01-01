# fleet

The fleet tool: a fleet's nodes, and this machine's place in its organisation's fleet
(anfs-k61py, task 5; anfs-gu7u9). A fleet is the fleet nodes one organisation holds; a machine is
in one fleet. A fleet is instances, so it is kept in `fleet/` of the organisation's repositories
that hold instances (anfs-mh1cm's rule: `.anfs` the organisation, a source definitions, a space's
repository instances; anfs-imyze: a repository entry with `instances: true` in its `space.yml`, and
`fleet/` at its top). No space's name means anything: wsm finds it (`wsm repo find fleet`). wsm
installs and clones the space; `fleet pull` pulls the fleet's repositories; pushing them is yours.

```bash
anfs organization create acme              # first: the organisation on this machine
wsm install acme/operations                # a space with a repository that holds instances
wsm repo list --instances --space acme     # acme's repositories that hold instances, and what each holds
fleet create acme                          # a fleet of one: fleet.yml (its hub this node), this machine joined
fleet create acme --url git@github.com:acme/acme-operations.git   # none holds instances: one made through wsm
fleet join acme --repository acme/operations/ops    # the first: names the repository; fleet/ made there
fleet join acme                            # the next: this machine, by its name on the bus, where the fleet is
fleet join acme/mbp2 --commit              # named, and the entry committed in the repository (never pushed)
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
checkout has the setup file already. Either door writes the same repository: the one wsm finds.

## The fleet's repository

```
fleet/fleet.yml                  the fleet: tailnet (name, target: pim's), hub (a node), defaults
                                 for its nodes, rules (the hand-written block of tailnet rules)
fleet/nodes/<node>/node.yml      a node's entry: host, os, arch, joined
fleet/nodes/<node>/machine.yml   its machine.yml, anfs's format, adopted at join
```

The repository a join writes: the one holding the node's entry already, else `fleet join
--repository` (one of the organisation's repositories that hold instances, `wsm repo list
--instances`, or a space with one), else wsm's answer (`wsm repo find fleet --write --space
<organization>`: the nearest repository up the space tree holding `fleet/`, else the
organisation's only one), else none: the first join names it, and the `fleet/` it makes there is
the declaration. Several may hold the fleet (a department's, a region's: one a space): a read
takes them all (`wsm repo find fleet`, the union), and a join where none is nearer names its own.
No setting and no space's name says where it is. fleet's layer may not depend on wsm's, so it
calls wsm when it is installed and says how to install it when it is not. References only, never a secret. The node's
id is its folder's name (`a-z0-9-`), by default this host's name on the bus (`ANFS_HOST`, else the
short host name). A node in two of the organisation's repositories is an error (`fleet node list`,
`join` and `node validate` name both): one physical machine, one entry. The nodes are no catalog
kind (instances, not definitions): `fleet node list` counts them.

`fleet.yml` is read (`fleet show`'s tailnet and hub) and validated (`fleet node validate`: its
keys, the tailnet a map of name and target, the target `<organization>/<name>`, the hub one of the
fleet's nodes); none is no error. Nothing is derived from it yet: the tailnet's policy, each
node's `serve.yml` and a service's public DNS are badger's later parts.

A machine that has not installed a space whose repository holds instances has no view of what it
holds: `fleet node list` says so, with the `wsm install` that gives it one.

## Joining

`join` needs the organisation on this machine (`anfs organization create`) and a repository that
holds instances installed (`wsm install <space>`; none flagged: `instances: true` on one's entry in
its `space.yml`). It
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

## A fleet of one, at setup

Every installation is a fleet from its first setup (badger anfs-gu7u9, anfs-zc92a): anfs setup's
fleet step (this package's `onboard:`, install.sh; after your settings repository, core's repo
step, which makes your organisation) runs `fleet create <your organisation>`, so this machine is
the first member of its organisation's fleet and its hub (`hub:` in `fleet.yml`). When the
organisation has a fleet already, the step joins it instead (`fleet join`, anfs-3jn85). The one
question, asked only when none of the organisation's repositories holds instances, is where the
fleet's records go: a private repository's address (`--fleet-remote`), made through wsm (`wsm
create <organization>/operations`, `wsm repo create ... --instances`) and cloned here; its remote
is yours to make, and nothing is pushed. A step that cannot finish fails setup. The agents door
installs the fleet tool too (`distro/share/anfs/setup.d/agents.yml`), so every door has the step.

`fleet create` refuses (73) an organisation that has a fleet (join it), says 69 with the `--url`
to give when none of its repositories holds instances, and `-n` says every step.

## Secrets and the bus at a join

A join, and a create, then make this host's key and its reading of the organisation's secrets
through core's contract (`anfs secret setup <org>`: the key, and the organisation's file when it
has none, this host its first reader; then `anfs secret reader add <org>`), each committed in the
organisation's `.anfs` with `--commit`; you push it. No secrets manager on the host: said, skipped.
A host the secrets cannot take (they have values, and this host is no reader yet) fails the join's
last step, with the command a reader runs (`anfs secret reader add <org> <key> --name <node>`).

The bus link to the fleet's hub (holly anfs-1ny19: `fleet.yml`'s `hub:` is the role, so moving the
hub is one change there): a join whose fleet's hub is another node says the hub's steps, `dvm
invite <node> --owner <org> --spaces <org>` on the hub (the organisation's root space: the whole
organisation, dresser anfs-74cd8), then `fleet join <org> --invite <code>` here (dvm join, committed,
not pushed), then `dvm approve <node>` on the hub. A join of a machine joined already does only
these two steps. Never a tailnet change.

## Pulling

wsm clones a space's repositories and never pulls them. `fleet pull` brings the fleet's
repositories (every one of the organisation's holding `fleet/`, and the one a join would write) up to
their upstream as `anfs source pull` does a source (core's `anfs_repo_update`): fast-forwarded, or
this machine's commits rebased onto it when that applies cleanly, else nothing changed and they
are named; one with uncommitted changes is refused. `-n` is the plan, as of the last fetch.

## Undoing it

`fleet leave` makes `machine.yml` a file again, the entry's content (its entry gone: the
`machine.yml.before-fleet` join kept, else no organisations); the entry stays in the repository.
`anfs implode` with the fleet joined removes `~/.config/anfs`, as with no fleet: the machine is as
before anfs, and the fleet keeps the node's pushed entry.

## Settings

`ANFS_FLEET_GITHUB_API` and `ANFS_FLEET_GITHUB_TIMEOUT` (whether a repository is public): `fleet
config list`. Where the fleet is is no setting (anfs-imyze): wsm finds it.

## Not yet

No identities beyond the bus's (dvm's), tailnet render (pim's `anfs/tailnet`), services, fleet devices, secrets
backend or bootstrap credential's reference, no fleet-wide defaults in the machine's cascade, no
federation: badger (anfs-gu7u9) and the fleet design (the document store's
`items/anfs-k61py-*.fleet.md`) have them, in order.

## Tests

```bash
bats packages/fleet/tests </dev/null
anfs tool validate packages/fleet
containers/ui/bin/plugin-test packages/fleet/ui
```
