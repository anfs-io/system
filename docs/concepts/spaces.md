# Spaces

You work on several things at once: a product, a client's project, the infrastructure under
them, your own experiments. Each has its repositories, its notes and plans, the skills its AI
agents need, and its own rules. A **space** is anfs's word for one of those: a directory that
holds one piece of work and says, in one file, what belongs to it. This page is what a space is,
where it lives, how spaces nest and what a space passes on to the spaces inside it.

## A directory and its space.yml

A space is any directory under a source's `spaces/` that holds a `space.yml`. Its **id** is its
organisation and its path: in acme's default source, `spaces/space.yml` is the space `acme` and
`spaces/web/space.yml` the space `acme/web`. A directory without a `space.yml` is only a
directory, so `spaces/` can be laid out any way you like.

```yaml
# spaces/web/space.yml
id: tkj76y3nfx             # wsm create wrote it: it never changes, even when the space moves
repositories:
  - url: git@github.com:acme/app       # cloned into app
  - url: git@github.com:acme/docs      # cloned into docs

# wsm: the space's settings: what entering it does, whether anfs acts for its agent sessions
wsm:
  on_enter: ask

# psm: the agent skills installed in the space
psm:
  skills: [acme/acme-conventions]

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores: {docs: docs}
```

The space's own keys come first (its id, its repositories), then one **block** for each tool that
reads a part of it, keyed by the tool's package and read by that tool alone, each under a
one-line comment saying what it holds. `wsm create` writes a new space's file, each tool giving its
own block ([Space blocks](space-sections.md)); `wsm validate` checks one against every block's
schema.

wsm, the work space manager, is the tool for spaces. Its full reference is
[wsm's README](../../packages/wsm/README.md).

## Two places: the source and your tree

A space is written in a source and worked in on your machine. `wsm install acme/web` links the
space's files into **its organisation's spaces**, `~/.local/share/anfs/organizations/acme/spaces/web/`, one link per
file, and clones the repositories its `space.yml` names into it. `wsm cd acme/web` goes there.

```text
~/.local/share/anfs/organizations/acme/spaces/web/
  space.yml        a link to the source's file
  README.md        a link: the space's own files
  app/             a clone, yours to work in
  docs/            a clone: the space's document store
```

The tree you work in mirrors the source. `wsm file adopt <file>` moves a file you made in the space into
the source and links it back; `wsm create` writes a new space in the source; `wsm ls` shows every
installed space's state (whether a link or a clone is missing) and the command that fixes it.
The clones are never in the source: it holds everything but them. Removing a space (`wsm remove`)
takes away the links, never your clones or files.

## Spaces inside spaces

Spaces nest as directories do. The **root space** is the one at the top of an organisation's
spaces (the space `acme`). A **child space** is a space inside another space's directory, and its
parent is the nearest space above it:

```text
acme/               the root space
  web/              a child space: its parent is acme
  clients/          a directory, not a space
    bigco/          a child space: its parent is acme too
```

A child space **inherits** whatever it does not state: its parent's value, and so on up to the root
space. Under the spaces' values come your machine's defaults; over them all, your machine's
overrides. Each value a space inherits is one of two things:

- **A setting**: a space changes it freely by stating its own. What entering a space does, and
  which skills it has, are settings.
- **A policy**: a value about what is allowed. A child space may tighten a policy, never loosen it;
  a looser value is not applied, and `wsm validate` says which space tried. `wsm policy ls` shows
  every space's policies as they stand.

`wsm show acme/web` has the space's settings merged, each value with the layer it comes from.

A space also governs only its own repositories: it never names a child space's. What is to be said
of `bigco`'s repositories is said in `bigco`'s `space.yml`.

## Entering a space

`wsm cd acme/web` (and `wsm exec acme/web -- <command>`, from anywhere) **completes** the space
first: a link that went missing, a skill a parent added since, a repository not yet cloned. The
setting `wsm.on_enter` says how much:

| Value | What entering does |
| --- | --- |
| `auto` | all of it, and says what it did |
| `ask` (the default) | the links silently; a clone it shows and asks about at a terminal |
| `off` | nothing: `wsm ls` shows what is missing |

Nothing in the way is moved, nothing is pulled, and your own files are never touched.

## Where an organisation's instances are

What your organisation runs and keeps a record of (its fleet of computers, its deployments, its
people) is its **instances**. They are kept in the repositories its spaces mark with `instances:
true`, each tool's in a folder of its own at the repository's top (`fleet/`, `deployments/`):

```yaml
repositories:
  - url: git@github.com:acme/operations
    instances: true          # acme's fleet/ and deployments/ are in here
```

A folder there is all it takes: the first time a tool writes something new, you name the
repository once, and from then on it is found. A space's name means nothing to anfs, so you can
keep them where suits you: everything in one repository, or each department's or region's in a
space of its own. `wsm repo list --instances` shows what each one holds. Your organisation's own
files (`organization.yml`, `spaces/`) stay in its `.anfs`.

## What a space brings

- **Its repositories**, cloned into it.
- **Its skills**, linked into its directory for every AI agent's harness, its own and those of
  the spaces above it while `psm.inherit` is true ([psm's README](../../packages/psm/README.md)).
- **Its document store**, where its plans, tasks and decisions are kept ([Keep your work in a docs
  store](../guides/dsm.md)).
- **Its event log**: what the tools did there is filed under the space's id
  ([Events](events.md)).
- **Its agents' rules**, for the AI agents working in it ([Set up your agents to follow your
  work](../guides/agents.md)).

When an organisation's work outgrows one space, [Reorganise your
spaces](../guides/reorganise-spaces.md) moves repositories and spaces with everything in progress
kept.
