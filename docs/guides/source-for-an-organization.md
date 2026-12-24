# Ship your organisation's setup as one repo

So you look after the tools for a team, a company or a client: the editor settings everyone
should have, the database the apps run on, the skills your agents need, the spaces where the
work happens. Today each person sets that up by hand, and no two machines agree. You want all of
it in one repository that anyone in the organisation adds with one command, built on what anfs
ships rather than a copy of it.

**At the end** your organisation has its own repository, `.anfs`, holding its packages,
containers, skills, spaces and stacks. On a new teammate's machine, `anfs organization create
acme` brings all of it within reach, and one more command installs it. Where you change
something anfs ships, your version wins, and you keep up with anfs's for everything you left
alone.

**What you need first:** anfs installed ([A new machine, from nothing to yours](new-machine.md)),
and a GitHub account or organisation for the repository (`acme` below).

## The repository

An organisation's **default source** is the repository `.anfs` of its GitHub account. anfs finds
it from the organisation's name alone. Each top-level directory is one **kind** of thing, and
each directory in it one **resource**, read by that kind's tool:

```
acme/.anfs
  organization.yml          the organisation's name and its sources
  packages/
    git/                    a layer over anfs's git: your team's .gitconfig only
    acme-cli/               a package of your own: your tools and their config
  containers/
    postgres/               your postgres, replacing anfs's whole
  skills/
    acme-conventions/       how your agents should write code here
  stacks/
    dev/                    what a developer's machine gets
  spaces/
    space.yml               the space acme, your organisation's root space
    web/space.yml           the space acme/web
```

Only `organization.yml` is required; every directory is optional:

```yaml
# organization.yml
name: acme
sources:
  anfs: {origin: .anfs}
```

Your organisation can have more than one source. A private repository is one more entry under
`sources:` (`private: {origin: .anfs-private}`), and its resources are still `acme/<name>`: an
address names the organisation, never the repository. [Sources and the
catalog](../concepts/sources-and-the-catalog.md#private-sources) explains how to keep even its
name out of the public file.

To work on it on your own machine, add it, then switch its clone to ssh so you can push:

```sh
anfs organization create acme                # clones github.com/acme/.anfs at sources/acme/anfs
anfs source ssh acme/anfs
cd "$(anfs source show acme/anfs --json | jq -r .path)"
```

## What goes in it

**Packages** (ppm, the package manager) are the one kind that layers. Your `packages/git/` with a
single `home/.gitconfig` and a `package.yml` is a layer over anfs's `git`: `ppm install git`
installs both, your files first, and the rest comes from anfs's. A package of a new name is
yours alone. `ppm file adopt` moves a file you already have into a package and links it back;
`ppm move` moves a package from one source to another with its history.

```yaml
# packages/acme-cli/package.yml
version: 0.1.0
description: acme's command-line tools and their config
depends: [anfs/git]
brew:
  macos: [awscli]
  linux: [awscli]
```

**Containers** (pcm, which runs containers for you), **images** and **machines** (pmm, which
builds virtual machines), and **skills** (psm) do not layer: the highest-priority resource of a
name is the one, so your `containers/postgres/` replaces anfs's whole. Machine images can do
better: an image with `from: debian-13` is anfs's plus your steps. Each kind's tool checks what
you wrote (`pcm validate container postgres`, `pmm validate image web`), and each has a skill
that teaches your agents to write one (`psm install pcm-containers pmm-images`). [Run services
on your machine](services.md) and [An image of your own](images-and-machines.md) go further.

**Tools of your own**, a command your team runs, are packages too: `anfs tool new` writes one
that already passes `anfs tool validate`, on the library every anfs tool shares.

**Spaces** (wsm, which keeps your working directories) are where the work happens:
`wsm create acme/web --commit` writes `spaces/web/space.yml`, each tool asking for its own block of
it, and commits it. The space `acme` itself, `spaces/space.yml`, is your organisation's root
space: what you put there, every space below it inherits.

**Stacks** say what goes together, so nobody installs things one at a time:

```yaml
# stacks/dev/stack.yml
version: 0.1.0
description: a developer's machine at acme
packages: [git, acme-cli, anfs/nvim, anfs/zsh]
skills: [acme/acme-conventions, anfs/dsm]
containers:
  - acme/postgres: {status: running}
```

`stm install acme/dev` prints the plan, asks, and installs it kind by kind: packages, skills,
containers, machines. `stm remove acme/dev` takes it away again, but leaves anything another
stack or you asked for.

## Check it, then push

```sh
ppm validate package acme-cli         # a package against its rules, read-only
pcm validate container postgres       # a container's compose file and settings schema
wsm validate                          # every space.yml against its schema
stm show acme/dev                     # what the stack declares, and what is here
anfs source install acme -n           # what installing all of it would do
git add -A && git commit -m "the dev stack" && anfs source push acme/anfs
```

## A teammate's machine

```sh
anfs organization create acme   # the organisation and its sources
stm install acme/dev         # what a developer gets
```

Or `anfs source install acme` for everything the organisation holds, packages, containers,
machines, skills and spaces, in that order. To pick single resources, ask their tool
(`ppm install acme/acme-cli`, `wsm install acme/web`).

When you push a change, `anfs source pull` brings it to each machine. Packages and skills are
linked, never copied, so an edit in the source is live at once. A teammate who wants your
packages without naming the organisation each time adds it with `--resolve auto` (or `anfs
organization update <org> resolve=auto`): then a bare name (`acme-cli`) reaches it too.

## How a name is found

When two organisations define the same name, the one higher in the machine's list wins: yours
(priority 1), then the others you added, then anfs's own, last. A dependency resolves in its
dependent's organisation or one below it: your stack may name `anfs/nvim`, but anfs's
packages never depend on yours. `anfs organization list` shows the order, and `anfs catalog
list packages --organization=acme` what your organisation holds. The rules are on
[Sources and the catalog](../concepts/sources-and-the-catalog.md) and
[Resources](../concepts/resources.md).
