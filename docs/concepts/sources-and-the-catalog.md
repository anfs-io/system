# Sources and the catalog

Everything anfs installs, a package, a container, a machine image, a skill, comes from a git
repo: anfs's own (`anfs/kernel`, `anfs/extensions`), an organisation's, and yours. Each of those
is a **source**, and each belongs to an **organisation**. When two of them define the same thing,
yours wins, so you can change anything that
ships with anfs without forking it: put your version in your own repo. This page is how sources
are listed, how a name is found among them, and how your repo layers over a shared one.

```mermaid
flowchart LR
  D["the tool's own list<br/>anfs: kernel, extensions (read-only)"] --> MERGE
  O["~/.config/anfs/organizations/ORG.yml<br/>each organisation's organization.yml"] --> MERGE
  M["~/.config/anfs/machine.yml<br/>this machine's"] --> MERGE
  MERGE["one priority order"] --> CLONES["~/.local/share/anfs/sources/ORG/SOURCE/"]
  CLONES --> CAT[("the catalog")]
  CAT -->|"git"| L1["you/git"]
  CAT -->|"git"| L2["anfs/git"]
  L1 -. "ppm: both layers, yours first" .-> PPM["ppm install git"]
  L2 -.-> PPM
```

## Organisations and sources

An **organisation** is a namespace: every address names one (`anfs/pcm`, `lgat/solana`). It is
known by its own name everywhere: `name:` in its `organization.yml`, else the GitHub account its repositories are in. A
**source** is one repository of an organisation, `<org>/<label>`, checked out at
`~/.local/share/anfs/sources/<org>/<label>`. Every organisation has its **default source**
`<org>/anfs`, the `.anfs` repository of its GitHub account. anfs-io's are `anfs/anfs`, `anfs/kernel`
(the repository `system`) and `anfs/extensions` (the repository `stack`). An address never names
a source: a resource in any of an organisation's sources is `<org>/<name>`.

## The lists

Three layers, merged, the lowest first; a higher layer's value of a key wins:

| Layer | File | Holds | Written by |
| --- | --- | --- | --- |
| the tool's (`default`) | `machine.yml` inside the installed anfs, never in `~/.config` | the organisation `anfs` (origin `anfs-io`, `resolve: auto`) and its sources `kernel`, `extensions` | a release of anfs |
| an organisation's (`org`) | `~/.config/anfs/organizations/<org>.yml`, a link to `organization.yml` at the top of its default source | its sources, complete, and optionally its `name:` | the organisation, in its repo |
| this machine's (`machine`) | `~/.config/anfs/machine.yml` | which organisations are on this machine, sources only it has, and every override | `anfs organization` and `anfs source` only |

```yaml
# ~/.config/anfs/machine.yml
organizations:
  you: {resolve: auto, priority: 1}
  lgat: {origin: lgat-io, priority: 2}
  anfs:
    ui: true
    sources:
      kernel: {ref: v0.50.0}          # an override of the tool's anfs/kernel
```

```yaml
# organization.yml at the top of anfs-io/.anfs, linked as ~/.config/anfs/organizations/anfs.yml
name: anfs
sources:
  anfs: {origin: .anfs}
  kernel: {origin: system}
  extensions: {origin: anfs-extensions}
```

An organisation's keys: `origin` (its GitHub account; default its name), `resolve`, `priority`,
`ui` (`true`: the ui shows it; for now the dashboard lists every organisation), `sources`. A source's keys: `origin` (a repository's name at the
organisation's GitHub account, default its label; with a `:` or `/`, a git URL or a directory), `ref`,
`clone` (`false`: declared, not cloned here). The URL is
`https://github.com/<organisation's origin>/<source's origin>` (`ANFS_GITHUB` for another host,
`ANFS_GITHUB_SSH=true` for ssh). The machine's key for an organisation must be the name it
declares: `anfs source pull` refuses one that calls itself otherwise.

**Priority** is a plain number on an organisation: 1 wins over 2. Organisations with one come
first, then the machine's others in their order, the tool's own last; within an organisation its
default source comes first, then its declaration's order. `anfs organization list` shows the
organisations, `anfs source list` every source in that order and where it stands; `anfs source
update` clones and pulls (it never drops a commit you have not pushed); `anfs source push` pushes.

