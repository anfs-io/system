# Architecture overview

anfs is a set of small command-line tools for running your own software on your own machines:
one installs software and your settings, one runs containers, one makes virtual machines, one
installs the skills your AI agents read, one sets up a directory per project. They all get what
they install the same way, from git repos you choose, and they all record what they do where
people and agents can follow it. This page shows the pieces and how they connect; each tool's
own README has its commands.

The tools, in plain words first: **ppm** installs packages (software and dotfiles), **pcm** runs
containers, **pmm** makes virtual machines and their images, **psm** installs agent skills,
**wsm** sets up spaces (a project's directory with its repos), and **anfs** ties them together
and installs whole stacks of them at once.

```mermaid
flowchart TB
  subgraph SRC["sources: git repos, in priority order"]
    direction LR
    you["your repo<br/>(highest)"] --- stack["stack"] --- core["core<br/>(lowest)"]
  end
  SRC -->|merged by priority| CAT[("the catalog:<br/>resources, by kind")]

  CAT --> ppm["ppm<br/>packages/"]
  CAT --> pcm["pcm<br/>containers/"]
  CAT --> pmm["pmm<br/>machines/, images/"]
  CAT --> psm["psm<br/>skills/"]
  CAT --> wsm["wsm<br/>spaces/"]
  CAT --> anfs["anfs<br/>stacks/"]

  ppm --> HOST["this machine:<br/>software, dotfiles, services, VMs, skills"]
  pcm --> HOST
  pmm --> HOST
  psm --> HOST
  wsm --> SPACES["~/.local/share/anfs/organizations/&lt;org&gt;/spaces<br/>projects and their repos"]
  anfs -->|runs the others| ppm

  HOST -->|events| LOG[("event log<br/>per space, on disk")]
  SPACES -->|events| LOG
  LOG -->|shipped by anfsd| BUS{{"the bus<br/>NATS JetStream"}}
  BUS --> UI["anfs-ui<br/>dashboard"]
  BUS --> AGENTS["agents<br/>dispatched by anfsd"]
  AGENTS -->|work in| SPACES
```

## On one machine

The picture above is where things come from. The two below are what is on your machine once
they are installed: what lives in your home directory, and what runs in the background. Each box
names where it is, so you can go and look.

What is in your home directory, and which tool put it there:

```mermaid
flowchart LR
  subgraph HOMEDIR["Trust zone: this machine (a host), your home directory (HOME)"]
    subgraph XDG["the XDG homes: ~/.config, ~/.local/share, ~/.local/state, ~/.cache"]
      SRC[("sources: clones of git repos<br/>~/.local/share/anfs/sources/&lt;org&gt;/&lt;label&gt;")]
      BIN["the tools, links into the sources<br/>~/.local/bin: anfs, ppm, pcm, pmm, psm,<br/>wsm, stm, tsm, agm, dsm, wim"]
      SP["spaces: their repositories and document store<br/>organizations/&lt;org&gt;/spaces/&lt;path&gt;"]
      JOB["jobs: worktrees on one branch<br/>organizations/&lt;org&gt;/jobs/&lt;job&gt;"]
      SB["a job's sandbox: XDG homes of its own,<br/>in the job's scratch under ~/.cache"]
      LOG[("the event log<br/>~/.local/state/anfs/events/&lt;scope&gt;")]
    end
    HF["each program's own folder:<br/>~/.claude, ~/.agents, ~/.ssh"]
    UPD["the updater: a copy, ~/.local/lib/anfs/updater<br/>its runs: ~/.local/state/anfs-updater/runs"]
  end
  ENG["podman: pcm's containers<br/>qemu, tart: pmm's machines<br/>Tailscale: tsm's tailnet"]
  SRC -->|"ppm links each package's files"| BIN
  SRC -->|"psm links skills"| HF
  SRC -->|"anfs/updater's install copies it"| UPD
  BIN -->|"wsm clones and links"| SP
  SP -->|"agm job create"| JOB
  JOB -.->|"your shell, cd into the job"| SB
  BIN -->|"every tool logs events"| LOG
  BIN -->|"pcm, pmm, tsm"| ENG
```

What runs in the background, and how the parts reach each other:

```mermaid
flowchart LR
  subgraph HOST["Trust zone: this machine (a host)"]
    BIN["the tools<br/>~/.local/bin"]
    LOG[("the event log")]
    subgraph SVC["services: launchd agents (macOS), systemd user units (Linux)"]
      D["anfsd<br/>io.anfs.anfsd"]
      NATS{{"the bus: NATS with JetStream<br/>io.anfs.nats, 127.0.0.1:47222"}}
      UI["the dashboard<br/>io.anfs.ui, 127.0.0.1:9292"]
      RPC["the toolkit API: anfs rpc<br/>io.anfs.rpc, or anfsd serves it"]
      W["agm's session watch<br/>io.anfs.agm-watch"]
      T["the updates timer<br/>io.anfs.updates"]
      US["the updater's service<br/>io.anfs-updater"]
    end
    UPD["the updater<br/>~/.local/lib/anfs/updater"]
    AG["agent sessions in a harness,<br/>kept by the session host"]
    JOB["jobs"]
  end
  BIN -->|"every tool logs events"| LOG
  LOG -->|"read by"| D
  D <-->|"publishes, subscribes"| NATS
  NATS --> UI
  UI -->|"requests"| RPC
  RPC -->|"runs the tools"| BIN
  D -->|"dispatch: a headless agent session"| AG
  W -->|"lifecycle hooks"| AG
  AG -->|"works in"| JOB
  T -->|"anfs upgrade --tonight: its plan queued"| US
  US -->|"runs"| UPD
  UPD -->|"services down, the steps, services up"| SVC
```

- **In your home directory.** Everything anfs keeps is under the XDG homes ([Where things go on
  disk](#where-things-go-on-disk)): the sources, which ppm links each package's files from (the
  tools in `~/.local/bin` are links into the source clones, so a source's change is live at once),
  your organisations' spaces and jobs, and the event log. The few files another program reads only
  from its own place (a harness's `~/.claude` and `~/.agents`, where psm links skills; `~/.ssh`)
  are written by the one package that needs each.
- **In the background.** Each service is a launchd agent on macOS (`~/Library/LaunchAgents`) or
  a systemd user unit on Linux, written by the package that brings it: NATS and anfsd (the `bus`
  stack), the dashboard (the `ui` stack), agm's session watch (anfs/agm: it runs each agent
  session's lifecycle hooks), the updates timer (anfs/updates: it checks what is ready, and runs
  an upgrade you scheduled for tonight) and the updater's own service (anfs/updater). The base
  install, every door's, runs only those two and the toolkit API's socket (which starts `anfs
  rpc` when a request comes); on Linux it turns on systemd's linger (anfs/linger) so they run
  without a login: `anfs bus status` lists the bus's, `anfs ui status` the dashboard's.
- **Upgrades run from outside.** `anfs upgrade` and `anfs upgrade --tonight` hand their plan to the
  updater, a copy of one file at `~/.local/lib/anfs/updater/anfs-updater` (a place `anfs migrate` never moves) that uses nothing of anfs, so no upgrade
  changes the program running it: it takes every service down (saving what each was doing),
  runs the steps, and brings them back. See [Keep your host up to date](../guides/upgrades.md).
- **Jobs and their sandbox.** Work in progress happens in a job, its own worktrees on one branch
  (`agm job create`). When your shell goes into a job, agm points the XDG homes at empty ones of
  the job's own, so you can try the job's tools without touching your live settings and records;
  `HOME`, the services and the bus stay this machine's, and the commands that would change them
  refuse there (`agm help sandboxes`).

## Sources

An **organisation** is a namespace (every address names one: `anfs/pcm`, `lgat/solana`), and a
**source** is one of its git repos (or a local directory), `<org>/<label>`, cloned under
`~/.local/share/anfs/sources/<org>/<label>/`. Every organisation has its default source
`<org>/anfs`, its `.anfs` repo. Three layers of lists are merged into one priority order: the
tool's own (the organisation `anfs`, inside the installed anfs), each organisation's
`organization.yml` (linked as `~/.config/anfs/organizations/<org>.yml` from its `.anfs`), and this
machine's `~/.config/anfs/machine.yml` (written by `anfs organization` and `anfs source`; it
overrides the others and holds the priorities, plain numbers, 1 first). `anfs source list` shows
the sources and what each one provides.

| Source | Repo | Holds |
| --- | --- | --- |
| your organisation's | your own | your packages, settings and overrides; highest priority |
| `anfs/extensions` | [anfs-io/anfs-extensions](https://github.com/anfs-io/anfs-extensions) | shared packages (shells, editors, languages, harnesses), containers (postgres, telemetry, ...), images, skills, stacks |
| `anfs/kernel` | [anfs-io/system](https://github.com/anfs-io/system) (this repo) | the toolkit itself, the base images, the dashboard |
| `anfs/anfs` | [anfs-io/.anfs](https://github.com/anfs-io/.anfs) | anfs-io's `organization.yml` |

An organisation ships its own sources the same way: repos with any of the directories below.
See [Sources and the catalog](../concepts/sources-and-the-catalog.md).

## Kinds and the tools that own them

Each top-level directory of a source is a **kind**, and each kind has one tool.

| Directory | Tool | A resource is |
| --- | --- | --- |
| `packages/` | `ppm` | software and dotfiles: a `package.yml`, files linked into `$HOME`, install hooks |
| `containers/` | `pcm` | a podman compose service: `compose.yml` and `container.yml` |
| `machines/` | `pmm` | a virtual machine: `machine.yml` |
| `images/` | `pmm` | a VM image that machines run from: `image.yml`, its steps and test |
| `skills/` | `psm` | an agent skill: `SKILL.md` |
| `spaces/` | `wsm` | a space: any directory with a `space.yml` |
| `stacks/` | `anfs` | a manifest of resources installed together: `stack.yml` |

All resources of all sources, merged by priority, are **the catalog**. A name means the
highest-priority source's resource; `<org>/<name>` means one exactly.

## Stacks

A **stack** names resources of several kinds to install together:

| Stack | Source | What it installs |
| --- | --- | --- |
| `system` | core | the toolkit: `anfs`, `ppm`, `pcm`, `psm`, `wsm`, `dsm`, and podman, node, varlock; one service, the updater (with linger on Linux). `install.sh` installs it |
| `agents` | core | the bus (NATS, anfsd) and agm, with the agm, dsm and orient skills. Install it to scale up to several machines or agents |
| `ui` | core | the bus stack and the dashboard running |
| `rws/cim-lab` | rws's extensions (rws-io/anfs-extensions) | a lab host: pmm, qemu, pmm's networks, podman, pcm, cim, fnox |

`stm install <stack>` installs one, `stm remove <stack>` takes it away again, and
`stm show <stack>` says what is declared and what is there.

## Spaces

A **space** is a directory with a `space.yml` and a stable `id:`. wsm links a source's spaces into
its organisation's spaces, `~/.local/share/anfs/organizations/<org>/spaces/<path>/` (that is,
`$XDG_DATA_HOME/anfs/organizations`, beside the sources; `anfs path show space <org>/<path>` prints
it, `wsm cd <space>` goes there), clones the repositories each declares, and links the skills it asks
for. A space is where people and agents work on a project: its events are filed under its id.
Its `space.yml` has the space's own keys at the top (`id`, `repositories`), then one block for
each tool that reads a part of it, keyed by the tool's package and read by that tool alone:
`psm:` (the skills), `dsm:` (which repository is the document store), `agm:` (the coordinator, the
routes that wake it, what runs in agents' sessions, the guard among it, and their MCP servers), `anfsd:`
(which events you are told of, and who says yes to what a run lands), and so on, each under a one-line comment
saying what it holds. A `space.yml` written in the older shape (a top-level `skills:`,
`agents:`, `approvals:`, ...) is refused, naming each key's block; `wsm migrate` rewrites it
(`-n` shows the change first). See
[wsm's README](../../packages/wsm/README.md).

### Root space, child spaces and what they inherit

Spaces nest as directories do. The **root space** is the one at the top of an organisation's
spaces. A **child space** is a space inside another space's directory, with a `space.yml` of its
own; its **parent space** is the nearest space above it. A directory between them with no
`space.yml` is a directory, not a space. An organisation `acme`, for example:

```text
acme/               the root space (its space.yml)
  marketing/        a child space (its own space.yml): its parent space is acme
  technical/        a directory (no space.yml): not a space
    frontend/       a child space: its parent space is acme
    backend/        a child space: its parent space is acme
```

A child space **inherits** whatever it does not state: its parent space's, and so on up to the root
space; your machine's own defaults come under them all and its overrides over them all. So
`frontend` with a `space.yml` that states nothing but its id has the root space's guard, docs
store and hooks.

A space governs its own repositories and **delegates** its child spaces' to them: it never names a
child space's repository. To leave `backend`'s `api` repository out of the guard, `backend`'s
`space.yml` says so (`agm.hooks.before-edit.guard: {except: [api]}`), not the root's. A root
that names `acme/technical/backend/api` is wrong: that name is left out of its guard, `agm guard
show` and `wsm validate` say so, naming `backend`, and `wsm migrate` moves it there.

What a space inherits is a **setting** or a **policy**. A setting a child space may change freely by
stating its own: which harness an agent runs in, what a session reads at its start. A policy is a
value about what is allowed, such as the guard's level or who approves a merge: a child space may
tighten it, never loosen it. Under a root space whose guard is `block`, `frontend` may not make it
`warn` or `off`: the looser level is not applied, `block` stands, and `agm guard show` and `wsm
validate` say that `frontend` tried. Which keys are policies is written in one place,
`lib/anfs/policies`: the guard's level (`off`, `warn`, `block`, loosest first) and the steps of
`anfsd.approvals` (`auto`, `person`: anfsd holds a child space to the stricter step the same way, and a
child space that states none inherits its parent's). `wsm policy ls` shows each space's policies as
the spaces above it merge them. Your machine's overrides (`ANFS_AGM_GUARD_LEVEL`, `ANFS_AGM_HOOKS=off`)
stay your escape over every space's policy, and `agm guard show` says when one is in force.

## The event log and the bus

Every tool appends what it did to an event log, one CloudEvent per line, per space:
`~/.local/state/anfs/events/<space id>/<YYYY-MM>.jsonl` (`machine/` when no space applies).
`anfs event ls` reads it ([Events](../concepts/events.md)). The format is a standalone spec,
[anfs-io/events](https://github.com/anfs-io/events).

The **bus** is optional. The `bus` stack adds:

| Piece | Package | Does |
| --- | --- | --- |
| NATS with JetStream | [anfs/nats](../../packages/nats/README.md) | the broker, on `127.0.0.1:47222`; the stream `ANFS`, subjects `anfs.<scope>.<type>` |
| anfsd | [anfs/anfsd](../../packages/anfsd/README.md) | ships the log files to the stream, records events published directly, follows `podman events`, runs dispatch routes, lands approved work |
| anfs-ui | [anfs/ui](../../containers/ui/README.md) | the dashboard at http://localhost:9292; reads the bus, runs tool commands through the toolkit API |

Without the bus nothing is lost: the files are the record, and anfsd ships their history when it
first starts. Several hosts can share one bus: one host is the hub, the others are leaves.

## The toolkit API

`anfs rpc` is the toolkit as an API for programs: JSON-RPC 2.0, one request per line, one response
per line. Every tool's commands are its methods (`ppm.package.list`, `pcm.container.up`), with params by name, and
`rpc.discover` describes them all as an OpenRPC document, each with its grant (a read or a write,
as the tool declares it, or a command that needs you at a terminal, which the API never runs), the tool, package and source that run it, its params and its result,
and whether it is stable or still experimental (every method is experimental for now: one may
change in any release; a stable one changes only with a release note before 1.0, and only in a
major release after); each tool has its summary there too, and its `info.version` is anfs's, which the SDK checks
before its first call. Its socket, socket-activated (launchd on macOS, systemd on Linux), puts it in reach of
containers. A container asks for it in its `container.yml` with `toolkit: read` or `toolkit:
write`. The dashboard uses it to list and act; a request can also leave commands running after
the connection ends (`anfs.call.create`), which is how the dashboard's Restart restarts the dashboard
itself. See [anfs/core's README](../../packages/core/README.md) and `anfs help rpc`.

## Agents

anfs gives agents the same footing as people:

- **Skills.** psm links a source's skills into every installed harness's skills folder; a space's
  `psm.skills` links them into that space.
- **The coordinator.** Each space has one standing position, its coordinator: it handles what
  arrives for the space, its events and its messages, and is your first point of contact. One agent
  session holds it at a time, through the space's lease (`agm coordinator claim|release|show`), so an
  interactive session and a dispatched run do not both act as it. Every other session is yours, or
  headless work a coordinator started with a brief. A second standing duty is a child space with its
  own coordinator. agm ships the coordinator's instructions; a space adds its own (`agm help coordinators`).
- **Dispatch.** A space's `space.yml` declares routes (`agm.routes`, each `on:` an event and
  `wake: coordinator`; agm publishes them on the bus, where anfsd reads them): an event starts a headless run of the coordinator (its harness: claude, opencode, pi, antigravity) with the route's prompt, in a job of its own, supervised by anfsd; `agm.coordinator` says what its runs get.
  What it commits lands (merge, install, push) once the person approves it (`agm message answer`), or by
  itself where the space's `anfsd.approvals` say `auto`.
- **Notifications.** `anfs notification send` tells you something on this machine, and pushes it to each
  browser that asked in the ui (Notify me here). Which of the bus's events
  reach you is each space's choice: none until its `anfsd.routes` say `notify: person` for an event.
- **Document stores.** `dsm` keeps a space's work as Markdown in a git repo of its own: items, units,
  documents, the questions agents ask you, and the register's notices. Commits carry `Dsm-Item:
  <id>`, which is how an item's progress is known. See [Keep your work in a document store](../guides/dsm.md).
- **Lifecycle hooks.** agm runs what a space's `space.yml` declares at each point of an agent's
  session (`agm.hooks`): the space's context at its start, the guard on the default branches of
  the space's repos before each edit. See [Set up your agents](../guides/agents.md).

## Where things go on disk

Each tool keeps to its own directories and the XDG layout:

| Kind | Where | Holds |
| --- | --- | --- |
| config | `~/.config/anfs/tools/<tool>/` | what you declare: `<tool>.local.env` (this machine's settings), beside the package's shipped `<tool>.env` |
| state | `~/.local/state/anfs/tools/<tool>/` | what a tool recorded: install records, the event log, machines' runs |
| data | `~/.local/share/anfs/tools/<tool>/` | a tool's own content: a service's binaries, the ui's bundle |
| cache | `~/.cache/anfs/tools/<tool>/` | what can be rebuilt: ISOs, compose overrides |

What an organisation runs here is data too, beside the sources, each organisation in its own
directory: `~/.local/share/anfs/organizations/<org>/` holds its spaces, its agents' jobs, its
machines (their disks and snapshots) and its containers (their volumes); built images are the
cache's, `~/.cache/anfs/images/<org>/<name>/<arch>`. The tools write nothing in
your home directory outside these folders. The few files another program reads only from its own
place are that program's, and the one package that needs each writes it, says so when it does,
and takes it out when it is removed: ssh's `~/.ssh`, podman's settings on Linux, a harness's
folder (`~/.claude`, `~/.agents`), macOS's `~/Library/LaunchAgents` and systemd's user units on Linux ([Files and
settings](../concepts/files-and-settings.md) lists each). Wanted somewhere else, move the root
with `anfs path update data.organizations=/data/organizations`: it moves the content and what
names it.

`anfs implode` removes everything anfs installed and returns this machine to where it started.
