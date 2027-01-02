# Glossary

So you have met a word in anfs, in these pages, a command's help or the dashboard, and want to
know what it means. Each word below is the one anfs uses for one idea, everywhere; the words
under "Avoid" are ones it does not use for that idea, so if you read one of them, it means
something else. Each entry links the page that explains it.

## Where things come from

### organisation

A namespace that holds sources: every address of a resource starts with one (`anfs/pcm`,
`lgat/solana`), a person's or a group's alike.

- Avoid: owner (where GitHub keeps its repositories is its GitHub account)
- See: [Sources and the catalog](sources-and-the-catalog.md#organisations-and-sources)

### source

One git repository of an organisation (or a local directory) that holds resources, with a
priority among the others. An organisation's public source is always `<its GitHub owner>/anfs-extensions`.

- See: [Sources and the catalog](sources-and-the-catalog.md)

### default source

The one source every organisation has: the `.anfs` repository of its GitHub account, which lists
the organisation's other sources.

- See: [Sources and the catalog](sources-and-the-catalog.md#organisations-and-sources)

### the catalog

Everything installable: the resources of every source on this host, merged by priority.

- See: [Sources and the catalog](sources-and-the-catalog.md#resources-kinds-and-the-catalog)

### resource

One thing in the catalog, written down as a folder in a source: a package, a container, a
machine image, a skill and so on.

- See: [Resources](resources.md)

### resource kind

What sort of resource something is, which is the folder it sits in at the top of a source and
the tool that looks after it (`containers/`, for pcm).

- Avoid: the bare kind (an item's kind is its item kind)
- See: [Resources](resources.md)

### layer

One of several copies of the same thing, merged in an order where the higher one wins: a
source's copy of a package, or one level of a list of settings.

- See: [Sources and the catalog](sources-and-the-catalog.md#layering-packages-only)

## What you can install

### door

One of the three ways into anfs, each a formula from anfs's tap: the agents door
(`anfs-agents`), the fleet door (`anfs-fleet`) or core alone (`anfs-core`, just the package
manager); another door is a package later.

- Avoid: the anfs formula, the fleet formula
- See: [Just the package manager, for your own machines](../guides/core-alone.md)

### collection

The tools one door brings (core, agents or fleet), shown on the dashboard as a section of the
menu with an overview of its own.

- See: [Overview](../architecture/overview.md)

### package

Software or dotfiles that ppm installs: files linked into place, and the steps that set them up.

- See: [Resources](resources.md)

### framework package

A package that installs a program and its plugin manager with the program's stock behaviour, and
makes it load a drop-in folder that your own packages write into.

- See: [Frameworks](https://github.com/anfs-io/anfs-extensions/blob/main/docs/pde.md)

### reference config

rjayroach's packages of the framework packages' names, each a layer over its framework
(`rjayroach/zsh` over `anfs/zsh`): a working setup to start from and change.

- See: [The reference config](https://github.com/rjayroach/anfs-extensions/blob/main/docs/reference.md)

### container

A program that pcm runs for you in podman, described by a compose file.

- See: [Resources](resources.md)

### machine

A virtual machine that pmm runs, of a standard size, from an image.

- See: [Resources](resources.md)

### image

The disk a machine starts from, which pmm builds from a distribution's cloud image or installer.

- See: [Resources](resources.md)

### skill

Instructions for your agents on one kind of task, which they read when the task comes up. An
agent follows them with its own judgment, so two runs of a skill need not end alike.

- See: [Resources](resources.md)

### stack

A list of resources installed together, in one command.

- See: [Sources and the catalog](sources-and-the-catalog.md#stacks)

### prune

A tool's standard action that removes what it put in place for something that no longer asks for
it, such as `ppm prune` for the packages nobody asks for any more.

- See: [Resources](resources.md#who-asked-for-it)

### blueprint

Something made outside your machines, such as a DNS record or a static site, by a tool such as
OpenTofu, with one way of making it for each provider.

- See: [Sources and the catalog](sources-and-the-catalog.md#resources-kinds-and-the-catalog)

### feed

A public list fetched on a schedule into one database on your machine, a table each, such as the
catalog of models at models.dev: a folder in a source with the program that fetches it and the
schema each of its rows follows. The last good load stands when the list cannot be reached.

- Avoid: cache (the database is one; a feed is what fills a table of it), source (a repository)
- See: [Sources and the catalog](sources-and-the-catalog.md#resources-kinds-and-the-catalog)

## Where you work

### space

A directory where you and your agents work on one project, with a `space.yml` that says which
repositories, skills and settings it has.

- See: [Overview](../architecture/overview.md#spaces)

### root space

The space at the top of an organisation's spaces: what its `space.yml` states, every space below
it inherits.

- See: [Overview](../architecture/overview.md#spaces)

### child space

A space inside another space's directory, with a `space.yml` of its own; child spaces nest. Its
parent space is the nearest one above it: a directory between them with no `space.yml` (a
`technical/` holding `frontend/` and `backend/`) is a directory, not a space.

- Avoid: subspace, sub-space, nested space
- See: [Overview](../architecture/overview.md#spaces)

### active space

The space whose context a command acts in: the one you name, else the one the current directory
is in. With no space named, wsm's lists and its commands on several spaces' things take the
active space and the spaces below it; `--space` names others in its place (`--space all`: every
space).

- Avoid: current space, the space you are in, the space around you
- See: [wsm: the active space](../../packages/wsm/README.md#the-active-space)

### inherit

What a child space gets for anything it does not state: its parent space's, and so on up to the
root space; this host's own settings come under them all and its overrides over them all.

- See: [Overview](../architecture/overview.md#spaces)

### delegate

A space governs its own repositories and delegates its child spaces' to them: it never names a
child space's repository, which that child space's `space.yml` governs.

- See: [Overview](../architecture/overview.md#spaces)

### block

A package's part of a space's `space.yml`: a top-level key named for the package, which only that
package reads.

- Avoid: section (for a package's part of space.yml)
- See: [Space blocks](space-sections.md)

### setting

A value a tool reads, stated at a level: its package's default, your own for every space
(`~/.config/anfs/tools/<tool>`), or a space's block for it and the spaces below, each of which
may change it freely by stating its own (such as which harness an agent runs in).

- See: [Overview](../architecture/overview.md#spaces)

### policy

A value about what is allowed, such as the guard's level or who approves a merge: a space
inherits it and may tighten it, never loosen it.

- See: [Overview](../architecture/overview.md#spaces)

### instances

What an organisation runs and keeps a record of (its fleet, its deployments, its people), as
against the resources that define them: each tool's in a folder of its own, in the repositories
its spaces mark `instances: true`.

- Avoid: instance type, holder repository
- See: [Spaces](spaces.md#where-an-organisations-instances-are)

### document store

A git repository of Markdown where a space's plans, tasks, decisions and questions are kept, for
you and your agents alike; one inside another is a child document store.

- Avoid: docs store, documents store, sub-store, substore, the bare store (say which store)
- See: [Keep your work in a document store](../guides/dsm.md)

### document type

What a kind of record in a document store is: its fields, the values each may take (kinds, states,
tags) and its workflow. anfs's standard ones are Quire's (the item, the report); a store may set
its own values, in its `quire.yml`.

- Avoid: schema (JSON Schema's word), data config
- See: [Keep your work in a document store](../guides/dsm.md)

### Quire

The name of anfs's standard document types: what an item, its fields, its workflow and its links to
other records mean, whichever tool shows them and whichever document store keeps them.

- Avoid: document model
- See: [The document layers](../architecture/document-layers.md)

### item

One piece of work in a document store, such as a plan, a bug, an idea or a task, in a file of its
own.

- See: [Keep your work in a document store](../guides/dsm.md)

### item kind

What sort of work an item is: a plan, a bug, an idea or a task.

- See: [Keep your work in a document store](../guides/dsm.md)

### workflow state

Where a document is in its workflow, such as an item's draft, ready, done or dropped.

- See: [Keep your work in a document store](../guides/dsm.md)

### workflow

A document type's workflow states and the moves allowed between them, each state in one of Quire's
categories.

- See: [Keep your work in a document store](../guides/dsm.md)

### category

One of the four groups Quire puts every workflow state in: open, active, done or dropped. The tools
act on a state's category, never on its name.

- See: [The document layers](../architecture/document-layers.md)

### name

What a person calls a record in a document store, one no other record there has: a plain word for
an item (`falcon`), easy to say out loud, or a unit's or a document's words (`catalog`). You can use
it wherever you would use the record's id; an item's stays that item's, closed too, never given to another.

- Avoid: alias, nickname, aka; a command's other name (that is its short form)
- See: [Keep your work in a document store](../guides/dsm.md)

### blocked by

An item is blocked by another when it cannot be done before that one is, and the other item
blocks it; it stays blocked while one it is blocked by is still open.

- Avoid: after (for an item that must be done first)
- See: [Keep your work in a document store](../guides/dsm.md)

### unit

A lasting part of your project, such as its docs tools or its dashboard: it keeps the decisions
made about that part and the catalog of its features. Every item belongs to one unit.

- See: [Keep your work in a document store](../guides/dsm.md)

### epic

An outcome that takes work in several units, such as running a fleet of machines, done when all
its items are. You put your epics in order, and an item is in one epic at most.

- Avoid: milestone, initiative
- See: [Keep your work in a document store](../guides/dsm.md)

### child epic

One part of an epic's outcome, such as a fleet for a single person beside one for a team: its
own group of items, inside the epic.

- Avoid: sub-epic, subepic
- See: [Keep your work in a document store](../guides/dsm.md)

### document

Anything in a document store that is not work: a decision record, a standard, a review, a note.

- See: [Keep your work in a document store](../guides/dsm.md)

### question

Something an agent asks you about an item, answered beside it on the dashboard.

- See: [Keep your work in a document store](../guides/dsm.md)

### register

The document store that holds an organisation's notices: what everyone is expected to know.

- See: [Keep your work in a document store](../guides/dsm.md)

### notice

A message a space posts to its register for other spaces, which they answer or act on.

- See: [Keep your work in a document store](../guides/dsm.md)

## How the parts talk

### callback

A handler one tool runs for another, at once and on the same host, when something happens: a
tool invokes its callbacks, and a listener registers a handler.

- Avoid: emit a callback, fire a callback, send a callback
- See: [How the parts talk](../architecture/communication.md)

### event

A record of something that happened, which a tool logs to its space's event log or to this
host's.

- Avoid: emit an event, emits an event, emitted an event, fire an event
- See: [How the parts talk](../architecture/communication.md)

### the event log

The record of a space's events, or of this host's, which anfsd shares on the bus.

- See: [How the parts talk](../architecture/communication.md)

### service

A program that runs in the background on a host and is kept running, such as anfsd and nats:
`anfs bus status` lists them. You do not run a service's commands; it works for the tools.

- Avoid: daemon
- See: [How the parts talk](../architecture/communication.md)

### tool

A command a package puts on your path, for you or an agent to run, such as ppm, wsm or agm: the
same input gives the same result. Each tool looks after its own kinds of thing; the others ask it
through its commands.

- Avoid: owner (say the kind's tool: pcm is the containers' tool)
- See: [Resources](resources.md)

### standard method

One of the five things every tool does to its things the same way: `list`, `show`, `create`,
`update` and `remove` (typed `ls`, `new`, `set` and `rm` too).

- Avoid: subcommand verb, operation, CRUD command
- See: [How the parts talk](../architecture/communication.md)

### action

A verb outside the standard methods with one meaning in every tool, such as `install`, `apply`,
`up` or `validate`; one that changes your machine shows its plan with `-n` first.

- Avoid: subcommand verb, operation
- See: [How the parts talk](../architecture/communication.md)

### the bus

The event log shared across processes and hosts: anfsd publishes events to it, and a program
subscribes to the ones it wants.

- Avoid: emit to the bus, log to the bus, listen to the bus
- See: [How the parts talk](../architecture/communication.md)

### anfsd

The anfs service, one on each host with the bus: it moves events between the event log and the
bus, and wakes the agent a space's routes say an event is for.

- See: [How the parts talk](../architecture/communication.md#several-hosts-one-bus)

### host

A computer running anfs, as the bus sees it: alone (the default), a hub, or a leaf of the hubs it
joined.

- Avoid: this machine
- See: [How the parts talk](../architecture/communication.md#several-hosts-one-bus)

### hub

A host other hosts have joined: it gathers the events of the spaces each join shares, and is the
one host that tells you of them.

- See: [How the parts talk](../architecture/communication.md#several-hosts-one-bus)

### leaf

A host that joined a hub, sharing with it the events of the spaces its join names; a host can be
a leaf of one hub and the hub of others.

- Avoid: device
- See: [How the parts talk](../architecture/communication.md#several-hosts-one-bus)

### join

The link between a leaf and a hub for the spaces it names. The hub invites the leaf, the leaf
joins on its own key, and the hub approves the join, until it revokes it.

- See: [How the parts talk](../architecture/communication.md#several-hosts-one-bus)

### tailnet

The private network your hosts, phone and laptop share, run by Tailscale (or Headscale); tsm joins
this host to it. Its words are always qualified, never the bus's or a space's: a tailnet join, the
tailnet's policy file.

- Avoid: VPN, the Tailscale network
- See: [Security](../architecture/security.md)

### the toolkit API

The way a program asks anfs to do something: a client calls a method and gets back a result or an
error.

- Avoid: invoke a method, run a method
- See: [How the parts talk](../architecture/communication.md)

### request

What a client sends to call a method of the toolkit API: the method's name and its params.

- See: [How the parts talk](../architecture/communication.md)

### response

What the toolkit API sends back for a request: its result, or an error.

- See: [How the parts talk](../architecture/communication.md)

### streaming call

A request whose output comes back while it runs, line by line, before its response.

- Avoid: task (on the dashboard), the dashboard's job
- See: [How the parts talk](../architecture/communication.md)

### grant

What a client may call on the toolkit API: the read grant lets it look, and the write grant lets
it change things too.

- See: [How the parts talk](../architecture/communication.md)

### signals

The logs, metrics and traces a program emits, which you see in Grafana.

- Avoid: publish signals, log signals
- See: [How the parts talk](../architecture/communication.md)

### hook

A script a program runs at a fixed point of its own lifecycle, such as pcm's bind and upgrade
hooks.

- Avoid: invoke a hook, fire a hook, call a hook
- See: [How the parts talk](../architecture/communication.md)

### notification

A word on your desktop that something happened, sent by `anfs notification send`, the toolkit's one
notifier: an OS notification on this host, or your own command's. Which of the bus's events
reach you is each space's routes.

- See: [How the parts talk](../architecture/communication.md)

### message

Something sent to a space's coordinator or to you that may ask for an answer: an approval to
give, work nobody handled, a bug report, a note from another space. `agm message ls` lists them.

- Avoid: inbox, queue, outbox
- See: [How the parts talk](../architecture/communication.md#a-message-start-to-finish)

### bug report

A message asking a space's coordinator to fix a bug, sent with `agm message send --kind report`.

- See: [How the parts talk](../architecture/communication.md#a-message-start-to-finish)

### report

What a space did over a time, checked against its repositories: a record of its document store,
with an id of its own, written by an agent from the facts dsm gathers and checked against them.

- Avoid: report output
- See: [Get reports of what your space did](../guides/reports.md)

### report definition

What a report reads, how it is checked and what its writer is told: a resource of a source
(`report-definitions/<name>/report.md`), run by the spaces that name it.

- Avoid: report resource, report template
- See: [Get reports of what your space did](../guides/reports.md)

## Checking

### rule

One thing a tool's `validate` checks, shown as the RULE of one of its rows, such as a package
manifest's `description`.

- See: [Reference](../reference/README.md)

### check

A verdict on an action about to happen, such as a commit or an edit: `dsm git check commit-msg`,
or agm's guard before an edit.

- See: [Reference](../reference/README.md)

## Agents

### agent

An AI model working in a harness, in a space: as the space's coordinator, or in an agent session
of its own.

- See: [Overview](../architecture/overview.md#agents)

### agent orchestrator

A tool between a person's intent and the agents doing the work: it starts agents, hands them work,
tracks what they do and brings back what needs the person. anfs is one (agm, each space's
coordinator, and dispatch); FirstMate, Paperclip and Orca are others.

- Avoid: orchestration framework, agent manager
- See: [Overview](../architecture/overview.md#agents)

### agent session

One run of an agent, from its start to its stop: a conversation you started, or a headless one
anfsd started for an event.

- Avoid: session alone (the word is tmux's and ssh's and the dashboard's too; agm's own help may use it)
- See: [Overview](../architecture/overview.md#agents)

### session host

The program that keeps agent sessions running for you to join, such as herdr-core.

- Avoid: host on its own (a host is a computer running anfs)
- See: [agm](../../packages/agm/README.md)

### harness

The program an agent runs in and acts through, such as Claude Code, OpenCode or Pi: a package
that says it is one and ships its adapter.

- Avoid: coding agent, agent CLI, agent harness
- See: [Set up your agents to follow your work](../guides/agents.md)

### coordinator

The one standing position in each space, held by one agent session at a time: it handles what
arrives for the space, its events and its messages, and is your first point of contact. It is an
agent's role among agents; its seat gives it a role and an agent name for you.

- Avoid: owner agent, interactive coordinator, resident coordinator, long-running agent, resident agent, always-on agent, the coordinator of <organisation> (say the anfs space's coordinator)
- See: [Overview](../architecture/overview.md#agents)

### seat

A position in a space, held by a person or an agent, with a role: the coordinator's seat is held by
an agent. You set a space's seats when you add it, or later with `hrm seat`.

- Avoid: position, slot
- See: [Overview](../architecture/overview.md#agents)

### role

A seat's title in your organisation, such as Head of Engineering or Head of Marketing: who you
pass work to, rather than which space.

- Avoid: organisation role, space role, title, job title

### agent name

What you call the agent in a seat. You give it when you add the space or launch the agent; left
blank, the agent picks its own.

- Avoid: friendly name, nickname, display name

### wake

An event reaching the agent a space's routes name for it: delivered to it when it is running, such
as the coordinator, otherwise a headless agent session anfsd starts for it (dispatch).

- See: [Overview](../architecture/overview.md#agents)

### dispatch

An event starting an agent by itself, as a space's routes say, with what it changes waiting for
your approval.

- See: [Overview](../architecture/overview.md#agents)

### route

What a space says an event does, in its `space.yml`: wake its coordinator (`agm.routes`: `agm
route list` lists them), or tell you of it (`anfsd.routes`: `anfs bus route list`).

- Avoid: rule (a rule is what a `validate` checks), dispatch rule
- See: [Overview](../architecture/overview.md#agents)

### pause

Stopping dispatch until you resume it (`agm dispatch pause`, `agm dispatch resume`): anfsd starts
no headless agent session, and what is queued waits, with nothing dropped.

- See: [Overview](../architecture/overview.md#agents)

### drain

Pausing dispatch, then waiting for the runs at work to finish, so an upgrade changes nothing
under them.

- See: [Keep your machine up to date](../guides/upgrades.md)

### job

One piece of work in its own git worktrees, all on one branch (`agm job`): an agent session
anfsd started works in one, and so can you.

- See: [agm](../../packages/agm/README.md#jobs-agm-job)

### job sandbox

What your shell gets inside a job's directory (`agm job cd <job>`): its own anfs settings and data,
so you try the job's tools without touching your own; your home and running services stay yours.

- Avoid: sandbox (alone: a harness's sandbox is another thing)
- See: [agm](../../packages/agm/README.md#trying-a-jobs-commands-in-its-sandbox-cd-into-it-anfs-1v8a2), [Overview](../architecture/overview.md#on-one-machine)

## The dashboard

### Help

These pages, on the dashboard: its sections are this documentation's sections.

- Avoid: Resource hub
- See: [anfs documentation](../README.md)

## Your organisation's own words

These are anfs's words. Your organisation keeps its own the same way, one glossary for each
audience. The people who use what it makes (your product's users, your tenants) get theirs in
your product's user documentation, as this page is anfs's. The people who build it get theirs
in your document store, as `GLOSSARY.md` at its root, with where each word was decided and what it
used to be called. Each word lives in one of the two. A child space keeps only the words that differ
from its organisation's. Until you have user documentation, keep one glossary in your document
store. `dsm validate` checks both: their shape, and that your open work and your
documentation do not use a word a glossary avoids. The `domain-modeling` skill helps you and
your agents settle the words as you go: it asks which audience each word is for and writes it
into the right glossary.