**resolve** is `explicit` unless stated: only a full name (`lgat/solana`) reaches the
organisation's resources, a bare name (`solana`) does not. `resolve: auto` lets a bare name and a
dependency resolve to them (the tool's own list states it for `anfs`). So every host can clone
every organisation, and only the ones you choose answer bare names.

| Command | Does |
| --- | --- |
| `anfs organization create <name> [<origin>] [--resolve auto] [--priority <n>]` | adds it to this machine's list, clones its `.anfs`, links its `organization.yml`, clones the sources it declares |
| `anfs organization remove <name>` | takes it (or this machine's override of the tool's own) off; checkouts are left |
| `anfs organization list`, `show [<name>] [--json]` | the organisations; the merged view, each value's layer named |
| `anfs organization update <name> <field>=<value>...` (origin, resolve, priority, ui) | an empty value (`ui=`) takes the field off |
| `anfs source create <org>/<label> [<origin>]` | a source only this machine has (a directory is linked, never pulled) |
| `anfs source remove <org>/<label>` | a machine-added one goes; a declared one gets `clone: false` |
| `anfs source update <org>/<label> <field>=<value>...` (origin, ref, clone) | an empty value (`ref=`) takes the field off |
| `anfs source list`, `show <org>/<label>`, `pull [<id>...]`, `push`, `install` | where they stand; clone and pull; push; install everything a source holds |
| `anfs source path [<source>]`, `cd [<source>]` | a source's clone (`<org>/<label>`, or a label alone when one source has it), the sources' directory with none; `cd` changes into it (the `anfs` shell function) |
| `anfs file show --source <org>/<label> [<path>]` (or `--repo <space>/<repo>`) | a tracked file or directory of a source or a space's repository, read-only: never an untracked or ignored file, a secret's refused with a note; the ui's `/<org>/sources/<label>/<path>` and `/<org>/<space>/repos/<repo>/<path>` pages show them |
| `anfs url <path>` | a local path's page in the ui, on the tailnet: a docs store's record or document, a space's repository's file, a source's |

## Adding an organisation

An organisation keeps its anfs record in its `.anfs` repository: its packages, containers,
machines, skills and spaces, and the `organization.yml` naming its other sources. So adding one
takes only its name:

```sh
anfs organization create acme                  # github.com/acme/.anfs, at sources/acme/anfs
anfs organization create roteoh maxcole        # name roteoh, GitHub account maxcole
anfs source create acme/tools                  # github.com/acme/tools, at sources/acme/tools
anfs source pull acme/tools
```

The URLs use https, as the shipped sources do; with `ANFS_GITHUB_SSH=true` a source is cloned over
ssh, for one you push to.

### Private sources

An organisation's `.anfs` is usually public. What only some may read goes in a private repository
that is one more source of the organisation, not a separate kind of thing: its resources keep
their addresses (`acme/<name>`), since an address never names a source.

```yaml
# organization.yml at the top of acme/.anfs
name: acme
sources:
  anfs:    {origin: .anfs}           # public: packages, spaces
  private: {origin: .anfs-private}   # private: what only some may read
```

- A machine that may read it has both clones (`sources/acme/anfs`, `sources/acme/private`). One
  that may not lacks that source and sees the rest: a partial view, and a valid one.
- When the private repository's name must stay private too, leave it out of the public
  `organization.yml` and add it on each machine that may read it: `anfs source create acme/private
  .anfs-private` writes this machine's `machine.yml` only.
- Any kind may live there: packages, spaces, containers, a person's own config.
  A name two of an organisation's sources both define is refused, with a warning naming both.
- To move resources from one to the other, use their tool's `move` where it has one (`ppm move`,
  `wsm move`): their history moves with them.

