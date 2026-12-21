# Sources and the catalog

Everything anfs installs, a package, a container, a machine image, a skill, comes from a git
repo: anfs's own, the shared `stack`, an organisation's, and yours. Each of those is a
**source**. When two of them define the same thing, yours wins, so you can change anything that
ships with anfs without forking it: put your version in your own repo. This page is how sources
are listed, how a name is found among them, and how your repo layers over a shared one.

```mermaid
flowchart LR
  U["~/.config/anfs/user.yml<br/>your sources"] --> ORDER
  S["~/.config/anfs/system.yml<br/>stack, core"] --> ORDER
  ORDER["one priority order"] --> CLONES["~/.local/share/anfs/sources/ALIAS/"]
  CLONES --> CAT[("the catalog")]
  CAT -->|"git"| L1["you/git"]
  CAT -->|"git"| L2["stack/git"]
  L1 -. "ppm: both layers, yours first" .-> PPM["ppm install git"]
  L2 -.-> PPM
```

## The lists

| File | Holds | Written by |
| --- | --- | --- |
| `~/.config/anfs/user.yml` | your sources, first | `anfs src add`, `remove`, `rename`, `set-url`, `set-ref`, `ssh` |
| `~/.config/anfs/system.yml` | the shipped defaults: `stack`, then `core` | shipped by core/anfs |

```yaml
# user.yml
sources:
  you:  {url: git@github.com:you/anfs}
  lgat: {url: git@github.com:lgat-io/anfs, active: false}
```

The order in the file is the priority. `anfs src list` shows every source, what kinds it
provides and whether it is active; `anfs src update` pulls them (it never drops a commit you have
not pushed); `anfs src push` pushes them.

An **inactive** source (`active: false`) is cloned and updated like the rest, but a bare name
never finds it: `lgat/solana` reaches its machine, `solana` does not. So every host can clone
every source, and only the ones you choose answer bare names.

## An organisation's source

An organisation keeps its anfs record in one GitHub repo, `<org>/.anfs`: its packages,
containers, machines, skills and spaces, all in one place. So adding an organisation takes only
its name:

```sh
anfs src add acme            # https://github.com/acme/.anfs, listed as acme
anfs src add acme work       # the same repo, listed as work
```

A single word with no `:` or `/` is read as a GitHub owner, unless a directory of that name is
where you run it (that is linked, as any directory is). A full URL or a path works as always,
with the label optional: `anfs src add git@github.com:acme/tools.git` lists `tools`. The
shortcut uses https, as the shipped sources do; `anfs src ssh` switches it to ssh when you push
to it.

## Following a release

A source follows its default branch (main) unless you give it a **ref**: a tag or a branch.
anfs is released as one version, core, anfsd and the event spec together, and each release is a
tag (`v0.50.0`), so a ref is how a machine stays on the release while another follows main:

```sh
anfs src set-ref core v0.50.0     # follow the release; your list gets core: {ref: v0.50.0}
anfs src update core              # fetches the tags and checks v0.50.0 out
anfs src set-ref --unset core     # back to main at the next src update
```

```yaml
# user.yml
sources:
  core: {ref: v0.50.0}                                  # a shipped source, its place kept
  you:  {url: git@github.com:you/anfs, ref: release}    # a branch, pulled as any branch is
```

`anfs src add --ref <ref> <url>` adds a source already following one. `anfs src list` shows the
tag a source is at in its BRANCH column, and `anfs src show <source>` says its ref and whether it
is checked out. A tag is checked out as it is (git calls that detached); if you made commits on
it that no branch holds, `src update` leaves it alone and tells you how to keep them. Between
releases, main's versions are the next release's pre-releases (`0.51.0-dev.3`), which ppm orders
below the release itself, so when 0.51.0 is out `ppm list` shows what it brings as outdated. See [core/anfs's README](../../packages/anfs/README.md).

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
| `devices/` | dvm | `devices/<name>/device.yml`: a device's record and its joins to hubs, read where it is |
| `reports/` | rsm | `reports/<name>/report.md` (read where it is, never installed) |
| `releases/` | vrm | `releases/<name>/release.yml`: a release's parts, in order (read where it is, never installed) |

A source has any of them, and nothing else is required. `anfs src install <source>` installs
everything it holds, tool by tool. People are not installed: hrm, which keeps track of the people
you work with, reads their records from the sources, and a space's `space.yml` says who sits in
it (`people:`). Devices are not installed either: dvm reads their records, and `anfs device
join` adds one of yours to a hub.

## Finding a name

One rule for every kind:

1. **The origins, in order**: the tool's local directory when it has one (pcm's
   `~/.config/pcm/containers/`, pmm's `~/.config/pmm/machines/` and `images/`: the origin
   `local`), then the sources holding the kind's directory, in priority order.
2. **The same name in two origins: the higher wins.** The other is shadowed: listed, but never
   what the bare name means. `source/name` names exactly one (`stack/postgres`).
3. **A dependency resolves in its dependent's origin or a lower one.** A package in `stack` may
   depend on one in `core`; one in `core` may not depend on `stack`. This holds for ppm's
   `depends:`, a stack's `stacks:`, an image's `from:`, and a container's `x-pcm.depends_on` and
   `depends:`.

## Layering: packages only

For packages, every source's copy of a name is a **layer**, and `ppm install <name>` installs
all of them, highest first. A file the higher layer links is skipped by the lower one. So your
repo can ship one file of `git` (your `.gitconfig`) and take the rest from `stack/git`.

| Command | Installs |
| --- | --- |
| `ppm install git` | every layer of `git`: `you/git`, then `stack/git` |
| `ppm install stack/git` | that layer only |

Every other kind does not layer: the highest-priority resource is the one.

## Your own repo

Your repo is the source at the top of the list. `anfs onboard` makes one (a local git repo with an
`anfs` package holding your `user.yml`), and `install.sh --repo <url>` puts an existing one in
place on a new machine. Its `anfs` package is a layer of `core/anfs`, so the source list and
settings it ships win over the defaults. See [core/anfs's README](../../packages/anfs/README.md)
and [ppm's README](../../packages/ppm/README.md).

## Stacks

A stack is a manifest of resources installed together. It names no host; it is a resource
like any other, found by the same rule.

```yaml
# stacks/rails/stack.yml
version: 0.2.0
description: the rails app and what it runs on
stacks: [lgat/base]                # installed first
packages: [stack/ruby, stack/rails]
skills: [lgat/rails-conventions]
containers:
  - core/ui: { status: running }
machines: []
```

| Command | Does |
| --- | --- |
| `anfs list` | every stack, and whether it is installed |
| `anfs show <stack>` | what it declares, and what is there |
| `anfs install <stack>` | prints the plan, asks, installs kind by kind: packages, skills, containers, machines |
| `anfs remove <stack>` | the reverse; a package or skill another stack or you asked for stays |

A stack's install is recorded (`~/.local/state/anfs/stacks/`), and each package and skill it
installed is claimed by it (`stack:<source>/<name>`). A thing is removed only when nobody asks
for it any more.