In the dashboard every organisation has its own pages, at `/<name>`: its home, its spaces, its
items and events, and its catalog (packages, containers, images, skills, blueprints and targets).
Its home is its root space, the space named as it is, and the root space's pages follow its name
(`/acme/items`, `/acme/containers`). Every other space is at its path, and its pages after it:
`/acme/technical`, `/acme/technical/docs`, `/acme/clients/bigco/items`; `/acme/spaces` lists them.
A page's name ends a space's path, so no space may be named as one: the name of every kind anfs
knows (`packages`, `containers`, `images`, `skills`, `spaces`, `items`, `docs`, `register`,
`blueprints`, `targets` and the rest: `anfs kind list` lists them) and `events`. `wsm create`
and `wsm validate` say so if you try one.
Pick one from the switcher beside the brand; the dashboard remembers it and opens there next time.
So a few words cannot be an organisation's name, because the dashboard's own pages sit there:
`about`, `admin`, `commands`, `controllers`, `help`, `jobs`, `new`, `plugins`, `restart`,
`updates` and `vendor` (the list is core's `distro/lib/anfs/reserved-names`). Nor can `all`,
an organisation's or a space's at any level: wsm takes it as every space (`--space all`). `anfs
organization create`, `wsm create` and `wsm validate` say so if you try one.

To see what your sources hold from a terminal, of every kind or of the ones you name, run `anfs
catalog list`; `anfs kind list` lists the kinds themselves, with the tool for each:

```sh
anfs catalog list blueprints --organization=acme
anfs catalog list packages skills
anfs catalog list targets --json
anfs kind list
```

The catalog is what your sources hold; what is on this machine (installed, running) is each
kind's tool's own list (`ppm list`, `pcm list`).

## Following a release

A source follows its default branch (main) unless you give it a **ref**: a tag or a branch.
anfs is released as one version, core, anfsd and the event spec together, and each release is a
tag (`v0.50.0`), so a ref is how a machine stays on the release while another follows main:

```sh
anfs source update anfs/kernel ref=v0.50.0    # machine.yml gets anfs: {sources: {kernel: {ref: v0.50.0}}}
anfs source pull anfs/kernel             # fetches the tags and checks v0.50.0 out
anfs source update anfs/kernel ref=         # back to main at the next source pull
```

`anfs source list` shows the tag a source is at in its BRANCH column, and `anfs source show
<org>/<label>` says its ref and whether it is checked out. A tag is checked out as it is (git
calls that detached); if you made commits on it that no branch holds, `source pull` leaves it
alone and tells you how to keep them. Between releases, main's versions are the next release's
pre-releases (`0.51.0-dev.3`), which ppm orders below the release itself, so when 0.51.0 is out
`ppm list` shows what it brings as outdated. See [anfs/core's README](../../packages/core/README.md).

Installed with Homebrew, `anfs setup` sets this ref for you, to the tag of the release you
installed. After `brew upgrade`, `ppm upgrade` moves it to the new release's tag, so the source
and the installed anfs stay in step; a ref you set to a branch or a newer tag is left as it is.

## Resources, kinds and the catalog

A source holds **resources**, one directory each, grouped by **kind** (the top-level
directory). Merged across sources by priority, they are **the catalog**: everything installable.

| Kind | Tool | A resource |
| --- | --- | --- |
| `packages/` | ppm | `packages/<name>/package.yml` |
| `containers/` | pcm | `containers/<name>/compose.yml` and `container.yml` |
| `machines/` | pmm | `machines/<name>/machine.yml` |
| `images/` | pmm | `images/<name>/image.yml` |
| `skills/` | psm | `skills/<name>/SKILL.md` |
| `spaces/` | wsm | any directory under `spaces/` with a `space.yml` |
| `stacks/` | anfs | `stacks/<name>/stack.yml` |
| `people/` | hrm | `people/<handle>/person.yml`: a person's record, read where it is |
| `devices/` | dvm | `devices/<name>/device.yml`: a host's record and its joins to hubs, read where it is |
| `routines/` | agm | `routines/<name>/routine.yml`: timed and triggered work a space runs by naming it in its `agm.routines` (read where it is, never installed) |
| `releases/` | vrm | `releases/<name>/release.yml`: a release's parts, in order (read where it is, never installed) |
| `blueprints/` | none in core | `blueprints/<name>/blueprint.yml`: a kind of infrastructure made outside this machine (OpenTofu), its contract beside an implementation per provider; a tool outside core applies it |
| `targets/` | none in core | `targets/<name>/target.yml`: a place to make it (a cloud or DNS account) and how to reach it, credentials as references |
| `feeds/` | anfs | `feeds/<name>/feed.yml` and its `fetch`: a public list (a catalog of models, say) fetched into one database on this machine, a table each, its rows checked against a schema (read where it is, never installed) |

A source has any of them, and nothing else is required. `anfs source install <source>` installs
everything it holds, tool by tool. People are not installed: hrm, which keeps track of the people
you work with, reads their records from the sources, and a space's `space.yml` says who sits in
it (`hrm.people`). Hosts' records are not installed either: dvm reads them, and
`anfs device join` adds one of your hosts to a hub.

Feeds are not installed either. A feed says what its rows are (a schema of the sources, such as
`anfs/model`) and has a small program, its `fetch`, that knows where the list is and prints a row
for each thing in it. `anfs feed refresh` runs each one (asking only for what changed since the
last time), checks every row against the schema, and loads the feed's table in one database on
this machine (`anfs path show feeds`); a list that cannot be reached, or rows that are wrong, leave
the last good load as it was. The routine `anfs/feeds` does it once a day. `anfs feed list` says
what each has loaded, `anfs feed create` starts one of your own.

## Finding a name

One rule for every kind:

1. **The origins, in order**: the tool's local directory when it has one (pcm's
   `~/.config/anfs/tools/pcm/containers/`, pmm's `~/.config/anfs/tools/pmm/machines/` and `images/`: the origin
   `local`), then the sources holding the kind's directory, in priority order.
2. **The same name in two origins: the higher wins.** The other is shadowed: listed, but never
   what the bare name means. `<org>/<name>` names exactly one (`anfs/postgres`), whichever of the
   organisation's sources holds it; a name two sources of one organisation define is refused.
3. **A dependency resolves in its dependent's origin or a lower one.** A package of `lgat` may
   depend on one of `anfs`; one of `anfs` (the tool's own, last) may not depend on `lgat`. This holds for ppm's
   `depends:`, a stack's `stacks:`, an image's `from:`, and a container's `depends_on` (its container.yml) and
   `depends:`.

## Layering: packages only

For packages, every source's copy of a name is a **layer**, and `ppm install <name>` installs
all of them, highest first. A file the higher layer links is skipped by the lower one. So your
repo can ship one file of `git` (your `.gitconfig`) and take the rest from `anfs/git`.

| Command | Installs |
| --- | --- |
| `ppm install git` | every layer of `git`: `you/git`, then `anfs/git` |
| `ppm install anfs/git` | that layer only |

Every other kind does not layer: the highest-priority resource is the one.

## Your own repo

Your repo is the default source of your own organisation: the highest-priority organisation of
this machine's list that a bare name reaches (`resolve: auto`, priority 1). `anfs setup` makes
one (a local git repo with an `organization.yml` naming the organisation),
and `install.sh --repo <url>` puts an existing one in place on a new machine. A `core` package
in it is a layer of `anfs/core`, so the settings it ships win over the defaults; the list of
organisations is never in a repo, only in `~/.config/anfs/machine.yml`. (Before anfs 0.52 this
package was called `anfs`; rename it with `git mv packages/anfs packages/core`, commit, then run
`ppm upgrade`.) See [anfs/core's README](../../packages/core/README.md)
and [ppm's README](../../packages/ppm/README.md).

## Stacks

A stack is a manifest of resources installed together. It names no host; it is a resource
like any other, found by the same rule.

```yaml
# stacks/rails/stack.yml
version: 0.2.0
description: the rails app and what it runs on
stacks: [lgat/base]                # installed first
packages: [anfs/ruby, anfs/rails]
skills: [lgat/rails-conventions]
containers:
  - anfs/ui: { status: running }
machines: []
```

| Command | Does |
| --- | --- |
| `stm list` | every stack, and whether it is installed |
| `stm show <stack>` | what it declares, and what is there |
| `stm install <stack>` | prints the plan, asks, installs kind by kind: packages, skills, containers, machines |
| `stm remove <stack>` | the reverse; a package or skill another stack or you asked for stays |

A stack's install is recorded (`~/.local/state/anfs/stacks/`), and each package and skill it
installed is claimed by it (`stack:<org>/<name>`). A thing is removed only when nobody asks
for it any more.
