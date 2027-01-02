# anfs — Agent Native Full Stack

## Layering: core never names stack, and knows no specific agent

**Core never calls or names anything in stack, and core knows no specific agent.** Harnesses
and what they run on (Claude Code, OpenCode, Pi, Codex, herdr, Firstmate, ...) are stack's, and so
are stack's tools (cim, vsm, ovm, fnox, ...). Stack may use core; core never uses stack.
This holds for runtime (anfsd) too, and for core's code, comments, messages, tests and fixtures.

- **Core defines the contract; stack provides the adapter, which core discovers.** A contract is
  an event type, a file format, a package's `meta:` key, or an extension point. The ui's plugins
  are the example: anfs/ui knows no plugin, it reads whatever packages put under
  `/plugins/<source>/<package>` (anfs/dsm's records pages are one); `anfs rpc` likewise serves
  only the verbs a package declares. When core needs to act on one harness or one stack tool,
  that is a missing contract: define it in core, put the harness's or tool's side in its stack
  package.
- **"Harness-agnostic" means core names no harness**, not that core supports every harness.
- **Precedent is not permission.** Core still has violations; each is a debt listed in
  anfs-io/docs item anfs-6g8un, and none is a pattern to follow.
- **Checked:** `tests/layering.sh` (and `bats tests/layering.bats </dev/null`) fails when a
  tracked non-doc file names a stack package, stack, stack executable or harness (whole words, any
  case; the names from the stack checkout beside this one, plus a fixed list). A known debt is a
  line in `.layering-allow`, `<path>:<term> <item-id>`; a new one there needs an item saying how it
  goes away. Runtime: `tests/layering.sh <runtime checkout> go`, its own `.layering-allow`.
- **Each package says its layer** (anfs-k61py): `meta: {layer: ...}` in its package.yml, one of
  `core` (the libraries, ppm, stm), `agents` (dsm, wsm, anfsd and nats, agm, psm, ...),
  `common` (for either way in: pcm, pmm, iso, mise, ...), `agents-extensions` (on an agents tool:
  the harnesses, agents), `fleet`, `fleet-extensions` (on the fleet tool: tsm, ...) and
  `person` (a person's own config: their git helpers, the shells). Repos do not move: the layer is a mark.
  `ppm validate [package...]` (`ppm validate`, lib/ppm/validate.sh) checks each against what it depends on: core
  on core; agents on core, common, agents; common on core, common; agents-extensions on those and agents; fleet on
  core, common, fleet; fleet-extensions on those and fleet; person on anything. Unmarked or a
  dependency its layer may not use fails; a dependency with no layer, or an extension of nothing
  of its own layer's, warns. `packages/ppm/tests/validate.bats` (with `ANFS_TEST_EXTENSIONS` and
  `ANFS_TEST_ANFS` set to those checkouts) holds every shipped package to it.
- **Own, wrap or plug** (anfs-t11yo, the person, 2026-12-28; the tests, the shapes and the table
  of what stands today: [docs/architecture/own-wrap-plug.md](docs/architecture/own-wrap-plug.md)).
  anfs **owns** its contracts and what it is for, **wraps** one engine chosen on purpose, **plugs**
  a contract one tool fronts with an adapter package per engine, prefers **plug by protocol** (an
  open standard, no adapter) wherever one exists, and meets a foreign bus with a **bridge**. Plug
  only when a second implementation is real (named) and the engines differ in code, not settings.
  A contract is written with its first adapter and settled with the second (a conformance suite, a
  fake); the union with capabilities, never the intersection; consumers ask the fronting tool,
  never an adapter. One declaration, `meta.<tool>.<contract>` (`name`, `wraps`, `speaks`,
  `priority`); the adapter an executable at `~/.local/lib/anfs/tools/<tool>/<contract>/<package>`
  (`ANFS_LIB_HOME`), `--json`, exit 69 for a verb it lacks. A wrap keeps a seam, made at the next
  touch. Agents and tools hold no bus client: they log events, anfsd ships them. "Backend" is
  always scoped (secrets backend, task backend). Today's `<tool>.d`, `meta.harness` and vsm's
  sourced backends are debts its follow-ups move.

## One tool keeps each kind

Every kind of thing has one tool, the kinds register's (`anfs kind list`), which alone reads
and writes its files, its state and its formats. Every other tool goes through that tool's
commands or its RPC, by who calls (below), never the files, even to read them, and never its library
(core's is the only shared one: anfs-860hm, Q5); a tool that needs something the commands do not
give asks for the command (an item on that tool), rather than reading around it. People and agents
edit a record's prose by hand; its fields change through its tool. (The person, 2026-12-24;
anfs-io/docs item anfs-860hm.)

**How a tool calls other tools and containers** (the person, 2026-12-30; anfs-io/docs item
anfs-lhj86, Q1, Q3, Q4):

- **A layer that consumes anfs** (cnfs, the products, another organisation's tools) **calls anfs's
  tools through RPC** (the toolkit API, "The toolkit API": `anfs rpc`, an SDK over the socket),
  never their commands. What RPC cannot carry yet is fixed in anfs (an item on the tool or on
  anfsd), never worked around in the consumer.
- **anfs's own tools call each other's commands with `--json`**, each declared in `depends:` ("A
  package calls what it declares"), and read their lists by key, never by column.
- **Into another's container only through `pcm bind|unbind <container> --as <consumer>
  key=value...`** and that container's own `bind`/`unbind` hook, undone by `unbind`: never its
  `local.env` (the person's CONFIG, "Where files go"), its files or its volumes. A setting the
  hook lacks is added to the hook (and to its declared `bind:` settings in `container.yml`), not
  written around it.
- **`pcm exec` (and `pcm shell`) into another's container is for a person and for the container's
  own hooks.** A tool runs there only what the container's README lists for consumers; anything
  else is a `bind` key or the service's published API. No check: review holds it.

- **What a tool keeps is declared** in its package.yml's `meta:`: a kind's `files:` (globs, as a
  path segment: `items/*.md`) and `fields:` (front matter: `state`), a resource kind's manifest
  (`manifest:`, else `<noun>.yml`), and `keeps:` for what is no kind: `state:` (the XDG
  directories `$XDG_{STATE,CONFIG,DATA,CACHE}_HOME/<name>` and their `<NAME>_*_HOME`; a package with
  `home/.local/bin/<its name>` keeps its own without saying so), `files:` (by what they are:
  `{store: [.anfs/store.yml]}`), `trailers:` (parsing one is its tool's; writing one is everyone's)
  and `library:` (its `_` functions are private: anfsd's alone, until anfs-1e99h; no other tool
  loads it, "A package calls what it declares"). `section:` is the path of its space.yml block's
  schema (`section.schema.yml`), the block keyed by the package's name (wsm's file, that package's
  block: anfs-98gdy). The rules: `lib/anfs/ownership.sh`.
- **Not a violation:** a drop-in its tool runs (`home/.local/lib/<tool>.d/`: an adapter is its
  tool's code), a container's hooks (pcm's), a package reading its own manifest, git history (the
  store's medium), core's public libraries.
- **Hand out the data, not the path.** A `--json` key that is a path to a tool's own file (`file`,
  `manifest`, `<x>_file`) invites its callers to read the file, where grep cannot follow; give them
  the fields they need instead, a record's body too (`dsm show --json`'s `body`). A record's path
  stays (`path`; a record kind's commands: prose is edited by hand, a person's editor needs it), and
  so does a validate row's `file`. The ratchet below holds it (`<path>:<tool>:handout`, anfs-860hm
  Q10).
- **Checked:** `tests/ownership.sh` (and `bats tests/ownership.bats </dev/null`) fails when a
  tracked file's code (comments, messages, docs and tests left out) reads or writes what another
  package declares it keeps; extensions: `tests/ownership.sh <extensions checkout>`. A known debt is
  a line in `.ownership-allow`, `<path>:<tool>:<what> <item-id>`, the item the one that removes it;
  the file only shrinks: a new hit fails, a fixed one's line is reported until it is deleted.
  `anfs tool validate <package>` has the same scan as its `keeps` row. What grep cannot see (a path in
  a variable, one from another tool's JSON) is still a violation.

## The document layers: client, tool, Quire, the store engine

**A document store's records pass through four layers at run time, each calling only the one
below, never around it and never up** (the person, 2026-12-28; anfs-io/docs item anfs-s38n0, the
diagram: [docs/architecture/document-layers.md](docs/architecture/document-layers.md)):

1. **client**: the person and agents at the CLI, the ui's plugins (through the toolkit API), agm
   and anfsd. A tool's commands and their `--json` only: no file, no path, no field's meaning (a
   workflow's states come from wim's commands; no constants of Quire's values, no id pattern of its
   own).
2. **tool**: wim for items and units; dsm's commands across the families (a client of each
   family's tool, never its own parse of their files) and `dsm doc` for the plain document types;
   vrm. It parses a request, checks a grant and applies Quire.
3. **Quire**: anfs's standard document types, what records mean: the `quire` package, data and its
   specification with no library (wim depends on it, dsm never does). The item's fields, kinds,
   workflow states each in a category (`open`, `active`, `done`, `dropped`: a tool binds to the
   category, never the name), the tags; rules as data, the computed ones (`after:`'s graph,
   blocked, progress) in the tool that reads it, wim for items. A document store's overrides are
   its `quire.yml`, read by wim, never by the store engine.
4. **store engine**: dsm's record layer (`dsm record`, the index, commits, migrate) over git and
   Markdown. It allocates and resolves every kind's ids (one grammar, not configurable: anfs-60e8g
   Q3; the pattern given out by its command, never copied), writes the front matter from the
   values a tool hands it, and may check a value is declared (a plain enum check), never knowing
   what a field means. A path, a file name or a key order never sits above it; a field's meaning
   never in it.

- **Two rules on two axes.** "Layering" above (layer marks; core never names stack) says which
  package may depend on or name which, fixed when a package is written and checked by `ppm
  validate` and `tests/layering.sh`. The document layers are a call rule inside one mark at run
  time: dsm and wim are both `agents`. Neither implies the other; both hold.
- **What "One tool keeps each kind" cannot see.** It stops a client or a sibling tool reading
  wim's files. The store engine keeps those files by declaration (`store: dsm` in wim's
  package.yml), so it passes `tests/ownership.sh` while it interprets them: the keeper of the bytes
  is not the keeper of the meaning, and the engine names no field or place of a kind another tool
  declares.
- **New code assumes the layers now.** Today's breaks are debts, never a pattern (item anfs-s38n0's
  section 3): the engine's second parse of items with the alias rule and what "active" is (dsm's
  readers onto wim's commands: anfs-akuyt), wim's `write.sh` writing front matter as text
  (anfs-o3ny7), the id grammar's two definitions and its copies (dsm's: anfs-akuyt; the others': anfs-89xei), the ui's states,
  priorities and file pattern (anfs-s8q3a), and the rest refactored together (anfs-89xei). Each
  refactor measures its cost on main and on its branch, and reports both.
- **Checked:** `tests/store-side.sh` (and `bats tests/store-side.bats </dev/null`), beside
  `tests/ownership.sh`, fails when the store tool's code (`packages/dsm/home/`) names a place
  (`items/`) or a field (`state`) of a record kind another package declares with `store: dsm`, read
  from the kinds' declarations, or when any package's code copies the id grammar (its one
  definition the store engine's); `anfs tool validate <package>` has the same scan as its
  `store-side` row. A known debt is a line in `.store-side-allow`, `<path>:<kind>:<what> <item-id>`,
  the item the one that removes it; it only shrinks: since sagebrush (anfs-89xei) the engine reads
  the declared places and a record's fields by its kind's `roles:`, and only the ui's copies of
  the id grammar are left (dsm's plugin's and the events page's: anfs-89xei Q5). A field read through jq or yq is beyond its
  grep: still a debt.
- **Own, wrap, plug**: Quire and the store engine are owned; the engine meets editors by protocol
  (git and Markdown). A task backend, were one ever reopened, would plug beneath Quire, a second
  store engine under the same document types.

## A package calls what it declares

**A package's executables and libraries call only the tools of the packages it declares in
`depends:`** (core's, the core layer's, always), **and load no library but their own and core's**:
another tool is reached through its commands, never its library (anfs-860hm, Q5; anfs-vkbjd). What
a package calls is then what ppm installs with it, and the `depends:` graph says the truth.

- **No cycle in `depends:`**: `ppm validate` (every package of every source) has a
  `depends` row per package, fail naming the loop (`a -> b -> a`); ppm install cannot order one.
- **Checked:** `tests/calls.sh` (and `bats tests/calls.bats </dev/null`) fails when a package's
  shell code (`home/.local/bin`, `home/.local/lib`; `distro/` is core's) runs a tool in a command's
  place (its line's start, after `|`, `;`, `$(`, `then`, `command -v`, ...; by its path; through
  `anfs_tool_bin`) of a package it does not declare, or names another package's library
  (`anfs_lib_dir <name>`, `.local/lib/anfs/tools/<name>`); comments, strings, heredocs and tests left out.
  Extensions: `tests/calls.sh <extensions checkout>`. A known debt is a line in `.calls-allow`,
  `<path>:<package>:<call|library> <item-id>`, the item the one that removes it; the file only
  shrinks. What it cannot see: a tool in a variable, software a package installs (brew, mise),
  Ruby or Go.

## Policy is configuration, not code

**A choice that one person, space or host could reasonably make differently is a setting, never a
constant.** Whether a report waits for its findings, how often it runs, which events notify,
which levels a guard allows, who approves: each is read from config (a space's `space.yml`, a
tool's `<tool>.env`, a format file), with a default that is documented where the setting is.
Code holds the mechanism and the default, not the decision.

- **The default is the safe one** (anfs-zzmqe): secure by default, easy to lower.
- **Hard-coding one is a finding,** like a layering debt: say so in an item rather than copying it.

## Every change to the machine is shown and reversible

**Any change anfs makes to a person's machine or settings MUST be reversible, and SHOULD be made
by a package, so it is shown when it is made** (the person, 2026-12-23, anfs-fdl9a). `anfs
implode` promises the machine back as it was: a change nothing undoes breaks that promise.

- **Reversible:** each change has its reverse in the same package or tool: its remove hook, its
  tool's `implode`, and so `anfs implode`. That covers a system or user setting (systemd's linger,
  a login item, `defaults`), a service unit, a line in a file the person owns, a link, and a
  directory made outside the tool's own. Record what was there before (the state file, as
  `$ANFS_STATE_HOME/linger` tells "it was on" from "anfs turned it on"), and restore that: never
  undo what the person had before anfs came.
- **Shown:** the change is a package's install (or a step a stack lists), so it appears in the
  plan (`-n`), in `ppm list` and in the install's summary, and its remove is one command. A tool
  that changes a setting as a side effect of something else (a service's install turning linger
  on) hides it: give it a package of its own that the others depend on (anfs/linger is the first:
  nats, anfsd and herdr depend on it; its install turns linger on, its remove and `anfs implode`
  turn it off when its record says anfs did).
- **Never at run time:** a command that runs (a dispatch, a session, a page of the ui) never
  changes a setting the person did not ask for; it says what is missing and the command that
  sets it (`anfs bus status`'s rows, `next:` lines).
- **What cannot be undone asks first** (`anfs_confirm`, the CLI rules), and says so; a change that
  cannot be undone and is not confirmed is a finding, filed as an item.
- **Shown before it is made: `-n`** (the person, 2026-12-25, anfs-d955c): every command that
  changes the machine is declared `cli_cmd ... --changes` and takes `-n` (`--dry-run`): the plan,
  the same things its run acts on, and nothing changed (its children stubbed or asked only
  read-only questions). Without `-y` at a terminal the same plan comes before the question.
  `ppm remove -n` is the shape (links, hooks, each formula and why, backups, brew's cascade); a
  tool that runs another's change includes that one's `-n` (`stm remove -n`, `pcm remove -n`).
  `anfs tool validate`'s `dry-run` row fails a `--changes` command with no `-n`, and warns on one
  named as a change (install, remove, up, down, apply, prune, implode...) and not declared.
- **The host's, declared: `--host` and `--bus`** (anfs-dvzsb): a command that changes the host
  itself rather than the XDG and ANFS homes a job's sandbox moves (HOME's links and files outside
  them, launchd, systemd, podman, tart, the keychain, the tailnet, an outside service) is declared
  `cli_cmd ... --host`; one the host's anfsd must see (an event it acts on, a key on the bus)
  `--bus`. They are labels, never options typed: cli.sh refuses such a command in a job's sandbox
  before it runs (`cli_guard`: paths.sh's `anfs_host_ok`, `anfs_bus_ok`; its `-n` goes on), and
  `anfs tool validate`'s `host` row lists them. No tool keeps a list of its own in
  `cli_before_command`; what is called by path (a library, a hook, a script with no table) asks
  `anfs_host_ok` itself.

## What This Is

anfs is a toolkit of bash tools that share one model of where things come from: **sources**.
A source is a git repo (or a local directory) with a priority; it holds **resources** (one
item each: `anfs/postgres`, `anfs/debian-13`) of **kinds** (a top-level directory, with its
tool). Merged across sources by priority they are **the catalog** (`anfs_catalog`, `resolve.sh`):
everything installable. A source may hold any of:

| Top-level dir | Tool | What it holds |
| --- | --- | --- |
| `packages/` | `ppm` | software and dotfiles: files linked into place (`lib/anfs/link.sh`) plus install hooks (most of this file) |
| `containers/` | `pcm` | podman compose services (`containers/<name>/compose.yml`) |
| `machines/` | `pmm` | machines (`machines/<name>/machine.yml`, and the standard sizes `machines/sizes.yml`); a host's networks are pmm's config, not in sources; see pmm |
| `skills/` | `psm` | agent skills (`skills/<name>/SKILL.md`), linked live where they are asked for (psm, wsm) |
| `spaces/` | `wsm` | spaces (`spaces/**/space.yml`: any directory with one, at any depth; see wsm) |
| `stacks/` | `stm` | stacks: manifests of the others, applied together (`stacks/<name>/stack.yml`; see "Stacks") |
| `people/` | `hrm` | people: a person's record (`people/<handle>/person.yml`), read in place, never installed; see hrm |
| `devices/` | `dvm` | hosts' records (`devices/<name>/device.yml`: its owner, public identities, joins to hubs), read in place, never installed; see dvm |
| `routines/` | `agm` | routines (`routines/<name>/routine.yml`: their triggers and steps), read where they are, the highest-priority source's winning; a space runs one by naming it in its `agm.routines`; nothing installed (see "Reports") |
| `releases/` | `vrm` | release resources (`releases/<name>/release.yml`: its parts in order, notes, gate), read where they are; nothing installed (see "vrm: releases") |
| `images/` | `pmm` (builds them) | the VM images machines run from (`images/<name>/image.yml`); `machines/images/` before anfs/pmm 0.15.0, still read for one release (see Images) |
| `roles/` | none: a shared library | to come: how a host is configured (Ansible roles first), applied by the tools' sub-commands: pmm (image builds), cim (real hosts) |
| `blueprints/` | none in core: a tool outside core applies them | things made outside this machine by OpenTofu (DNS, a static site, later Proxmox VMs and clouds): `blueprints/<name>/blueprint.yml`, the contract, beside one implementation folder per provider |
| `targets/` | none in core: the same tool | places to make them and how to reach them (a cloud account, a DNS provider's): `targets/<name>/target.yml`, its credentials as references, never values |
| `feeds/` | `anfs` (core's own) | public lists fetched into one machine database: `feeds/<name>/feed.yml` (its schema) and an executable `fetch`, read where they are, never installed (see "Feeds") |

ISOs are not a kind: they are **entries** in a source's `isos/isos.yml`, inputs images name, owned
by `iso`. One item of the catalog, of any kind, is a **resource**; what OpenTofu or Pulumi make is
the `blueprints/` kind (the Terraform resources inside a blueprint are that tool's own word).

`anfs` owns the organisations and sources (`anfs organization`, `anfs source`) and the commands
that span the tools: `anfs source install <source>` installs everything a source holds, tool by
tool (ppm, pcm, pmm, psm, wsm), and `anfs implode` is `stm remove system` (the toolkit is the stack `anfs/system`) with every other stack
and every tool's `implode` around it, then deletes the sources. Picking single
resources is each tool's own `install` (`ppm install lgat/rails`, `pcm install lgat/postgres`,
`psm install lgat/skill`, `wsm install lgat/tech`; `source/` means all of that kind).

**The kinds register** (anfs-x11ls) is the one list of kinds: core's own in the data file
`distro/lib/anfs/kinds` (`<name> <class> <noun> <tool> <manifest> [flags] [-- summary]`, its
header the reference: only `packages` and `stacks`, ppm's and stm's; core names no tool above it,
anfs-k61py), then the kinds ppm's installed packages declare in `package.yml` (`meta:
{kinds: [{name: people, noun: person, summary: "People: ..."}]}`: class `resource`, tool the
package's name and manifest `<noun>.yml` unless given; the summary is `anfs -h`'s Tools line;
`order:` its place in the install order, default 50; `stack:` what stm needs to hold it in a
stack, below), cached in `$ANFS_STATE_HOME/kinds/declared` and read again when ppm's
tracker or an installed package's `package.yml` changes (`lib/anfs/kinds.sh`). A tool run from its
own package (a checkout, before ppm installs it) knows its own kinds, and stm reads the
declarations of the packages a stack is about to install. pcm declares `containers/`, pmm
`machines/` and `images/`, psm `skills/`, wsm `spaces/`, iso `isos/`; `ANFS_TOOLS` is ppm, the tools
that install a declared kind (flag `installed`) in the register's order, then stm. A kind a stack
may hold declares `stack:` (`claims: true`: its tool takes `--by stack:<id>`; `build: true`;
`status: {running: up, stopped: stop}`: the status values and the tool's verb; `supported: [machine,
supported]`: the check whose 69 says this machine cannot run it; `have:` the yq expression that
reads `<tool> list --json` as `<resource> TAB <state>` lines), so `lib/anfs/stacks.sh` names none
of them. Two classes: a **resource kind** (a definition, one folder
each in a source's `<name>/`, holding its manifest) and a **record type** (a dsm type in a space's
document store: dsm's items, units, docs and register). Everything that lists kinds reads it:
`anfs_tool_dir <tool>` (one tool, its top-level directories), `anfs_kind_marker` and `anfs_kind`
(resolve.sh: the manifest and the noun), `anfs source list|show` (`provides`, the counts),
`anfs catalog list` (every resource kind's resources, from the sources), the reserved names (every
kind is a space's resource in the ui's URLs: no space may be called one) and `anfs kind list`
(the register itself, for the ui and a program). A kind is a declaration, never a kernel edit: pim
declares `blueprints/` and `targets/`, hrm `people/`, agm `agents/`. `isos/` is one file of
entries (`isos/isos.yml`, iso's), `roles/` a shared library no tool owns. pmm is the one tool with
two kinds, `machines/` and `images/` (`anfs_tool_dir pmm` says both), and `pmm install source/`
does images, then machines, itself. `anfs tool validate`'s `kinds` row holds a tool to its kinds: a
resource kind has its manifest (YAML: `<noun>.yml`, or a standard format with an `x-` extension
such as pcm's `compose.yml`), every kind a list and a show.

**The catalog and the tools, layered**: `anfs catalog list [kind...]` is what the sources hold, for
every resource kind, in one shape (KIND ID STATUS SOURCE DESCRIPTION; `--json` the manifest as
`spec`), nothing of this machine's, needing no tool installed; the kind's tool's `list` is the
kind on this machine (installed, running, deployed, its verbs).

What the tools share lives in `lib/anfs/` and nothing else does: paths (`paths.sh`), the
source lists and clones (`sources.sh`), and finding resources in the catalog plus ordering them by
dependency (`resolve.sh`). What `install` *does* stays in each tool.

**Inspect anfs state with anfs's own tools first.** Before writing your own commands (a git loop
over the sources, a `find` over `~/.local/state`, a `yq` over a record), ask the tool that owns
the state: the sources (`anfs source ls [--fetch]`, `anfs source show <source>`: branch, ahead, behind,
last fetch, changes), packages (`ppm list`, `ppm show`), containers and machines (`pcm`, `pmm`),
skills (`psm ls`), spaces (`wsm ls`, `wsm repo ls`), stacks (`stm ls`, `stm show`), events
(`anfs event ls`), each with `--json` for a program. If no tool can answer, note the gap in the
project's BACKLOG (what you asked, what was missing), then fall back to your own commands.

## Documentation: docs/ is for consumers, anfs-io/docs for developers

- **`docs/`** (this repo) is for **consumers**, the people who use the toolkit: how it works now,
  what they are looking at, how to get it working. Always current. Markdown and Mermaid, by
  category (`architecture/`, `concepts/`, `guides/`, `reference/`); the README's table of contents
  points into it, and is the ui's: its `##` sections are Help's sections in the rail
  (in its order, each a list of `- [Title](dir/page.md): what it is`), so every page must be
  reached from it (a section's own README.md counts; the ui's `test/help_contents_test.rb` checks). No history, no "we tried", no item ids in the prose. Guides are consumers' use
  cases, never how to build. Architecture goes only as deep as a consumer needs to understand what
  runs. A tool's reference stays in its package's README (core's and stack's); `docs/` links to it
  and never copies it.
- **The voice of `docs/`: written for a person with a goal.** The reader is someone who wants
  to get something done (run a home lab, keep their agents' work tracked) and may never have
  heard of an anfs tool. A page opens with their situation and goal ("So you're setting up a
  home lab..."), then what they will have at the end, then what they need first; only then the
  tools, each introduced in plain words the first time ("pcm, which runs containers for you")
  before any table of them. An index entry (`docs/README.md`, a section's README) describes the
  goal, never in tool names.
- **anfs-io/docs** (the anfs space's document store) is for **developers**, who build or extend anfs: its
  conventions and standards (how to write a tool, a Roda app, a ui plugin), internals, and how it
  got here: plans, findings, decisions and why, the work in progress.
- **A change that alters how something works updates `docs/` in the same commit**, or its message
  says why not.
- **The words: one glossary per audience, each term in one only.** A consumer's word (one they
  meet in `docs/`, a command's help or the ui) is in `docs/concepts/glossary.md`; a developer's (the
  internals, the format, the workflow) in anfs-io/docs's `GLOSSARY.md`, with where it was decided.
  A change that names or renames such a word updates its glossary in the same commit; `dsm validate`
  checks both (dsm's FORMAT.md 2.13), and the `domain-modeling` skill settles new ones.

## Stacks (stm, lib/anfs/stacks.sh)

stm, the stack manager, is core's (`distro/bin/stm`, beside ppm; `anfs stack` is its line in anfs's
Tools section; anfs-x11ls). A stack is a manifest of resources to install together: `stacks/<name>/stack.yml` in a source,
resolved like any resource (`<org>/<name>`, or a bare name through the priority order). It names
no target. Use one for anything non-trivial: an install that is repeated, or that spans more than
one resource.

```yaml
version: 0.2.0
description: LGAT's rails app and what it runs on
stacks: [lgat/base]                      # installed first
packages: [anfs/ruby, anfs/rails]
skills: [lgat/rails-conventions]
containers:
  - anfs/ui: { status: running }         # running|stopped
machines: []                             # running|stopped
```

- **Keys**: `version`, `description`, `stacks` and the kinds (`packages skills
  containers machines`). Anything else is 64, naming it (`show` and `install`). `spaces:` was a
  kind until units/machines/08 dropped it (unused): it is 64 saying `wsm install` installs a space.
- **An entry** is a string (`<org>/<name>`, what the tool's list prints, or a bare name) or a
  one-key map whose value may hold `status:` and nothing else. `status:` is checked against the
  kind: `running|stopped` for containers and machines; other kinds take none (64). Absent means the tool's default after install.
- **`stacks:`** resolve recursively with ppm's layering rule (a stack depends on its own
  organisation's sources, whatever their order, or a lower-priority organisation's: resolve.sh's
  `anfs_find` with the dependent's index); a cycle is 1, naming the chain. The order is depth-first, each stack
  once, dependencies first; then the kinds in anfs's order, not the manifest's: packages, skills,
  containers, machines. Remove is the reverse.

| Command | What |
| --- | --- |
| `stm list` (`ls`) | `STACK STATUS VERSION`: every stack in every source (and installed ones whose resource is gone); STATUS `installed`, `partial`, `-` |
| `stm show <stack>` | `RESOURCE KIND DECLARED ACTUAL FROM` (RESOURCE: the resource, its `<org>/<name>`; KIND its kind, as the code names it), the stacks it depends on first, after a `<stack> <version>: <description>` line (not in `--json`) |
| `stm install <stack>... [-y] [-t host] [--build]` | prints the plan, confirms (a stack is a group), installs kind by kind, then applies `status:` (`pcm up\|stop`, `pmm up\|stop`) |
| `stm remove <stack>... [-y] [-t host]` (`rm`) | the reverse, from the record: lists what it removes, what it lets go of (packages, skills: their tool removes each once nobody else asks) and what it keeps (and why), confirms |
| `stm path <stack>` | the stack's directory |
| `anfs source install <source>...` | every resource of a source, tool by tool (what `stm install <source>` was) |

**`system`** (`stacks/system/stack.yml`) is the toolkit, **the base**: `anfs/core`, `ppm`, `pcm`,
`psm`, `wsm` and `podman`, `node`, `varlock`, and the skills; **one service of its own, the
updater** (`anfs/updater`, with `anfs/linger` for it on Linux, anfs-3zpg1), and no container or
machine. `install.sh` ends with `stm install system -y` (then any extra
packages). **Scaling up** (several machines, agents run for you) is the stack **`bus`**
(`stacks/bus`, anfs-1cmao: its resources all core's; the
`agents` stack until anfs-mku3m, its record moved by stm and ppm upgrade, `stack_tidy_renamed`):
`stacks: [anfs/system]`, anfs/nats and anfs/anfsd (the bus), anfs/agm, and the skills agm, dsm
and orient. The dashboard is the stack **`ui`** (`stacks/ui`: `stacks: [anfs/bus]`, `anfs/ui`
running). A skill only some spaces use (`anfs-ui-page`, extensions' `project-eval`) is the
space's (its `space.yml`'s `psm.skills`). Nothing in the base needs it: every tool writes its events to the per-space log files,
and anfsd ships what is on disk when it first starts (a file with no cursor is read from its
start). The bus's command (`anfs bus`) is anfs/anfsd's `anfs-<name>`
executable (agm, a base tool, reads the run records and the approvals and names anfs/anfsd when the bus is missing), so the base has none (`anfs bus` is an unknown command there), and the bus's
library is anfs/nats's (`~/.local/lib/anfs.d/nats/bus.sh`). The dashboard (anfs/ui) needs only
core: it reaches the tools through the toolkit API, and hears the bus when it is there (its
container way, on hold, depended on it: `container.yml`'s `depends: [nats, anfsd]`). pmm and qemu are not in it: `ppm install anfs/pmm`. `anfs implode`, in order:
every other installed stack removed (last installed first, from the records' `installed_at`), each
installed tool's implode but ppm's (wsm psm pmm pcm; a tool that is not installed is never
called), `stm remove system` with `anfs/ppm` and `anfs/core` kept (`STACK_REMOVE_KEEP`), then
`ppm implode` (those two, packages installed outside a stack, ppm's dirs), then the sources and
anfs's dirs. A machine installed before stacks has no record: then `ppm implode` is what removes
the toolkit, as before. `stm install system` once on such a machine writes the record (nothing is
reinstalled: what is there is claimed by `stack:anfs/system`, and a tracker with no `by:` keeps
`manual`, so `stm remove system` would keep it; implode removes it anyway). Tests:
`packages/core/tests/system.bats`.

- Each claimless kind's tool runs once with every resource of that kind still missing (`pcm
  install`, `pmm install`); packages and skills, once per stack (below). One already there
  is not reinstalled.
- A tool not installed for a kind the stack has is 69 (`ppm install core/<tool>`), checked with
  the plan, before anything runs, unless the packages it installs (its own or its stacks') hold
  the tool (a package of its name: `system`'s `anfs/pcm` for `ui`'s `anfs/ui`); that tool is checked
  once the packages have run, before its kind (69 if it is still missing), and what it has is
  read then.
- A tool that exits 77 (a step needs sudo and nobody here can give it: no terminal, no
  `SUDO_ASKPASS`; ppm's system packages) stops the install once that kind is recorded: 77, the
  tool's own line saying what to run, then `anfs: installing <stack> needs sudo`; no later kind
  runs (no misleading "still not installed"). install.sh passes it on as its own 77 (anfs-d29d).
- Containers on a machine that can't run them (`pcm machine show` is 69: a Mac VM) are a
  warning, not a failure: pcm's line, then `anfs: containers need virtualization: on a host that
  has it, pcm up <containers>`; no `pcm install`, no container status, the rest goes on and the
  install is 0. They are recorded, so the stack is `partial`. Any other exit of the query (an
  older pcm's 64) installs as before. Any other failure stays fatal, and what a kind failed to
  install gets no `status:` (`pcm install` is `pcm up` already).
- `--build` installs only packages and skills (what belongs in an image), no `status:`; the record
  says `build: true`.
- `-t/--target` takes only `host` for now; anything else is 64 (container: and machine: are plan
  `stacks/04-boxes`).
- `stm install <source>` with a source's name is 64: "did you mean anfs source install <source>".
- **Packages and skills are claimed** (Records, below): for each stack resolved, its closure's
  packages go to one `ppm install -y --by stack:<org>/<stack> --if-missing ...` and its skills
  to one `psm install -y --by stack:<org>/<stack> ...`, there already or not. The tool installs
  what is missing, leaves what is installed as it is (ppm: `--if-missing`; psm puts a link back),
  and records the label `stack:<org>/<stack>` in its `by:`. The tools are stack-blind: the label
  is anfs's, and they never read anything into it.
  (A bare-name package with a layer not installed gets that layer: ppm resolves it.)
- What is there is asked of each tool with `--json` ("Lists and --json"): `ppm list --status=installed,outdated,gone`
  (`status` not null), `psm list` (`ok`, `partial`; a skill under its `skill` and each of its `asked` addresses), `pcm list`
  (`status` not null nor `shadowed`), `pmm list` (`running`, `stopped`). A bare name matches any
  source's.

**The record**, `$ANFS_STATE_HOME/stacks/<source>/<name>.yml`, one per stack installed, the stacks
it depends on included (installing `b` that depends on `a` records both). It is written as the
install goes, kind by kind, so a failed install leaves a record of what it did:

```yaml
stack: lgat/rails
version: "0.2.0"
installed_at: 2026-10-19T12:00:00Z
build: false
claims: true
resources:                        # the resources it installed (the key's name is the code's)
  - { kind: packages, resource: "anfs/ruby", from: "lgat/rails" }
  - { kind: packages, resource: "anfs/git", from: "anfs/system" }
  - { kind: containers, resource: "anfs/db", from: "lgat/rails", before: false }
```

- **Who may remove a package or a skill is its tool** (plan catalog/05-records): the record
  says what the stack did (`stm show`'s FROM), and the tool's `by:` says who asks. `stm remove
  <stack>` runs `ppm remove -y --by stack:<id> ...` and `psm remove -y --by stack:<id> ...` for what
  the record holds and is still there: each drops `stack:<id>`, and removes only what nobody else
  asks for (the person by hand, another stack, an installed package that depends on it), saying
  what it keeps (`keep   anfs/git: still asked for by manual`). `STACK_REMOVE_KEEP` (implode's)
  is never let go of.
- **Spaces, containers and machines** (wsm, pcm, pmm take no claims) keep `before:`: true when the
  resource's thing was there before this install and no other stack's record holds it (what another stack
  installed is anfs's, protected by that record instead). `stm remove` removes one only if
  `before: false` and no other record holds it; one removed by hand since is skipped.
  Re-running `install` never flips `before` from true to false.
- The record is deleted at the end of a remove; when a tool fails it is kept, to remove again.
- **A record from before claims** (no `claims: true`) is migrated once, at the next `stm install`
  or `stm remove` (`_stack_migrate`): each package and skill it holds that is still there is
  claimed by the stack in its tool (`before: false`: the stack's claim alone, `_PPM_MISSING_BY=none
  ppm install -y --by stack:<id> --if-missing ...`, so `stm remove` still removes it; `before:
  true`: the person's claim kept, ppm's `manual` for a tracker with no `by:`, `psm install` by hand
  too; then `psm remove -y --by stack ...` drops psm 0.2's bare `stack` claim). Then
  the record says `claims: true` and its packages and skills lose `before:`. A claimed package no
  source has any more (ppm's `gone`: stack/op, renamed anfs/1password) is skipped with a warning
  and the rest migrates (anfs-9q1t). A tool that fails or is missing leaves the record as it was,
  said, and it is tried again next time.

## Records (lib/anfs/record.sh)

What a tool installed, and **who asked for it**, is that tool's own record (plan
catalog/05-records). The tools share how they write one, not its layout:

| Tool | Its record of what is installed | Who asked (`by:`) |
| --- | --- | --- |
| ppm | a tracker per package layer, `~/.local/state/anfs/tools/ppm/installed/<source>/<pkg>.yml` (`version`, `installed_at`, `by`, `config_only`, `files`, `links`, `installed_deps`, `upgraded`) | yes |
| psm | one file, `$ANFS_PSM_STATE_HOME/skills.yml`, an entry per address (psm: skills, above) | yes |
| stm's stacks | `~/.local/state/anfs/stacks/<source>/<stack>.yml`: what the stack did (Stacks) | the tools' `by:` for packages and skills; `before:` for the rest |
| pcm, pmm, wsm | podman's labels, a machine's `state.yml`, a space's links: the thing itself | not yet |

- **`lib/anfs/record.sh`**: `anfs_record_lock <dir>` (the tool's run lock over files.sh's
  `anfs_lock`: 75 when another run holds it, 10 s of tries; a child of the holder, a hook or a
  callback running the same tool, passes: `_ANFS_RECORD_HELD`), `anfs_record_unlock`,
  `anfs_record_write <file> <text>` (atomic: `anfs_write_atomic`), and the `by:` list of a YAML
  node: `anfs_record_by`, `anfs_record_claim`, `anfs_record_unclaim`, `anfs_record_set_by`,
  `anfs_record_unclaimed` (a node with no `by:` reads as nobody, or as a given default: ppm's
  `manual`). It owns no schema: pcm's labels, pmm's `state.yml` and wsm's links stay what they are.
- **A claim is an opaque label a caller passes with `--by <claim>`** (ppm and psm, install and
  remove): the tool stores it in `by:` and matches it on remove, and never parses it or reads
  anything into it; only the caller knows what it means. It is any non-empty word of the record's
  characters (letters, digits, `: / . _ @ + -`; 64 otherwise). The default is `manual` (the
  person: `ppm install`, `psm install`; `hand`, its name before 2026-12-14, is read as `manual`
  everywhere and written back as `manual`); ppm's own is `dep:<source>/<pkg>` (an installed layer
  depends on it). Callers' labels, e.g.: `stack:<org>/<stack>` (`stm install|remove` of a
  stack), `container:<source>/<name>` (pcm: a container's `depends:`), `space:<id>` (a space's), `package:<source>/<pkg>` (a package asks for it; not built
  yet), `onboard`. **A thing is removed only when its `by` is empty.** The docs say "requested by";
  ppm's `claims.yml` (`ppm file claim`) is about who owns a file and keeps its name.
- **ppm** (`lib/ppm/by.sh`):
  - `ppm install` adds `manual` (or `--by`'s label) to each layer of what it was asked
    for, and `dep:<layer>` to each layer a resolved layer depends on (a bare name: every layer
    of it), the dependencies already installed and left as they are included. `--if-missing`
    ("ensure installed") leaves what it names as it is when every layer is installed, at any
    version, and claims it; independent of the claim (anfs passes it for a stack).
  - A tracker with no `by:` (written before it existed) reads as `manual`: nothing installed already
    is ever pruned unasked. A seed (no `version`: an older ppm's declared-resource handler wrote one; nothing does now) is nobody's.
    `_PPM_MISSING_BY=none` (anfs's stack-record migration only) makes such a tracker nobody's when a claim is
    added to it.
  - `ppm remove [--by <claim>]` drops that claim; a layer goes only when nobody else asks for it
    (dep: claims of layers no longer installed do not count; an installed layer whose package.yml
    depends on it does, recorded or not). Otherwise `keep   <layer>: still asked for by <who>`, its
    tracker rewritten with who is left. A manual remove of what installed packages depend on, with
    nothing else asking, is refused, naming them, and changes nothing (exit 1; one named in the
    same run is removed first, in any order); `-f` removes it anyway, saying who asked and what it
    breaks. A layer removed drops its `dep:` claims from every tracker; `ppm move` renames them.
  - `ppm prune [-n] [-y]`: the layers nobody asks for, dependents first, removed (asks; `-n`
    lists).
  - **From the record**: a layer whose source no longer has its package (`gone` in `ppm list`) is
    removed from its tracker (`ppm remove <source>/<pkg>` or a bare name): its links that still
    point where the package was, its links out of the tree, brew deps, backups, the
    tracker; no hooks. A bare name removes only the layers installed, and runs only their hooks
    (`Not installed: <name>` when none is); `<source>/<pkg>` with a source runs its remove as
    before, installed or not. `implode` removes whatever asked.
  - `-c` is recorded: `config_only: true` (a `-c` install over a full one does not set it; a full
    install clears it). `ppm show` says it, and who asked (`Requested by:`).
  - Trackers are written whole and atomically; one ppm run at a time changes what is installed
    (`$ANFS_PPM_STATE_HOME/run.lock`: install and prune but `-n`, remove, implode, move, file).

## Cascades: one library (lib/anfs/layers.sh)

Where documents, settings or policies cascade (a tool's default, an organisation's file, the
machine's, a space's space.yml), the merged view is made and shown one way (the person,
2026-12-23; anfs-io/docs anfs-5pzvj): `lib/anfs/layers.sh`. The caller names its layers lowest
first (`anfs_layers_add <name> --file F | --json J | --pairs ARRAY [--label L] [--at PATH]`;
`--pairs` a flat map the caller holds, read with no yq; the merge reads every --json layer in one
yq and every file in another, so a caller adds all its layers, several tools' at once with --at,
and merges once), any rule a key
needs (`anfs_layers_rule <pattern> merge|override|replace|union|refuse`; the defaults: a map's
keys merge, a scalar or a list is the highest layer's), and `anfs_layers_merge`. Every value
keeps the layer that stated it; a value no layer states is `anfs_layers_imply`'s (`implied`),
and a tool's built-in default is a layer of its own, the lowest (`wsm's default`). Shown as
`anfs_layers_yaml` (the files' shape, `  # <label>` after each value) or `anfs_layers_json`
(`values`, `provenance` by yq path, `layers`); `anfs_layers_get <path>` reads one value and
its layer. A caller whose merge has rules of its own (sources.sh's order by priority) hands the
library its values with `anfs_layers_set <path> <json> <layer>` and prints through it.

- On it: `anfs organization show` (sources.sh's view: default, org, machine, implied) and `wsm
  show`'s Policy (the coordinator, `agm.coordinator`, and `wsm.anfs`: wsm's default,
  `ANFS_WSM_ANFS`, space.yml). A drift check
  (wsm show's Recorded at install) is its own section, saying what it compares, never a layer.
  config.sh's settings (anfs-of5oc): each settings file two layers (its commented lines below
  its active ones), the lower layers' files lowest, then the linked file's, local, env; FROM is
  the winning layer's kind (default, layer, shipped, local, env), as before. `list` (--all too)
  merges every tool's layers (--pairs, each at .<tool>) in one merge, with no yq. dsm's stores up
  the space tree (stores.sh's `_pj_cascade`): a default (register: the top's docs), then one
  layer per distance up the tree, the farthest first, the space's own (up.0) highest.
- Not on it, each with its own provenance: ppm's package layers (a file whole from the highest
  layer, made as links: no document merged), pmm's image `from:` chain (root-only keys, the
  child's own: no merge), stacks (FROM), and the catalog's higher source wins (pcm, psm,
  resolve.sh: a lookup, shadowed).
- The coordinator cascade (the organisation's policy, the ancestors' spaces: anfs-1msga) is
  layers below the space's in `_policy_merged`, when it is built.

## Resources: the standard (lib/anfs/resource.sh)

Every kind of resource follows one standard (anfs-tq2dn, decided 2026-12-21). It has six parts;
not every type needs every part, and each tool's README says which it has and why one is missing.
Which tool has which today, and each missing part as a debt, is the table in anfs-tq2dn. A gap is
fixed in its own change, not copied as precedent.

| Part | What it means | The reference |
| --- | --- | --- |
| 1. One folder per resource | `<kind>/<name>/` in a source, holding the type's marker file (`SKILL.md`, `image.yml`); a name is one path segment (spaces nest: wsm's alone) | resolve.sh, `_ANFS_RESOLVE_MARKER` |
| 2. Source priority | the same name in two sources: the higher wins, the other is shadowed (listed, never what the bare name means); `<source>/<name>` names one | resolve.sh's `anfs_find`; ppm layers instead |
| 3. `from: <name>` | a resource extends another without forking it; it resolves to the same or a lower-priority source, and naming its own name is the next layer down (`you/debian-13` with `from: debian-13` is core's plus yours) | pmm's images ("Images") |
| 4. Install by address | a resource from outside any source (`owner/repo[:<name>]`, a URL) is installed and recorded with who asked (`--by`, record.sh); an address whose repo or name a source has is the source's | psm (npx skills) |
| 5. Live links | a source's resource is linked as its whole directory, one link per place (relative; wsm's absolute), never copied: editing it in the source changes every install; one from an address is a copy | psm, wsm (`lib/anfs/link.sh`) |
| 6. A skill | `core/skills/<name>/` teaches agents to write the type | `pcm-containers`, `pmm-images`, `hrm` |

**`lib/anfs/resource.sh`** holds the type-free parts, for flat types: a type is declared once
(`anfs_res_type <kind> <marker> <tool> [word]`), then `anfs_res_parse <kind> <address>`
(ANFS_RES_HOW `link` or `address`, _NAME, _ADDR, _SRC, _DIR, _REPO, _SHADOWED; _ANFS_RES_ERR in the
type's words), `anfs_res_list <kind>`, the links over places the tool names (`anfs_res_link`,
`_link_state`, `_unlink`), the install record (`anfs_res_rec_rows`, `_get`, `_find`, `_put`,
`_unclaim`, `_del`, `_move`: one YAML file per tool, a list under a key, an entry per canonical
address with `asked`, `how`, `dir` or `repo`, `by`, `installed_at`, `ref` or `version`), `--by`
(`anfs_res_claim`) and a resource's commit (`anfs_res_ref`). Its header is the reference. What
installing *does* (where the links go, how an address is fetched) stays the tool's: skill.sh is
the skills type over it (the harnesses' folders, npx), and psm's `_rec_*` are calls into it.

**A new type joins** by, in one change:

1. a top-level folder and a manifest; one tool owns it, declared in the kinds register (its
   package's `meta: kinds`, or core's `distro/lib/anfs/kinds` for core's own; `ANFS_TOOLS` when
   `anfs source install` should install it), with the noun for one, in the table in "What This
   Is" and in core/docs's concept pages (Sources and the catalog, Resources);
2. finding resources through resolve.sh with the marker, and declaring the type to
   resource.sh (`anfs_res_type`) for addresses, links and the record, rather than its own copies;
3. recording installs with `by:` and `--by` (record.sh, `anfs_res_claim`; `anfs tool validate`'s
   claims row), when the type is installed at all;
4. `from:` with pmm's resolution rule, when extending one makes sense;
5. a skill in `core/skills/` for writing it;
6. a manifest in `ANFS_META_KINDS` (core's lib/anfs/meta.sh), when the type is versioned with
   the release (vrm freeze sets its `version:`);
7. its README saying which of the six parts it has, and its row in anfs-tq2dn's table.

## Feeds (lib/anfs/feed.sh, lib/anfs/feed-fetch.sh)

A feed (rhino, anfs-io/docs nz6w7f3k91) is a resource of core's own kind `feeds` (the kinds
register), `feeds/<name>/` in a source, addressed `<org>/<name>`: `feed.yml` (name, version,
description, `schema: <org>/<name>`) and an executable `fetch` that knows its URL and format and
prints one JSON object per row (exit 0), or exits 3 for "not changed". It sources
`$ANFS_FEED_LIB` (feed-fetch.sh): `anfs_feed_get` (a GET with If-None-Match from the last load's
ETag; 3 on a 304) and `anfs_feed_pages` (a Link header's rel="next" followed). The rows' schema is
a resource of the kind `schemas`, in the stores' format (`schema.yml` and `schema.json`), that
depends on no record schema: a feed row is not a record. Core composes it with its `depends:` and
checks the rows with `lib/anfs/schema.sh` (the kernel's one validator), built without dsm's
commands or code so the two meet later; reading `schemas/` from core is that debt.

- **One database, a cache**: `anfs path show feeds` (`~/.cache/anfs/feeds.sqlite3`, the cache's
  root being the machine's scope; an organisation's own at `organizations/<org>/feeds.sqlite3`
  later, the same activity). A table per feed, its name with `-` and `.` as `_`, made from the
  schema's fields (string TEXT, integer INTEGER, number REAL, boolean INTEGER, array and object
  JSON TEXT; `x-anfs-key` the primary key), dropped and loaded again in one transaction with its
  entry in `_feeds` (etag, rows, loaded_at, checked_at, status, error). A fetch that fails, a row
  its schema refuses, two rows of one key or no rows: refused, the last load stands.
- **Commands**: `anfs feed list|show|refresh|create|remove|path|cd|validate`. The schedule is a
  routine, `routines/feeds` (`every 1d`, `anfs feed refresh`). Readers go through anfs's commands,
  never the database file (One tool keeps each kind).
- **A tool's own table** (no feed's): rows a search brings, for a listing that cannot be fetched
  whole, go in with `anfs_feed_upsert <table> <schema> <rows>`: checked against the schema, each
  put in by its `x-anfs-key`, a field a row leaves out keeping its value; the table made again when
  its columns are not the schema's. A feed's table is refused, and refresh never touches it
  (psm search's `skills_sh`, the schema `anfs/skill-listing`; herring, anfs-bk802).
- Shipped: the schemas `anfs/model` and `anfs/huggingface-model` (on it), the feeds `models-dev`
  and `huggingface-mlx`. Tests: `packages/core/tests/feed.bats` (a fixture HTTP server on the
  loopback, `fixtures/feed-server.py`).

## pcm: containers

A service is a directory, `containers/<name>/`, with a `compose.yml` (plain Compose: it marks the
directory, the kinds register's marker) and, beside it, its manifest `container.yml` (the
register's manifest), as a package has `package.yml`. Every key of pcm's is in `container.yml`,
never in `compose.yml` (sage ndtesnoyxz Q15, Q16):

```yaml
version: 0.1.0                              # set at a release (vrm freeze), never on a push
description: Postgres, for the services that need a database
upstream: docker.io/library/postgres:17     # what it is built from (attribution)
license: PostgreSQL
url: https://www.postgresql.org
memory: 512m                                # what it needs; also its limit
toolkit: write                              # the toolkit API (anfs rpc): read or write; absent, none
depends: [nats, anfsd]                      # packages it needs on the host; pcm installs them first
plugins: ui.plugin                          # packages' code it takes: their meta path (below)
requires: {postgres: "17-18"}               # the shared services' versions it supports (pcm upgrade)
lifecycle: {product: postgresql}            # its endoflife.date product (pcm upgrade -n's SUPPORT); hold: "<reason>"
bind:                                       # what its bind and unbind hooks take, and bind prints
  settings:
    database: {type: string, description: Its database, pattern: '^[a-z_]+$'}
  outputs:
    URL: {description: Its connection URL, sensitive: true}
tags: [database, area/storage]              # words to find it by: pcm list --tag (sage Q14)
depends_on: {postgres: {database: app}}     # the services it needs running first (a list, or each
                                            # to its bind hook's settings)
provides: proxy                             # a role: proxy, edge
ingress: {service: web, port: 80, hosts: [app.localhost]}   # a hostname through the proxy
overrides: [grafana-socket.${GRAFANA_SOCKET}.yml]           # compose files of its own, by setting
allow_mounts: [${ANFS_PCM_PODMAN_SOCKET}]   # host paths it may mount beyond its volumes
privileges: {cap_add: "<why>"}              # each elevated compose key it uses, with the reason
mounts: [{set: anfs-sources, target: /sources, service: app}]   # mount sets pcm generates
services: {snapshots: {optional: true}}     # a compose service's own keys, by its name
```

- **`bind:` is a service with a `bind` hook's**, required by `pcm validate` (its `bind` rule): a
  setting's words are JSON Schema's (`type`: string, integer, boolean or array, a setting given
  more than once; `description`, `required`, `default`, `enum`, `pattern`, an extended regular
  expression as bash's `=~` reads it; `items`, an array's; `sensitive`), an output's `description`
  and `sensitive`. `pcm bind`, `unbind` and `up` (a dependent's `depends_on` settings) refuse
  a setting it does not declare, or a value it does not allow, before anything starts (a field
  error, 64; manifest.sh's `bind_check`); validate also checks the hook takes what it declares and
  no more, and each dependent's settings (`bind.settings`). `pcm show --json` gives it as `bind`
  (`pcm.container.show`), `pcm help manifest` the shape.
- Every key but `version` is optional; an unknown key is a `pcm validate` fail. Nothing anfs
  needs goes into `compose.yml`: it stays plain Compose (its own `x-*-env` anchors are Compose's).
  A container without a `container.yml` fails validate, and so does an `x-pcm` left in a
  `compose.yml` (top-level or a compose service's), its message naming where the key goes
  (`compose.plain`); pcm never reads one there (no fallback). Leave a field out rather than guess
  it. `tags:` are lowercase words (letters, digits, `-`), a `/` for a namespace (`area/billing`).
- **`depends:` is the packages the service needs on the host**, as a package's `depends:` (bare:
  every layer; `<org>/<name>`: that one), under the dependency rule (the service's own source or a
  lower one; a local resource or a project's, anything; `validate` errors on a name no source
  has or only a higher one has, `lib/anfs/tools/pcm/packages.sh`). Every route that starts it (`pcm up`,
  `install`, `run`, and so `stm install` of a stack) has ppm install them first: `ppm install -y
  --if-missing --by container:<id> <missing>`, once per service of the closure that declares any,
  before validate (so a file a package makes, anfs/nats's reader password, is there to mount); a validate that runs without them (`pcm installation validate`, an upgrade's) takes an allowed mount that is missing while a package of `depends:` is not installed yet as a warning, an error once they all are (anfs-khyn's run 4); one
  `ppm list --json` first, and no ppm run when each is installed and already claimed by it. A
  failed install starts nothing. `pcm remove` lets go (`ppm remove -y --by container:<id>`: each
  package goes once nobody else asks for it; its summary lists them), `pcm implode` lets go of
  every `container:` claim. `pcm show` says them (`packages`). A container depends on what it
  needs, never says "install X": anfs/ui `depends: [nats, anfsd]`, so the bus comes with it by any
  route (the person, 2026-12-15). (pcm 0.13's optional mounts'
  `source:`, a host path mounted only when it existed, is gone with it: a mount a service needs
  is required; pcm 0.14.)
- **`plugins:` is the code other packages add to the service** (`lib/anfs/tools/pcm/plugins.sh`, anfs-skck):
  a path under package.yml's `meta:` (`ui.plugin`). At every `up` (the override is written then)
  one `ppm list --meta <path> --json` finds the installed packages that declare it (`meta: {ui:
  {plugin: ui}}`: a directory inside the package, never under `home/`, no `..`), and each one's
  directory (in its source's clone, links followed) is mounted read-only at
  `/plugins/<source>/<package>` in every compose service, listed colon-separated in
  `ANFS_<FIRST>_PLUGINS` (`_ANFS_UI_PLUGINS`; empty when none): pcm's own mounts, so no
  `allow_mounts`. A package installed or removed takes `pcm up` again (the override changed,
  so compose recreates the container). `pcm show` lists them (`plugins`, with the directory);
  `validate` errors on a declared directory that is missing or not one a package may declare, and
  on a `plugins:` that is not a meta path. anfs/ui takes `ui.plugin` (its README, "Plugins").
- **`up` is done when its containers are** (`_pcm_compose_up`, lib/anfs/tools/pcm/compose.sh, anfs-p81v):
  podman compose can exit 0 with the build failed and nothing created, so after compose up each of
  the service's compose services (those behind no profile, or a project's named ones) must have a
  container and one must run; otherwise the service's line is `failed` with the reason (`no
  container for <svc>: its build or create failed`, `no container running`), the run's tail shows
  the build's error, and the exit is 1. A container on an image other than the one its image name
  names now (`pcm build` since) is made again (`--force-recreate`, anfs-bt32), and `down` removes a
  container compose left behind (a stopped one pins its image). A stack's install fails (exit 1)
  whenever a resource's line is `failed`, whatever its tool's exit said.
- **`host.containers.internal` is the host's loopback on both platforms** (anfs-zwoc): macOS's
  gvproxy does it; on Linux anfs/podman links (Linux only) `~/.config/containers/containers.conf.d/50-anfs.conf`:
  `host_containers_internal_ip = "169.254.1.3"` and pasta's `--map-host-loopback 169.254.1.3`
  (podman's own `--map-guest-addr 169.254.1.2`, the host's address, is left). So the ui reaches the
  bus on 127.0.0.1:47222 at the same URL on both; every container can reach the host's loopback
  services, as on macOS. A running container gets it after podman's network restarts (`pcm down`, `pcm up`).
- `pcm list` has `VERSION`; `FROM` (`local`, `source/<org>/<label>`, as pmm's) is `--columns`/`--json`
  only, since `CONTAINER` says it (units/cli/06's L3); its `--json` adds `description`,
  `upstream`, `license`, `url`, `memory`, `toolkit`. `pcm ps` is what runs, a row
  per running container (`lib/anfs/tools/pcm/inspect.sh`): `NAME` (the service's) `STATUS` (podman's) `SERVICE`
  (the compose service; a one-off's own name, what `pcm logs -s` takes) `IMAGE PORTS FROM`; it
  takes the list flags, not podman's (podman's own view: `podman ps --filter label=io.pcm.id`).
  In a project (below) both show only its services, `<project>/<service>`; `-a` everything.
- **Projects: any Compose file** (`lib/anfs/tools/pcm/project.sh`, units/machines/07). `compose.yaml`,
  `compose.yml`, `docker-compose.yaml` or `docker-compose.yml` in the current directory or the
  nearest parent, short of `$HOME`, or `pcm -f <file>` (before the command) / `_PCM_FILE`; a pcm
  resource's own directory (a `container.yml`, or in `$_PCM_CONTAINERS_DIR` or a source's
  `containers/`) is never one. The project is its directory's name as Compose normalizes it, or its
  top-level `name:`; inside pcm it is one service, id `@/<project>` (`is_project`), run as compose
  project `<project>` (so `podman compose` there drives the same containers), labelled
  `io.pcm.id=@/<project>`, `io.pcm.source=@`. Its compose services are `<project>/<service>`
  (`project_canon`, `project_svc`: the compose argument, or `-s`, a name picks); in the directory a
  plain name is the file's service first, then the catalog's. `up`, `down`, `validate` with none
  named act on the project. Its volumes are Compose's (named ones, `<project>_<name>`, and bind
  mounts as written; only an anonymous one fails validate); `svc_volumes` (pcm's data dir for a
  service: its container's `volumes/` in the organisation that runs it,
  `organizations/<org>/containers/<name>/volumes/` (`anfs path show container`), a project's
  `$ANFS_PCM_DATA_HOME/projects/<project>`),
  `pcm_state_dir`, `pcm_local_env` and `override_file` keep a project's things apart from a
  catalog service of the same name. Its variables are Compose's (`.env`) unless an `.env.schema`
  is beside it. A `container.yml` beside its file is optional (pcm's keys, no `version` needed;
  a project's directory is told from a checkout's container by its place: `containers/<name>/`
  with a `container.yml` is a resource). A project's `depends_on` names anything in
  the catalog (`dep_canon`: it is the highest origin); nothing resolves a dependency to a project.
  Snapshots and reset refuse a project (its data is podman's volumes). `pcm init [image] [--name
  N]` writes a starter. No `depends_on` between pcm and pmm (stacks/04-boxes).
- **Snapshots are a group**, as pmm's (`lib/anfs/tools/pcm/box.sh`): `pcm snapshot list <service>` (`NAME
  STATUS`, `active` the one it runs from), `create [-y] <service> [name]` (no name: named for the
  time), `remove [-y] <service> <snapshot>` (its images, data and record; never the active one).
  `pcm reset [-y] <service> [snapshot]` goes back to one. The old `pcm snapshot <service> [name]` is
  64, naming the new form (`snapshot_old_form`, from `bin/pcm`). `pcm show` prints (lib/anfs/detail.sh; keys in "Detail views and --json"), all derived: the fields, each compose service's image (or
  `built from <context>/Containerfile`), ports, data (`organizations/<org>/containers/<name>/volumes/`
  and its bind mounts), the `.env.schema` names (`@sensitive` ones as `Secrets`, never values), deps,
  ingress and privileges; so a container README keeps only what it can't derive.
- **`memory:` is the limit**: pcm's override sets it as every compose service's `mem_limit`,
  whatever compose says, and validate errors when compose sets a different `mem_limit`.
- **`pcm up` checks there is room**, adding up `memory:` (a service without one counts 0):
  on Linux what starts against the host's available memory (`free`); on macOS what runs plus
  what starts against the podman machine's memory. On macOS with too little and nothing
  running, pcm resizes the machine (stop, `set --memory`, start) to the sum plus
  `ANFS_PCM_MACHINE_HEADROOM` (MiB, default 1024), and says so; with something running it refuses
  (exit 1) with the numbers, the containers a resize would stop, and `pcm machine resize <size>`.
  Nothing shrinks the machine. `pcm machine resize [size]` does it by hand: no size is what runs
  needs plus headroom; it confirms when containers run (`-y`).
- **A Mac without hardware virtualization** (a Mac VM: `sysctl kern.hv_support` is 0, no nested
  virtualization) can't run the podman machine. Before creating or starting it, pcm says so in
  one line and exits 69 ("this Mac has no hardware virtualization (a VM?), so podman's machine
  can't run; containers are unavailable here"): no image download, no machine. `pcm machine
  supported` is the same check alone (0, or 69 with the line). Linux runs containers natively:
  always supported. `pcm_hv_support` is the sysctl (tests stub it; `machine.bats`).
- **`toolkit: read|write`** gives the service the toolkit API (`anfs rpc`, below) with that grant;
  absent, nothing. On macOS the override sets `ANFS_RPC_URL=tcp://host.containers.internal:<port>`
  (the port anfs/core wrote, `$ANFS_STATE_HOME/rpc/port`) and `ANFS_RPC_TOKEN: "${ANFS_RPC_TOKEN:-}"`:
  the grant's token is only in the environment compose runs with (`compose_run`), never in a file
  pcm writes. On Linux the grant's socket (`$XDG_RUNTIME_DIR/anfs/rpc.sock` or `rpc-write.sock`)
  is mounted at `/run/anfs/rpc.sock` and `ANFS_RPC_URL=unix:///run/anfs/rpc.sock`. `pcm show` says
  `Toolkit: write`, never the token; validate errors on any other value. The code is
  `lib/anfs/tools/pcm/runtime.sh` (`toolkit_*`).
- The code is `lib/anfs/tools/pcm/manifest.sh`.
- **The local source and a container's settings**: `~/.config/anfs/tools/pcm/containers/<name>/`
  (`$_PCM_CONTAINERS_DIR`) is the unversioned, highest-priority source, and a directory there is a
  resource only when it has a `compose.yml`. This machine's settings for a container are
  `~/.config/anfs/tools/pcm/containers/<name>/local.env` (`pcm_local_env`, `KEY=value` lines read by
  `anfs_conf_read`, never sourced, nothing expanded), keyed by the name, so they apply to whichever
  source's resource of it runs. A directory with only `local.env` is settings, not a resource:
  it is in no list, shadows nothing and is not completed; a name resolves through the sources.
- **One of each infrastructure service, shared** (pcm's reason to exist; the person,
  2026-12-17): a service needing a database or a key-value store depends on the shared
  `postgres` (`{database: <name>}`: its own database and a login role owning it, never the
  superuser; the role's generated password in postgres's `state.env`, STATE) and `valkey`
  (`{}`) through its `depends_on` and turns off any its image bundles; ingress is the proxy (`ingress:`), traces go to `telemetry`.
  Its own copy only when the upstream cannot run on the shared one (a version or an extension
  bind cannot give), the person agreeing, under `## Not shared` in its README. The
  `pcm-containers` skill has the rule and how.
- **`depends_on` (container.yml) follows the dependency rule** ("Source Precedence"): a name resolves in the
  service's own origin or a lower-priority one (`dep_canon`, `lib/anfs/tools/pcm/sources.sh`), bare or
  `<org>/<name>`; one only a higher origin has is a `validate` error that says so. A local service
  may depend on anything; a source's never on a local one. The proxy and edges pcm adds itself
  (`ingress:`) are host settings and resolve as the command line does.
  Beside a local resource's `compose.yml` it is the same file. Precedence: the environment >
  `local.env` > the resource's `.env.schema` defaults (`export_env_overrides` exports it before
  varlock runs). `pcm show` prints `Settings: <file>` when it exists; `pcm validate` warns about a
  `local.env` for a name no source defines and a directory with neither file. A command that
  writes a container's setting for the person writes `local.env`: `pcm upgrade`'s pin (below).
- **What pcm records for a container** is `$ANFS_PCM_STATE_HOME/containers/<name>/state.env`
  (`pcm_state_env`): today the cloudflare-tunnel edge's `TUNNEL_TOKEN`, fetched on `pcm up` and
  written mode 0600 in a 0700 directory (the edge gets `ANFS_PCM_STATE_HOME` from `bin/pcm`'s
  export). `export_env_overrides` reads it after `local.env`, each name only when unset:
  environment > `local.env` > `state.env` > `.env.schema` defaults. `pcm show` prints `State:
  <file>` (never a value); `pcm remove` deletes the directory (the next `up` fetches it again);
  `pcm implode` deletes `$ANFS_PCM_STATE_HOME`. `pcm up` writes nothing under `~/.config/anfs/tools/pcm`.
- **One-offs** (`pcm run <service> [--] <cmd>...`, `lib/anfs/tools/pcm/run.sh`): `podman compose run` with
  what `up` gives the service, through its own override (`<name>.run.override.yml`: labelled
  `io.pcm.oneoff=true`, no ingress labels, no network alias), named `<name>-run-<hex>`, `--rm`
  unless `--keep`, `--no-deps` (run starts the `depends_on` services and the compose
  service's own `depends_on` first, as `up` would; not an ingress service's proxy or edges). Code
  that means a service's own containers filters `label!=io.pcm.oneoff` (`project_containers`,
  `pcm_containers`, `_box_container`); `ps` shows one-offs, `show` names kept ones, `remove` and
  `implode` delete them. There is no `pcm run <image>`: a stock image is `podman run --rm`.
  A compose service with `build:` whose image is not there is built first through `anfs_run`
  (the run's log; `-v` shows it), not inside compose run where the build would mix with the
  command's output; podman compose's own `Error: executing <provider> ...: exit status N` line
  is dropped from stderr, the exit is the command's.
- **Builds** (`pcm build [service...] [-- opts]`, `compose_command build`): `podman compose build`
  with `compose_flags`, resolved as `up` resolves (in a project none named is the project,
  `<project>/<service>` that compose service), validated first (`validate_services`, not the
  dependencies), a line per service (`built`, or `skipped` with no `build:`), compose's output in
  the run's log. up and run build only a missing image; build is how a changed Containerfile
  reaches them. `remove` deletes what Compose's `down --rmi local` deletes (`built_images`: a
  `build:` service with no `image:`, or podman-compose's rule, an `image:` without a `/`), also
  when the service is already down, and says it keeps an image `image:` names.
- **pcm's validate group** (`lib/anfs/tools/pcm/validate.sh`, anfs-g2buy): `pcm validate
  [svc|DIR...]` (`cli_validate_container`, the default) is static, a row a rule (`_pcm_v`: no
  finding is an ok row): no varlock, `.env` or podman; a variable's value is the environment's,
  `local.env`'s or `.env.schema`'s plain default (`schema_env`, under `_pcm_static`), and one
  only up knows (a function's, `ANFS_PCM_*` that pcm sets) is left alone (`env_unknown`). A DIR is a
  checkout's container: the directory beside it is an origin above the others for the run
  (`pcm_v_dirs`), so `--staged` and `--at` work. `pcm installation validate [svc...]`
  (`cli_validate_installed`; none named: those with data here) is the `.env` load through
  varlock, the allowed mounts, the pulled images' VOLUMEs and the edges' checks. up, install,
  build and run call `validate_services` (and up, run `validate_host_services`) in-process: the
  rows not ok on stderr, refused on a fail, next: `pcm validate|installation validate <names>`.
- **validate refuses a variable in another's default** (`${A:-${B}/x}`, `check_nested_vars`):
  Compose's, but podman-compose leaves it half-expanded (a volume is then "not defined in top
  level"); the error names the line. `$$` and comment lines are not read.
- **Logs** (`pcm logs <service> [-s NAME] [-f] [--tail N] [--since T] [-- opts]`,
  `lib/anfs/tools/pcm/logs.sh`): `compose_run ... logs` with `compose_flags`, as `up` runs compose, so all of
  a project's compose services without `-s`; compose logs reads the containers the file defines,
  so one-offs are out unless `-s` names one (then `podman logs`). No containers is 1. The zsh
  `podman compose --pcm logs` goes through `compose_wrapper` to it. Agents use `pcm logs`.
- **Binding** (units/machines/08: service binding, Cloud Foundry's and Kubernetes' term; pmm keeps
  `provision`, configuring inside a guest). A dependency's hooks are the executable files `bind`
  (on a dependent's `up`, once healthy: KEY=VALUE lines, exported as `ANFS_PCM_<DEP>_<KEY>`,
  anfs-xgpo4; `bind_dep` in deps.sh) and `unbind` (on a dependent's `remove` only: `down` keeps
  the data and the credentials). Until pcm 0.11 they were `provision`/`deprovision`: a resource
  with an old one fails validate (`check_old_hooks`), and `pcm provision`/`deprovision` exit 64
  naming the new command (`bind_old_form`); no alias.
- **Binding a consumer outside pcm** (`pcm bind|unbind <service> [--as NAME] [key=value...]`,
  `lib/anfs/tools/pcm/bind.sh`): the hook through `hook_run` (`lib/anfs/tools/pcm/deps.sh`), the one `up` and `remove`
  use for a dependent, with `ANFS_PCM_DEPENDENT` the `--as` name (`external`). bind starts the service
  with `compose_command up` when it is not running, then `wait_healthy`; stdout is `hook_pairs`
  (the KEY=VALUE lines), `--json` an object. Values are never logged, only key names. unbind never
  starts the service (exit 1, left in place).
- **Upgrades** (`pcm upgrade -n [container...]`, `pcm upgrade [-n] [-y] [--to TAG] [--from DIR
  --from-tag TAG] <service>`, `lib/anfs/tools/pcm/upgrade.sh`, anfs-hsf3; the person's design, 2026-12-17):
  container-independent, as binding is. A service's image tag is one schema variable
  (`${X_IMAGE}:${X_TAG}`); `outdated` is a row per such variable from the registry's tags
  (`podman search --list-tags`, cached per run; nothing pulled), compared by the numeric prefix
  at the pin's precision and with its rest (`18-alpine` against `19-alpine`, `18.4-alpine`
  against `18.7-alpine`). A dependent states what it supports in its container.yml, `requires:
  {postgres: "17-18"}` (`"15-"`, `"-18"`, `"7.2-"`, `"18"`; a bound compares at its own
  precision; `check_requires`: a range that does not parse and a service no source has are
  validate errors, one not in its `depends_on` a warning); the target is the newest tag every
  dependent allows. `upgrade`: refuses a target a range excludes (naming the dependent and its
  range), a new major without the resource's `upgrade` hook, several tag variables, and a
  running dependent; runs `upgrade_check` first (non-zero: refused, nothing changed); pulls, stops,
  backs up the volume to `$ANFS_PCM_DATA_HOME/upgrades/<name>/<from>-<time>/` (`data/`, kept; the
  hook keeps its dump there), pins `X_TAG=<target>` in the service's `local.env` (CONFIG: an
  explicit command), runs `upgrade <old-tag> <new-tag>` through `hook_run` (`ANFS_PCM_DEPENDENT=pcm-upgrade`,
  `ANFS_PCM_UPGRADE_DATA`, `_BACKUP`, `_SOURCE`, `_FROM_IMAGE`, `_TO_IMAGE`), starts it and waits
  healthy; on a failure the volume goes to the backup's `failed-data/`, the backup's data comes
  back, the old pin too, and the old version starts (exit 1). `--from DIR --from-tag TAG`: the old
  data was moved aside (the volume does not hold it); the target defaults to the pin, and DIR is
  the hook's `ANFS_PCM_UPGRADE_SOURCE`, never changed. `-n` is the row and `upgrade_check`'s lines
  (`--json`: `{"services": [the row], "steps": [...]}`). The source's own pin (the schema's
  default) is never written: `outdated` and `-n` say when it is behind (`source_behind`), for
  someone to bump for every host. anfs/postgres ships `upgrade` and `upgrade_check` (a major:
  `pg_dumpall` from a temporary old-major container on a copy, restored into a new cluster, then
  bind per database); its README has the detail. A run's output is 06's A (a line per step,
  a summary, `next:`).
- **Out of support** (anfs-pzce, slice 1; `upgrade.sh`, "support"): a registry says a newer tag
  exists, endoflife.date says a release line's end of life. `outdated` asks
  `$ANFS_PCM_EOL_API/<product>.json` (container.yml `lifecycle.product`, a map of tag variables for a
  resource with several; absent, the resource's name when it has one) once per product a run;
  the pin's cycle is the longest it starts with; SUPPORT `supported`, `ended` or `unknown` (empty:
  no such product), `product`, `cycle`, `eol` in `--json`. It writes what it learned to STATE,
  `$ANFS_PCM_STATE_HOME/outdated.json` (each product's cycles and each service's rows, dated, merged
  over the last). `pcm validate`'s `support` rule reads only that file (never the network;
  not for `--staged`/`--at`): out of support from the cycles and today's date (so a pin changed
  since, or a date passed since, is still judged), out of date while the pin is the one checked,
  and a result older than `ANFS_PCM_OUTDATED_MAX_AGE` days (14); warnings only, none for
  `lifecycle.hold`. Tests: helper.bash's `curl` serves `$T/eol/<product>.json`, never the network.
- Core's own service is `containers/ui` (anfs-ui, see Repository Layout): built from its
  `Containerfile` (`build: target: dev`), the service directory mounted read-only at `/app`, its
  port on `127.0.0.1` unless its `.env.schema`'s `ANFS_UI_BIND` says otherwise; `toolkit: write`.

## pmm: machines

pmm is the one tool for machines: it runs them, and `pmm image ...` builds what they run from
(pim, which used to build the images, was folded in). An image is built once and any number of
machines run from it, the way instances run from an AMI, each with its own name, disk and
settings. `pmm help resource` documents the resources; the shape:

```
machines/<name>/machine.yml    image (or media), size, cpus, memory, disk, disks, volumes, ports,
                               networks, environment, user, arch, gui, nested, provision,
                               user_data, description; x-* ignored
machines/<name>/user-data.yaml its user_data when machine.yml has none (cloud-init, below)
machines/sizes.yml             name: {cpus, memory, disk}
images/<name>/                 an image (a kind of its own, beside machines/): image.yml and everything its build reads (Images, below)
```

- **pmm's validate group** (anfs-g2buy): `pmm validate` (the default; machine.yml, a
  pmm.yml), `image validate` (image-validate.sh) and `network validate` (networks.yml: pmm's
  config, no kind of the register: `CLI_VALIDATE_KINDS`). The rules still say a problem with
  `_v_err`/`_v_warn`: validate.sh makes each a row (`_v_begin`/`_v_end` open and close a thing;
  the RULE is the key the message starts with, else the file or kind). A checkout's directory is
  an origin above the others for the run (`pmm_v_dirs`), so `--staged` and the pre-commit hook
  work. up, run, install and image build call `validate_quiet`/`validate_image_quiet` in-process
  (rows not ok on stderr, next: `pmm validate <kind> <name>`). Not yet static: the image's ISO and
  cloud image rules read iso's catalog itself (`iso validate` is a later step), and a
  provisioner's or installer's `check`, the host's arch and a network's subnet against the
  installed ones read this host. A provisioner or installer this host has not, or whose `check`
  fails here, is a fail of a work tree's resource and a warn of a tree's (`_v_host`: `--staged`,
  `--at`, the pre-commit hook), so a source's commit never waits on this host's packages
  (c4dbf876).
- **Compose's keys** (units/machines/07): `volumes:` (`HOST:GUEST[:ro]` or `{source, target,
  read_only}`; HOST relative to the resource's directory, `/*` each directory under it at
  `GUEST/<dir>`; `mach_volumes`, `vol_expand`), `networks:` (a list of names, or `name:
  {ipv4_address, mac_address}`; `mach_nets`), `environment:` (a map or `KEY=value` list, what the
  provision steps see; pmm's own names win), `depends_on:` (a project's machines only), `x-*`
  extensions. The old `shares:`, `interfaces:` and `profile:` are a validate error naming the
  new key (`PMM_OLD_KEYS`). Compose's `profiles:` (a service started only when its profile is
  asked for) is not a machine key, and the name stays free for that meaning (not built). A volume is mounted at GUEST: qemu's 9p tag is GUEST's basename (`vol_tag`) and
  the guest mounts it there over ssh; tart's `--dir` puts it under `/Volumes/My Shared Files/<tag>`
  and pmm links GUEST to that (`_tart_link_volumes`, with the boot account's sudo).

- **A name is one machine.** A resource is `<org>/<name>`; the machine's name is the disk, the
  snapshots and the runtime record. A source's resource makes `<source>-<name>` (`lgat/solana`
  is `lgat-solana`, `cnfs/rails` is `cnfs-rails`: two sources' `rails` never collide), the local
  source's (`~/.config/anfs/tools/pmm/machines/`) its plain name, and a machine.yml's `name:` any name
  (`mach_instance`, `sources.sh`). A directory already named `<source>-...` is not prefixed again
  (`lgat/lgat-solana` stays `lgat-solana`). `pmm up` takes the machine's name, `<org>/<name>`, or a
  bare name (the highest-priority source's resource). Two resources that give one name: the
  higher-priority one has it, the other is listed as shadowed and nothing else.
  `images` and `networks` are not machine names: `images` is the directory beside the machines,
  and `validate` and `run --name` refuse them. So is `image-...`: a tart machine is the VM
  `pmm-<name>`, and `pmm-image-...` are the builds.
- **A machine is defined or was run from an image.** `pmm run debian-13 --cpus 4` makes a machine
  from the image and starts it: named for the image, then `debian-13-2`, or `--name`. It writes
  no resource. The settings from the command line are `settings:` in the machine's own
  `state.yml`, beside its disk, and go with `pmm remove`; `up`, `down`, `reset`, `shell` and
  `show` read them there. In the code such a machine's id is `-/<name>` and every read of a
  setting goes through `mach_q` (`settings.sh`), so nothing else knows which kind it has.
  `run --no-start` only makes it; `run --rm` removes it at its `pmm down`. `pmm up` starts
  machines that are defined (making one first) or that a `run` made, and takes no `--image`.
- **No command writes a machine resource or a network definition.** `~/.config/anfs/tools/pmm/machines/` (the implicit
  `local` source) holds what a person wrote, like a source's `machines/`, and `pmm remove` and
  `pmm network remove` never delete one. `pmm show` and `pmm network show` print the settings
  (their `--json` as keys), so keeping something made on the fly is writing them into a
  resource; the YAML they used to end with is gone (units/cli/08).
- **`shell` logs in, `exec` runs a command** (`pmm exec web1 -- uname -a`). `exec` passes its
  argv as given (units/machines/09, 02's question 6): each word is quoted for the guest's shell
  (`shq`), so `pmm exec web1 -- printf '%s\n' 'a b' '$HOME'` prints `a b` and `$HOME`, and an
  agent never quotes twice; a shell line is `exec web1 -- sh -c '...'`. `shell web1 -- <words>`
  is ssh's way: the words joined into a line the guest's shell parses (anfs/core's round trip
  passes `'bash -s'` so). **Snapshots are a group**: `pmm snapshot list|create|remove`; `pmm reset <machine>
  [snapshot]` goes back to one.
- **`pmm logs <machine> [-f] [-n N] [--provision]`** (units/machines/08): its logs live in
  `$ANFS_PMM_STATE_HOME/logs/machine-<flat name>/` (`mach_log_dir`), kept across `down` and taken by
  `remove`: qemu's serial console (`serial.log`); tart has no serial console, so `tart.log` is
  pmm's own log of the tart run, and the help says so; `--provision` is the last provision run's
  log. One that is not there yet exits 1 (`has no <x> log yet`).
- **A machine stays on the build it was created from.** `state.yml` beside its disk records the
  image, arch, backend, build key, user and ssh key, and everything after it is made reads that, so
  a machine does not need its image's resource, or its own, to be stopped, reached or removed.
  `pmm reset` moves it onto the image's current build; `pmm show` says when there is a newer one.
- **A qemu machine is a qcow2 overlay on the build**, so the build is kept while the machine, or
  a snapshot taken on it, exists (Images, below). **A tart machine is a clone**, `pmm-<name>` in
  tart's store, and keeps nothing.
- **Snapshots cost nothing on either backend** (pmm 0.8, the person's parity ask 2026-12-15): tart's
  is a clone (APFS copy-on-write); qemu's is a qcow2 layer (`snapshot.sh`'s header). `snapshot
  create` moves the disk to `snapshots/<name>/.layers/<id>.qcow2`, frozen, and the machine goes
  on over a new empty overlay; `reset <m> <snap>` is a new empty overlay on the snapshot's layer;
  `snapshot remove` drops the snapshot's link, and a layer goes only when no snapshot, no disk and
  no layer above them stands on it (`snap_gc`, from each layer's `<id>.parent` and the machine's
  `layer` file), so no chain breaks and nothing is rebased; `reset` with no snapshot is the build
  again, as before. Not internal snapshots (`qemu-img snapshot`): they live in the disk that a
  reset onto a newer build replaces. A full-copy snapshot from before 0.8 becomes a layer by a
  move at the machine's next snapshot command (`snap_migrate`); a rename (`mach_rename`)
  re-points the moved chain's paths (`snap_repath`, `qemu-img rebase -u`).
- **A running qemu machine is stopped for a snapshot and started again** (pmm 0.18.1, anfs-zi1pp):
  the running path below is OFF unless `ANFS_PMM_SNAPSHOT_LIVE=1` (`snap_live_ok`). 0.18's path
  corrupted nested guests' disks on node2: it moved the open disk to its layer and put the overlay
  at its name, and `blockdev-snapshot` reopens the old top read-only **by its file name**, so qemu
  read the new empty overlay as the old disk. Fixed (anfs-zi1pp): **no file qemu has open is
  renamed while it runs**; proven on a plain qemu (snapshot-project.bats, "a real qemu": `-M none`,
  writes and reads through HMP `qemu-io`, which fails on 0.18's path). It stays opt-in until a
  nested guest on a real host proves it (the person's, on node2). The running path (pmm 0.18,
  anfs-74nh), when opted in:
  `snap_freeze_live`: QMP `stop` (drains and flushes), each qcow2 disk given its layer's name as a
  second name (`ln`: a hard link, nothing moved or copied) and a new overlay made at
  `live/<id>/<disk>` in the machine's directory with `qemu-img create -u` (qemu holds the disk's
  lock; the size is `query-block`'s), then `blockdev-add` of each overlay (`backing: null`) and one
  `transaction` of `blockdev-snapshot`s, then `cont`; `live/current` names the newest (a second
  running snapshot takes its files from there, `disk_dir`). The overlay's header names the layer,
  as an offline one's does; a raw extra disk is copied while paused. Once qemu is gone,
  `disk_settle` (mach_stop, down of one not running, `_up_qemu`, an offline snapshot, a rename)
  makes the newest overlay `disk.qcow2` again, pointed at its layer (`rebase -u`), and drops
  `live/`; every name it drops must be a layer's too (two names), or it changes nothing and says
  so. The drives are found by device (`virtio0`/`disk0`, `xdisk-<name>`): after a switch
  `query-block`'s `file` is a `json:` string. A failed switch takes the second names and the
  overlays away (`blockdev-del`; the disks were never touched) and resumes. What is saved is crash-consistent; `--stop` shuts down and starts again for a clean disk,
  as does a tart machine or one without a QMP socket or socat (`snap_live_ok`). `qmp_do` (qemu.sh)
  is one QMP session of several commands, failing on an error reply.
- **A project's snapshot** (anfs-74nh, anfs-j0v8's G4: a lab's checkpoint): `pmm snapshot create
  --all [name]` takes every machine of the current pmm.yml (`snap_project`: each must be made, in
  `depends_on` order). Running ones are all paused first, then each frozen, then all resumed: one
  instant for the cluster; one that fails drops the snapshot from every machine. With `--stop`, or
  when one cannot be paused, the running ones are stopped together (`mach_stop_all`, in parallel)
  and started again by one `up` in `depends_on` order: a cluster restarted a node at a time is
  worse than all at once. `pmm reset --all <name>` refuses unless every machine has it, stops the
  running ones together, resets each and starts them in that order. `pmm snapshot list --all`:
  SNAPSHOT MACHINES MISSING. `--json` on the two actions is `{"result":{project, snapshot, machines,
  restarted}}` (create adds `running`: taken running), for cim's metal provider. Tests:
  `tests/snapshot-project.bats` (a fake QMP socat).
- **A lab's machines** (anfs-whxu's Proxmox lab). `nested: true` (anfs-mh3b) gives a machine
  virtualization of its own: `nested_check` (qemu.sh) asks the host and `up` (and create) refuse,
  saying why and the fix, before anything is made or booted: Linux amd64 kvm_intel's or kvm_amd's
  `nested` parameter (`$_PMM_SYS_MODULE`); Linux arm64 `kvm-arm.mode=nested` on the kernel's command
  line (`$_PMM_PROC_CMDLINE`), then `virtualization=on`; macOS an M3 or later (`$_PMM_HOST_CPU`),
  macOS 15 and QEMU 11.1 (hvf's nested virtualization landed in 11.1), `virtualization=on`; an
  Intel Mac's hvf and any tcg guest never. amd64's `-cpu host` is every kvm guest's already.
  `disks:` (anfs-0hby) is a list of `{name, size, format}` (qcow2 or raw): `disk-<name>.<format>`
  beside `disk.qcow2`, made at create or at the up after it is added (`mach_disks_ensure`),
  attached as virtio disks with the name as the serial (`/dev/disk/by-id/virtio-<name>`), kept
  across down, gone with remove, new after a reset onto the build. **In snapshots**, so a reset
  brings back the disks the guest's state was taken with (an OSD or a pool that disagrees with its
  node's root disk is broken): a qcow2 one is a layer of the snapshot's id, `<id>+<name>.qcow2`,
  gone with it (`snap_gc`); a raw one is copied into the snapshot (`file_clone`: a clone on APFS,
  btrfs, XFS). Neither on tart: `up` says so. Tests: `tests/lab.bats`, snapshot-qcow2.bats.
- **Making a machine builds its image first** when its build is not current (`pmm image build`).
  Several minutes the first time.
- **Sizes** (`size:`, `pmm run --size`; `profile:`, `profiles.yml` and `--profile` before pmm
  0.7, renamed so Compose's `profiles:` keeps its meaning; the person's decision 2026-12-15) are
  found like every other resource: the first source in priority order whose `machines/sizes.yml`
  has the name is the whole size (`size_file`; the local origin's is
  `$_PMM_MACHINES_DIR/sizes.yml`). `stack` ships `small`, `medium`, `large` and `xlarge`. A
  setting is the first of: the machine's own, its size's, the size its image names
  (`machine.size`), then 2 cpus and 2048 MB (a tart machine: what its build has). A
  `profiles.yml` is not read; a size only one still defines fails validate saying to rename it
  (`size_missing`). A run machine's record from before 0.7 holds `profile:`, which pmm wrote: it
  is still read there (`mach_size`), and validate passes it. An image's `machine.min` fails `validate`, `run` and `up`.
- **One kind loaded per process** (`resolve.sh`'s `anfs_catalog`), and pmm has two: `bin/pmm`
  loads the images for `pmm image ...` and the machines otherwise. What the machine side needs of
  an image (`image_def_dir`, `image_build`, `image_ensure_built` in `settings.sh`) is asked in a
  subshell that loads the images. `__complete` loads neither.
- **Apple allows two macOS guests running at once.** `pmm up` counts tart's running macOS guests,
  whoever started them, and refuses a third before it clones or boots anything.
- `pmm install` (what `anfs source install` and a stack's `machines:` run) makes and starts defined machines; `pmm install
  source/` builds the source's images, then makes its machines.
  `ANFS_PMM_INSTALL=create` builds and makes but starts nothing, and `ANFS_PMM_INSTALL=validate` only
  validates, which is what the round trips use (no KVM in a podman box).
- **The sockets of running machines** (QMP, the guest agent) are RUNTIME, in `_PMM_SOCK_DIR`, by
  default `$XDG_RUNTIME_DIR/pmm` on Linux when that is a directory, else (and on macOS)
  `/tmp/pmm-<uid>` (`sock_dir_default`, `lib/anfs/tools/pmm/core.sh`); `implode` deletes it. Anything that
  runs pmm beside a real one (the bats helper, the e2e, `agm job`) sets it to a directory of its
  own; under bats both defaults are refused.
- **Media and blank machines** (`lib/anfs/tools/pmm/media.sh`). `media:` lists what a person would plug in:
  an `.iso` is a CD, any other file a USB drive (a Ventoy stick's image), each a path or an id among
  the ISO entries (`isos/isos.yml`: entries, not a kind of resource). `iso` (anfs/iso's tool, its own package that pmm and ventoy depend on; `anfs iso` is it) owns those entries and its store
  (`lib/anfs/iso.sh`, whose functions pmm and ventoy call): `iso pull` fetches ahead of time what a machine's
  `media:` or a build would otherwise fetch when it needs it (`iso ls` lists what is there,
  `iso catalog ls` the catalog). An argument is an id, `<source>/<id>`, a file name (which says
  its architecture), `<id>@<version>` or a glob; `iso source cd [source|id]` goes to a catalog
  (`iso source path`), and `iso remove` and
  `iso prune` are what deletes ISOs (`image prune` does not). An image names its ISO as a
  release (`iso: {arm64: debian-netinst@13.7.0}`) that its entry in core's `isos/isos.yml` pins
  (`releases:`, the sum per arch: part of the build's key, found with no network), so a build's
  ISO is never a stray to `prune` however new the release `iso catalog pull` finds. Media in the resource boot after the disk, so an empty disk falls through
  to the installer and what it installs boots from then on; `pmm up --media` is for one run and
  boots first. A machine with media and no `image:` is blank: an empty disk (`disk:`, 20G), no
  build, no hold, no login, so `up` does not wait for ssh and `shell` refuses. `pmm up --gui`
  gives a machine a screen: qemu's window where the host has one (foreground, like `--console`),
  else VNC on 127.0.0.1 (`ANFS_PMM_DISPLAY=window|vnc` decides otherwise); `--vnc` is VNC. A machine's
  `gui:` setting is the same, every `up`. pmm knows nothing about
  ventoy: its image is a file like any other (`--media "$(ventoy disk path)"`).
- **A screen on tart** (`gui:`, `up --gui`/`--vnc`): `window` drops `--no-graphics` from `tart
  run` (`_tart_run`, `TART_GUI`), so tart opens its window; `vnc` is `tart run --vnc`, the guest's
  own Screen Sharing in place of the window, at `vnc://<address>`, which `up` and `show` print
  (`run/<name>/screen`). A qemu machine's VNC is `vnc://127.0.0.1:<port>` there too.
- **Provisioning a machine** (`provision:`, `lib/anfs/tools/pmm/provision.sh`'s `mach_provision`): a list of
  `<provisioner>: <path>` steps, the path from the resource's directory (a project's: its
  file's), run in the running machine after its first `up` (state.yml's `provisioned:`, which a
  `reset` onto a build clears), and again by `pmm apply` and `up --provision`. The provisioner
  is the key, not an extension, and gets an image step's contract (Provisioners, below) with the
  machine's image, arch, backend and user, `ANFS_PMM_IMAGE_DIR` the machine's directory,
  `ANFS_PMM_IMAGE_FILES` empty, and `ANFS_PMM_MACHINE_NAME`. `validate` checks each step's provisioner
  (and its `check`) and file. No fingerprint: nothing is cached.
- **A machine's first boot is cloud-init's** (`user_data:`, `lib/anfs/tools/pmm/cloudinit.sh`,
  units/machines/09; `pmm help user-data`). A machine on an image whose root is a distro's cloud
  image (`cloud_image:`, below: core's `debian-13`, `fedora-44`) gets a NoCloud seed at create:
  the machine's own directory's `seed/` (`organizations/<org>/machines/<name>/seed/`: meta-data, user-data, network-config, kept to be read)
  and `seed.iso`, an ISO 9660 volume labelled `CIDATA` that bsdtar writes (macOS ships it,
  anfs/qemu installs it on Linux; no xorriso, mkisofs or mtools), attached read-only at every
  `up` (`qemu_argv_seed`, which also gives the disk `bootindex=0`: a cloud image boots from its
  removable path, found by PCI address, and `-drive if=virtio` devices follow every `-device`).
  - **user-data** is the machine's `user_data:` (a string whose first line is `#cloud-config`, a
    YAML map, or a path from the resource's directory; a source's machine.yml with none reads
    `user-data.yaml` beside it) with pmm's login added (`seed_user_data`): the machine's `user:`
    (else the image's) is cloud-init's default user (`system_info.default_user`, passwordless
    sudo, password locked), `users:` starts with `default`, and the image's public key is appended
    to the top-level `ssh_authorized_keys` (which are the default user's). So the image carries no
    key: a cloud build's poweroff takes it out (`ssh_poweroff_unkey`) and every boot pmm makes,
    the build's own, `image test`'s and a machine's, has a seed with it (05-push: a pulled image
    needs keys at first boot).
  - **meta-data**'s `instance-id` is `<mach_flat name>-<build key>` (recorded as `seed:` in
    state.yml); `local-hostname` the machine's name. A fresh disk (create, `pmm reset` onto the
    build) runs user_data again; a snapshot's disk remembers the instance, so its reset does not.
    snapshot.sh copies only the disk, vars and record, and `mach_seed` writes a missing seed again
    from the recorded id before the boot.
  - **network-config**: DHCP on every interface named `e*` (an image need not run its own DHCP on
    each, as the netinst Debian's dhcpcd does).
  - **Volumes are written as the host user** (anfs-i7hy). qemu's 9p shares with
    `security_model=none`: a file in a volume is the host user's (uid 501 on macOS), and the guest
    checks access against that uid, so the image's user (uid 1000) could not write its project. A
    machine with `volumes:` (or `up --volume` at its create) gets the host user's ids in its seed
    (`seed_volume_ids`, `seed_user_data`'s third argument): `users:`'s `uid:` (when cloud-init
    makes the user) and a `bootcmd` run once per instance (`cloud-init-per instance
    pmm-volume-ids`, `SEED_UID_SH`), before sshd and any login, which `usermod -u`s the user the
    build made (its home's files follow) and `groupmod -g`s its own group to the host's gid when
    no guest group has that id (macOS's 20 is Debian's `dialout`: the gid stays). A uid another
    guest account holds is left, and the boot's log says so. Not for root on the host, not when
    the document's own entry for the user has `uid:`, not on tart (its `--dir` shares map
    ownership already). The user is then a system uid (< 1000) on a macOS host: nothing pmm runs
    minds. Not virtiofs: qemu on macOS has no virtiofsd, and 9p's `mapped-*` models store the
    guest's view of ownership in xattrs, not the host user's access.
  - **First boot only** (the person, 2026-12-15): cloud-init's rule. `pmm apply` reruns pmm's
    own steps, never user_data; a changed user_data reaches a made machine at its next reset.
    `up` waits for `cloud-init status --wait` once ssh answers and warns when it ended in error
    (`seed_wait`), so user_data has run when `up` returns and before the provision steps.
  - `validate` checks it (`user_data_problems`): the file, the `#cloud-config` header, YAML, the
    shapes of `users`, `packages`, `write_files`, `runcmd`, `bootcmd`, `mounts`,
    `ssh_authorized_keys`; a top-level key not in `PMM_CLOUD_KEYS` is a warning and passed on.
    user_data on an image installed from an ISO or on a blank machine is an error.
  - **The macOS half** (tart, anfs-qcky; the person's decision: a subset over ssh): no cloud-init,
    so `tart_first_boot` (cloudinit.sh) applies `PMM_TART_KEYS` (users, ssh_authorized_keys,
    write_files, packages, runcmd) at the first up, before the volumes are linked (a path it makes,
    a synthetic `/src`, is where they link): `tart_user_data_script` writes a POSIX sh script
    (functions `ud_*` in `TART_UD_LIB`, values base64 or `shq`-quoted) that runs as root through
    the stock account's sudo and askpass, its output in the machine's `user-data.log`. Users by
    `sysadminctl -addUser` (`groups: admin` an admin, `plain_text_passwd` else a random one),
    joined to `com.apple.access_ssh`. pmm's login is the first of users: (state.yml `user:` from
    then on), given the image's key and the top-level keys; unlike qemu its password and admin are
    the document's (macOS's sudo asks). state.yml `user_data: pending` at create (a reset onto
    the build too), `applied` after; a snapshot's reset keeps the record. Other keys are skipped,
    and `validate` warns about each. Tests: user-data.bats (the script under sh with macOS's
    account tools stubbed; the first-up flow on the tart stub). No real tart VM has run it yet.
- **Not yet:** networks on macOS; installing a blank machine unattended.

### Projects: a pmm.yml (lib/anfs/tools/pmm/project.sh)

A source's machines are the catalog; a project's are in a `pmm.yml`, found as Vagrant finds a
Vagrantfile: in the current directory or the nearest parent, short of `$HOME` and `/`, or named by
`pmm -f <file>` (before the command; a directory means its `pmm.yml`) or `_PMM_FILE`. None found
is pmm without a project, unchanged. `pmm init [image] [--name N]` writes a starter.

```yaml
name: lab                       # optional: else the directory's name
machines:
  mac: {image: anfs-test-macos, volumes: ["./:/work"], gui: window, provision: [{sh: provision/mac.sh}]}
  deb: {image: debian-13, networks: [back], depends_on: [mac]}
networks:
  back: {kind: isolated, subnet: 10.30.0.0/24}   # the project's own: lab_back
  lan: {external: true}                          # a host network
```

- **One parser.** Each entry takes exactly a `machine.yml`'s keys, read through `mach_q` like a
  resource's and a run machine's settings, and checked by `validate_machine`. Its id is
  `@/<project>/<name>` (`mach_is_file`); `mach_yml` is the file, `mach_base` its directory, from
  which a relative volume HOST and the steps are read.
  `pmm validate` with no machine checks the file's shape and its machines; `up`
  validates first.
- **Identity: Compose's rule.** A project is its directory's name, normalized as Compose does, or
  its top-level `name:` (`project_id`). Two directories of one name collide as in Compose: `up`
  refuses a machine of the name made from another file (`project_adopt`) and says to give one a
  `name:`. Machines made before pmm 0.5 under `<directory>-<8 hex of its path's sha256>`
  (`project_id_old`) are `renamed` in `pmm list -a`; the project's next `up` adopts a stopped one
  (`mach_rename`: its directories, the tart VM and its snapshots, its reservations, its record) and
  refuses with `pmm down <old name>` first for a running one. A file's machine is `<project>/<name>`
  everywhere a name is a place (`mdir`, `run_dir`, `snap_dir`: a level deeper than the catalog's),
  and `<name>.<project>` where it must be one word (`mach_flat`: the tart VM `pmm-<name>.<project>`,
  the sockets, the ssh Host, a libvirt reservation). Its `state.yml` records `file:` and `project:`.
  `mach_made` and `mach_run_names` are every made and every running machine, both depths: what
  list, ps, implode, holds, networks, the ssh config and `free_port` read.
- **A plain name in a project** is the file's machine first, then the catalog's (`mach_find`;
  `-d` says which). `<project>/<name>` names a project's machine from anywhere. `up`, `down`,
  `provision` and `validate` with no machine act on the file's (`up` in `depends_on:` order,
  `project_order`); `list` and `ps` show the project's (`-a`: all, the project's first).
- **A project's networks** (top-level `networks:`) are its own: made with its first machine on
  one as `<project>_<name>` (`project_net_make`, recorded with `project:`), removed with its last
  machine (`project_nets_gc`); `external: true` (with an optional `name:`) names a host network.
- **Orphans.** Moving or deleting the directory, or taking a machine out of the file, leaves it an
  `orphan` in `pmm list` (`mach_orphan`: its recorded file gone, another project's now, or not
  defining it); `remove <project>/<name>` still removes it, and `up` refuses it from elsewhere.
  `up` in a file that is now the project's (the directory moved: the name is the identity) makes
  that file the machine's (`project_adopt` rewrites `file:`).
- **A reader of `pmm list --json`** that may run inside a project passes `-a`.

### Images

`pmm image list|show|new|build|test|export|import|push|pull|remove|prune|path|cd|validate`. An image is
`images/<name>/` in any source, or in `~/.config/anfs/tools/pmm/images/` (the implicit `local` source,
`_PMM_IMAGES_DIR`: a resource the person declares is CONFIG, laid out as in a source).

**Images were `machines/images/`** before anfs/pmm 0.15.0 (anfs-fxou): a source with no `images/`
but a `machines/images/` is read from there for one release, with a warning once per source and
run (`anfs_catalog`'s `<old dir>`, resolve.sh: `git mv machines/images images`); beside an
`images/` it is not read (warned). The local `~/.config/anfs/tools/pmm/machines/images/` likewise, when it
holds an image and `~/.config/anfs/tools/pmm/images/` is not there (bin/pmm). A build is keyed by what the
resource holds (image.yml, the answer file, the steps' fingerprints, `files/`), never its path,
so a moved image's build stays current.

`pmm help images` documents the resource; the shape:

```
images/<name>/
  image.yml       backend (qemu|tart), distro, arch, iso.<arch> | cloud_image.<arch>: <catalog id>
                  | from: <image> | base, installer: <kind> (with iso:, no answer file),
                  user, vars, build: {cpus, memory, disk}, machine:
  preseed.cfg | kickstart.ks | answer.toml   an ISO root image's answer file (${VAR} templated): required
  provision/*     the steps, in name order after the install, each run by the provisioner its
                  extension names: 10-base.sh (a script, as root in the guest), 50-toolkit.anfs
  files/          copied to the guest for the steps
  test.sh         what `pmm image test` runs on a throwaway boot
  README.md       what the image is for and what a machine gets
```

- **A Proxmox VE root** (`distro: proxmox`, `lib/anfs/tools/pmm/proxmox.sh`, anfs-6do3; stack's `proxmox`).
  Proxmox's installer reads no answer from the initrd: pmm renders `answer.toml` and its own
  `defaults/proxmox-first-boot.sh` (the user, its key, passwordless sudo, qemu-guest-agent, vmbr0
  to dhcp, the no-subscription repositories: pmm's login, as a seed is a cloud image's), and
  `proxmox-auto-install-assistant prepare-iso --fetch-from iso --on-first-boot` embeds both in a
  derived ISO, cached in `$ANFS_PMM_CACHE_HOME/proxmox/<key>.iso` (the ISO's pinned sum, the rendered
  answer and script). The assistant runs natively when installed, else in a throwaway podman or
  docker container of Debian trixie with Proxmox's repo (its archive key checked by sha512). The
  ISO boots as a CD (`-boot order=d -no-reboot`); the installer powers off (answer.toml's
  `reboot-mode = "power-off"`). The first-boot script is in the build key. `validate`: amd64
  only, `[first-boot] source = "from-iso"` required; an arm64 host and no assistant or container
  runtime are warnings. First built and tested on a real host (amd64 Debian 13, kvm nested) 2026-12-17 (anfs-6do3's log): the assistant runs with `--tmp` in the workspace (it writes beside its input otherwise, and the store is mounted read-only) and its output goes to stderr (`proxmox_iso`'s stdout is the path); pmm's ssh never sends the host's locale (`PMM_SSH_ENV`).
- **An installer root** (`installer: <kind>`, `lib/anfs/tools/pmm/install.sh`, anfs-3oay; stack's
  `truenas`) is installed from its ISO by an executable of its own, for an installer that reads
  no answer file (TrueNAS's, driven through its own API). pmm boots the ISO as it is, as a CD on
  the empty disk (`-boot order=d -no-reboot`, the user-mode network), and the kind does the
  install and ends the VM; "Installer kinds" below. **pmm has no login in such an image**, and
  nothing is faked to give it one: the build is the install (no ssh boot, no provision steps:
  `validate` refuses them; no finalize; `user:` is warned about and `img_user` is empty; no ssh
  key is made), no image can be `from:` it (`validate`), its `test.sh` runs on the host
  (`_test_on_host`), a machine run from it is not waited for (as a blank machine is), `pmm shell`
  refuses it, and `pmm down` goes to ACPI at once (any machine with no key of pmm's).
- **The directory is complete.** Everything a build reads is in it, as in a pcm service
  directory, except `lib/anfs/tools/pmm/defaults/finalize.sh` (and a proxmox root's first-boot script), which is pmm's so that no image can skip it.
  pmm ships no answer file, no step and no test: a root image has its own answer file or fails
  `validate`, and a new root for a distro that has one starts as a copy of it (`image new
  --copy`). `test.sh` is the image's, else the nearest up its `from:` chain; with none,
  `image test` says so and succeeds.
- **Every variable is in `image.yml`.** The answer file's `${VAR}`s are the root's `vars:`, plus
  what an image cannot know and `vars:` cannot override (`tpl_load`: `USER`, `FULLNAME`,
  `PASSWORD_HASH`, `KS_PASSWORD`, `SSH_PUBKEY`, `IMAGE`, `ARCH`), and `HOSTNAME`, the image's name
  unless `vars:` sets it. Nothing else has a default, so a name `vars:` does not set fails
  `validate` and the build. Comments in an answer file are rendered too. A value may have lines
  of its own (`img_vars` carries each in base64); `image show` prints it on one line, `\n` for a
  newline.
- **An ISO is a catalog id** (`iso.<arch>`, `lib/anfs/tools/pmm/iso.sh`), resolved the catalog's own way
  (`~/.config/anfs/isos.yml`, then the sources in order), so a person's catalog can point an id
  at a mirror. The entry must pin `checksum: sha256:<hex>`: the sum is in the build key, which is
  what keeps a repointed id honest. `validate` refuses an id the catalog lacks, an entry with
  only a `checksum_url`, and the inline `{url, sha256}` map that ids replaced. Core has its own
  `isos/isos.yml` because stack's catalog is not below core in priority.
- **`image show` prints what a build reads**: the answer file, the vars, each arch's ISO (its
  file in the store, present or missing), every step with its path (for a child, its parents'
  first, then its own; one nothing provides is marked), finalize, the test and the log
  directory. `--json` is the same as one object, each step with its `provisioner`. `_image_plan` (`registry.sh`) produces both: the text through `lib/anfs/detail.sh`, the JSON `_image_show_json`'s (`--detail-json records`: its keys are read).
- **`image new <name> --from <image> | --copy <image> [--source <org>/<label>]`** starts a resource
  in `_PMM_IMAGES_DIR`, or in a source's clone: a child (`image.yml`, an empty `provision/`, a
  README), or a copy of an image's whole directory (its README and `description:` included, to
  be rewritten). It only creates: an existing directory is 73, neither option without a terminal
  is 64. `--from anfs/debian-13` writes `from:` with its source, so it is that image and no
  other of the name; a plain name is written plain, and when it is another image from where the
  new one lands (`--source`), that is said.
- **The old shape is an error, not ignored**: a `scripts/` directory, a `scripts:` key, and
  `cpus`, `memory` or `disk` at the top level (they are `build:`'s) each fail `validate` with
  what replaced them, as does an `anfs:` key (it is a step, `provision/50-toolkit.anfs`). So
  does a key `build:` does not have, or a value that is not a number or a size. A `from:` image's `distro`, `iso`, `base`, `arch`, `vars` and `user` are warned about:
  its root's apply.
- **A root image is a distro's cloud image or is installed from an ISO** (units/machines/09,
  decided 2026-12-15: cloud images for machines, the installer builds for exports and hardware).
  `cloud_image.<arch>` names a release in the same catalog as an ISO, pinned the same way
  (core's `isos/isos.yml`: `debian-13-generic`, `fedora-cloud-base`; Debian publishes only
  SHA512SUMS, so its sha256 are pinned by hand after checking those). Its build is a copy of the
  qcow2 (`qemu-img convert`: the store's file is never a backing file) grown to `build.disk`,
  booted with a seed of pmm's login, then the steps and finalize as any build; no answer file
  (`img_answer_file` fails, `validate` warns about one and about `vars:`), no installer. Every
  image built on it is one too (`img_cloud` reads the root). core's `debian-13` and `fedora-44`
  are cloud images; `debian-13-netinst` and `fedora-44-netinst` are the ISO installs they were.
- **Root images from an ISO install unattended.** The kernel and initrd are read out of the ISO
  and the rendered answer file (plus the image's public key) is appended to the initrd as one
  more cpio archive, which the kernel unpacks with the rest: no HTTP server, no network
  dependency on the host. The installer powers the VM off (`-no-reboot`), then pmm boots the disk.
- **`from:` images are qcow2 overlays** on their parent's build. `from:` resolves like a
  dependency: to the same or a lower-priority source, so `lgat/app` may build on
  `anfs/debian-13` but not the reverse. Naming its own name is the next layer down:
  `you/debian-13` with `from: debian-13` is core's plus its own steps, and is what `debian-13`
  then means. Both are built. A name is one build record (`meta.yml`), so the shadowed
  resource's is `meta@<source>.yml` in the same directory, its disk beside the other's
  (`img_bname`, `registry.sh`); `image prune` keeps the current build of each.
  - Which record a resource has changes when the override is added or removed. The build does
    not: `build_one` finds the disk by its key and `build_adopt` moves the record (with when it
    was built and tested), so the root is not installed again. Removing the override leaves its
    build superseded: `prune` takes it once no machine is on it.
  - `<name>@<source>` names a record and nothing else. A machine's `state.yml` has the image's id
    (`anfs/debian-13`, `build_read`'s `B_NAME` is the plain name), which is what `holders_of`
    compares, so a machine made from the shadowed resource holds its build like any other.
  - `prune` deletes a `meta@<source>.yml` whose resource is gone.
- **Builds are cached by key**: a hash of `image.yml` (minus `description`, `machine`, `timeouts`,
  `arch`, `iso` and `cloud_image`: the ids), the arch, the ISO's (or cloud image's) pinned sha256, the answer file (an installer root: its kind and what the kind's `fingerprint` names, and no finalize), each step (its
  name, its provisioner and what its `fingerprint` names), `files/`, pmm's finalize step and the
  parent's key. `README.md` is not in it, nor is what
  another arch installs from; `build: {cpus, memory}` are.
  `pmm image build` is a no-op while the key is unchanged; `meta.yml` beside each build records
  it, with `tested_key` (the build `image test` last passed) and `exports`.
- **A disk with a build's key is that build, and is never written twice.** Machines and other
  images' builds are overlays on it, so `build_one` takes a disk that is there as built whatever
  the records say (the resource moved to another source, or is back at an earlier build), and
  `image build -f` refuses while a machine, a snapshot or another build is on the disk it would
  replace.
- **A step is run by a provisioner** (`lib/anfs/tools/pmm/provision.sh`): see "Provisioners" below. Every
  file in `provision/` is a step (a directory there is not, nor a dotfile), and one nothing
  provides fails `validate` and the build: declaring a step and silently not running it is the
  outcome ruled out, as with a `package.yml` key that has no handler.
- **Every qemu build ends with `finalize.sh`**: caches, logs, ssh host keys (regenerated at first
  boot by a unit pmm installs), machine-id. An exported image is a new machine wherever it boots.
  A tart build has no finalize step: it ends with a reboot, and `image show` lists none.
- **`test` is not `validate`.** `image validate` checks a resource without booting anything;
  `image test` (and `image build --test`) boots a throwaway copy of the build and runs `test.sh`.
  `image export` writes the build, and any `from:` chain under it, as one standalone qcow2.
- **A build moves between hosts as an export** (`lib/anfs/tools/pmm/image-export.sh`, `image-transfer.sh`;
  anfs-6733). `export` writes `<out>.qcow2`, `<out>-efivars.fd` (arm64) and
  `<out>.manifest.yml` (0600): `format: pmm-export-v1`, image, id, arch, `key` (the build key),
  `resource_key`, `tested_key`, `sha256` of each file, and the root image's ssh key (an ISO
  image has it in its disk). An export already there for the same key and compression is reused.
  - **The resource key** (`def_key`, `build.sh`) is what `build_key` hashes with the parent's
    resource key where `build_key` has its build's: it needs no build, so two hosts with the
    same resources (the whole chain) agree on it. A root's is its build key. It is null in the
    manifest of a build whose resource changed since (the import is then stale).
  - **`image import <file>`** (the qcow2 or its manifest) makes it this host's current build:
    `<key>.qcow2` in `images/<name>/<arch>/`, a `meta.yml` with `imported: {at, from, sha256,
    resource_key}`, the root's key in `keys/` when this host has none. Refused (65) on a bad
    checksum, a missing manifest, another `--arch`, an ISO root whose key here differs, and a
    resource key that is not this host's (or no resource here); `-f` imports it stale
    (`imported.resource_key: null`), so a machine's `up` builds it here. A disk with that key
    already there is recorded, never written again. `--move` (push and pull) empties the inbox.
  - **An imported build is current while its resource key is** (`build_imported_current`,
    `build_is_current`): `build_one` returns before building its parents, `image list` and
    `show` say built. Its record has no `parent:` (the export is flat), so `prune` and
    `dependents_of_disk` treat it as a root.
  - **`image push <image> <host>` / `pull <image> <host>`** are export + a transport's `put`, and
    a transport's `get` + import. A transport `<t>` is `xfer_<t>_put <place> <manifest>` and
    `xfer_<t>_get <place> <image> <arch> <dir>` (prints the manifest); the place's form picks it
    (`xfer_kind`): a plain name is an ssh host (the tailnet name), `s3://` (R2) and `oci://` (an
    RWS registry, oras) are documented stubs (69). ssh: `rsync --partial --compress` over
    `$ANFS_PMM_SSH` into the far side's `$ANFS_PMM_CACHE_HOME/inbox` (`image import --inbox` prints it),
    then `pmm image import --move` there; pull runs `pmm --json image export -c` there and
    copies back. A push whose build the far side has (`image show --json`) copies nothing. The
    far pmm is `$ANFS_PMM_REMOTE_PMM` with `$ANFS_PMM_REMOTE_PATH` before PATH (a non-interactive ssh
    shell has no rc). Tests replace `ANFS_PMM_SSH` with `tests/stubs/fake-remote-ssh` (a second HOME).
- **Access is by key only.** Each root image has its own ed25519 key, kept with its build and
  copied into each machine made from it (the machine's directory, `organizations/<org>/machines/
  <name>/`; anfs-384f5 Q12) (an ISO image has it in the image; a cloud image's is given by the
  seed at each boot);
  the user's password is locked unless `user.password_hash` is set. ssh is forwarded on
  127.0.0.1 only.
- **qemu**: hvf on macOS and kvm on Linux for a guest of the host's arch, TCG emulation
  otherwise (works, slowly). arm64 guests boot UEFI (a per-disk copy of the vars). A guest of the
  host's own arch that falls back to TCG (Linux: `/dev/kvm` missing or not writable, which is a
  user outside the `kvm` group) is warned about once, by `image build`, `run` and `up`
  (`qemu_accel_warn`); a foreign-arch guest is TCG by design and is not.
- **tart** (macOS guests, Apple silicon only) builds from an OCI base image instead of an ISO. A
  build is the VM `pmm-image-<name>-<key>` in tart's store; machines are `pmm-<name>`.
- **What is on a build is found by a scan, not recorded.** `holders_of` (`registry.sh`) reads
  every machine's `state.yml` and every snapshot's copy of it for the build key it is on: `web1`,
  `web1@s1`. `image prune` keeps such a build, `image remove` refuses it without `-f`, exactly as
  for a build another image is an overlay on, and `image list`'s `held` is the same answer.
- **`image list` is one row per built arch**, or one row with a null arch for an image with no
  build. `state` is `built`, `stale` (the resource changed since, or is gone), `unbuilt` or
  `shadowed`.
- `machine:` in `image.yml` (`{size: medium, min: {cpus, memory, disk}}`; `machine.profile` is a
  validate error) is for the machines
  run from it and never read by a build, so it is left out of the cache key.
- `build: {cpus, memory, disk}` in `image.yml` is the build's: what the installer runs with and
  the size of the image's disk. What a machine gets is its own setting or its size's. The file
  reads as two blocks: `build:` and `machine:`. A child's own `build.disk` grows its overlay
  (`qemu-img resize`, anfs-bc22; none is its parent's size, and a smaller one fails: a disk does
  not shrink); on a cloud image cloud-init's growpart and resizefs grow the root at the build's
  boot, as at a machine's with `disk:`; one installed from an ISO gets a note, and a provision
  step grows its partitions.
- **Where things are** (the paths register, anfs-384f5): builds by their definition in the cache,
  `~/.cache/anfs/images/<org>/<name>/<arch>/` (`anfs path show image`: rebuildable, used by every
  organisation's machines), a machine's disks, record, key and `snapshots/` in the organisation that
  runs it, `organizations/<org>/machines/<name>/` (`anfs path show machine`; a job's test VM in
  the job, `organizations/<org>/jobs/<job>/machines/<name>/`), what an installer kind generates (an admin password) in
  `$ANFS_PMM_STATE_HOME/installs/<name>/` (0700; STATE, as pcm's generated role passwords are), exports in `$ANFS_PMM_DATA_HOME/exports/`, pushed and pulled files
  waiting for their import in `$ANFS_PMM_CACHE_HOME/inbox/`, build workspaces and logs
  in `$ANFS_PMM_STATE_HOME/{build,logs}`, ISOs in anfs's store (`lib/anfs/iso.sh`). Settings that are
  only about images are `PMM_IMAGE_*` (`ANFS_PMM_IMAGE_INSTALL_TIMEOUT`, `ANFS_PMM_IMAGE_SSH_TIMEOUT`).
- **Out of scope:** deploying to hypervisors or clouds (Proxmox, AWS). pmm's job with an image
  ends at a tested build or an exported qcow2; deployment targets are a later kind of their own.

### Provisioners

The provisioner of `provision/<NN>-<name>.<ext>` is `<ext>`: an executable, the first of
`$ANFS_PMM_CONFIG_HOME/provisioners/<ext>` (yours, or what another package stows there; under a
package root the root's after it, core's `anfs_conf_dirs`: "The package root") and
`~/.local/lib/anfs/tools/pmm/provisioners/<ext>` (pmm's own, one directory link that no other package puts
anything in). It is the pattern of pcm's edge providers (`$ANFS_PCM_CONFIG_HOME/edges/<provider>`, then
pcm's own `edges/`). pmm ships `sh` and `anfs`; anything else is a file another package stows in
`$ANFS_PMM_CONFIG_HOME/provisioners/`, and pmm does not change to gain it. An ansible one would be a
stack package stowing `~/.config/anfs/tools/pmm/provisioners/yml` and declaring `brew: [ansible]`; none is
written.

| Verb | Does |
| --- | --- |
| `check` | Prints what is missing on the host (a binary, a version) and fails; nothing printed is ready. `validate` runs it once per provisioner an image uses |
| `fingerprint <step>` | Prints, one per line, the files the step's result depends on, the step first. pmm hashes them into the build key (a directory is walked, sorted, and a link in it is its target's name, not followed; a path is absolute or from the image's directory). One that fails, names what is not there, or does not name the step first fails `validate` and the build (`key_step` is what both read it with), so it is also where a provisioner refuses a step it cannot run |
| `run <step>` | Runs the step against the guest. stdout and stderr are the step's log; a non-zero exit fails the build |

Every verb runs in the image's directory, with an empty stdin, and is told what is being built.
`run` is also given the guest, as a way to run something in it and not an ssh session, so the
same provisioner works wherever the guest is:

| Variable | |
| --- | --- |
| `ANFS_PMM_IMAGE_NAME`, `ANFS_PMM_IMAGE_ARCH`, `ANFS_PMM_IMAGE_BACKEND`, `ANFS_PMM_IMAGE_DISTRO` | what is being built |
| `ANFS_PMM_IMAGE_USER` | the image's user |
| `ANFS_PMM_IMAGE_DIR` | the resource directory |
| `ANFS_PMM_IMAGE_WORK_DIR` | an empty directory for the call's own files, deleted after it (`anfs` writes the file its `fingerprint` names there) |
| `ANFS_PMM_IMAGE_GUEST_EXEC` | `run`: a command line that runs its arguments as root in the guest, stdin passed through (`$ANFS_PMM_IMAGE_GUEST_EXEC id -u` prints 0). `sh` needs nothing else |
| `ANFS_PMM_IMAGE_GUEST_PUSH` | `run`: a command line that copies a local path to an absolute guest path, as root: a file, or a directory's contents into that directory |
| `ANFS_PMM_IMAGE_GUEST_TRANSPORT` | `run`: `ssh` today. With `ssh`, also `ANFS_PMM_IMAGE_GUEST_HOST`, `_PORT`, `_USER`, `_KEY`, for a provisioner that brings its own connection (ansible) |
| `ANFS_PMM_IMAGE_FILES` | `run`: where `files/` is in the guest, empty when the image has none |
| `ANFS_PMM_IMAGE_SSH_PUBKEY` | `run`: the image's public key |

- **The names are tool-neutral on purpose** (`ANFS_PMM_IMAGE_*`): a step written today would run in a
  container build that set `GUEST_EXEC` to `buildah run <container> --`. pmm's own settings
  (`ANFS_PMM_IMAGE_INSTALL_TIMEOUT` and the like) keep pmm's prefix: they configure the tool and a step
  never sees them. Nothing names the old `PIM`-prefixed variables any more (`provision.bats` holds that).
- **The two command lines are scripts pmm writes for the build** (`guest_ssh`, `ssh.sh`), in the
  build's workspace. `exec` quotes each argument for the shell at the other end of ssh, which
  parses the line again, so a provisioner passes argv and never quotes for the guest. They hide
  the one thing that differs between backends: a qemu guest's user has passwordless sudo
  (`sudo -n`); a tart guest's stock account needs its password, so pmm puts an askpass helper in
  the guest before the first step (`_tart_guest`) and takes it out after the last, with
  `files/`. A provisioner never sees the password and does not ask which backend it is on.
- **pmm keeps** the order, pushing `files/`, the log (`_provision`: timing, `-v`, the tail on
  failure) and finalize. Between "waiting for ssh" and the shutdown, a build reaches the guest
  only through those two scripts: finalize and `test.sh` are run by `sh` like any `.sh` step
  (so an `sh` of your own in `$ANFS_PMM_CONFIG_HOME/provisioners` runs those too), and
  `user.authorized_keys` is appended with `exec` itself, by no provisioner.
- **The provisioner's own file is not in the build key**: a new `sh`, or a package upgrading its
  provisioner, rebuilds nothing. One whose change is another build prints its own path in
  `fingerprint`.
- **The workspace's path cannot hold whitespace** (`guest_ssh` refuses it): the two scripts are
  handed over as unquoted command lines. So `$ANFS_PMM_STATE_HOME` cannot either, to build or test.
- **`sh`** pipes the script to `bash -s` in the guest with every `ANFS_PMM_IMAGE_*` that means
  something there: not the `GUEST` ones, nor `DIR` and `WORK`, which are paths on the host.
- **`anfs`** installs the toolkit: `sources: pushed` (the guest clones them; the default) or
  `host` (this machine's source clones are copied to the guest's
  `~/.local/share/anfs/host-sources/`, and `install.sh --sources` links from there each source
  the guest's lists name: the tool's own list, `repo:`, and what `repo:`'s declaration names
  when it is an organisation's `.anfs`; the provisioner writes the guest's
  `~/.config/anfs/machine.yml`; a source none names is copied and unused), `repo:` (`install.sh --repo`; in host mode a host source's URL is its copy, so an
  unpushed repo works), `packages:`, `installer:`; any
  other key is refused by `fingerprint`, so by `validate` (a misspelt `sources:` would be the
  default). Each value is quoted for the guest's shell. It is
  the proof that the seam carries a provisioner that runs on the host and has inputs outside
  the image directory: its `fingerprint` names a file it writes with each source's commit and a
  hash of its uncommitted changes' names. It runs `install.sh` as the image's user through
  `su -l`, not a second ssh login, so it needs nothing but `GUEST_EXEC` and `GUEST_PUSH`.
- **A provisioner is an entry point**: it sources `lib/anfs/bash.sh` first (`bash.bats` checks
  pmm's own).
- Provisioners stay in `lib/anfs/tools/pmm/provisioners/` until pcm builds images with them; then they move
  to `lib/anfs/provisioners/`.

### Installer kinds (lib/anfs/tools/pmm/install.sh)

The provisioner pattern one step earlier (anfs-wvhe, decided 2026-12-17; anfs-3oay): `installer:
<kind>` in a root's `image.yml` names an executable, the first of
`$ANFS_PMM_CONFIG_HOME/installers/<kind>` (where a package stows one: `anfs/pmm-installers` ships
`truenas`), the package root's (`<root>/.config/anfs/tools/pmm/installers/<kind>`, core's
`anfs_conf_dirs`: "The package root") and `~/.local/lib/anfs/tools/pmm/installers/<kind>` (pmm's own: it ships none). pmm does not change
to gain a kind. Verbs, in the image's directory with an empty stdin:

| Verb | Does |
| --- | --- |
| `check` | Prints what the host lacks and fails; nothing printed is ready. `validate` runs it |
| `fingerprint` | Prints, one per line, the files the install depends on (absolute or from the image's directory; a directory is its tree). pmm hashes them into the build key after `installer <kind>`. None is allowed; the kind's own file is in the key only when it prints it (a kind whose change is another build prints `$0`). Failing or naming what is not there fails `validate` and the build (`key_installer`) |
| `run` | Installs. pmm has started qemu with the ISO as a CD on the empty build disk (`-no-reboot`), the user-mode network (ssh's forward and nothing else) and the serial socket; the kind ends the VM (the guest's reboot or poweroff ends qemu). Its output is the build's `installer.log` (`-v` streams it), the console's is `install.log`. A non-zero exit, `timeouts.install`, or the VM still running that long after fails the build |

| Variable | |
| --- | --- |
| `ANFS_PMM_IMAGE_NAME`, `_ARCH`, `_BACKEND`, `_DISTRO`, `_DIR` | what is being built (`_USER` is empty) |
| `ANFS_INSTALL_KIND`, `_DIR`, `_ARCH` | the kind, the image's directory, the arch |
| `ANFS_INSTALL_WORK` | an empty directory for the call, deleted after it |
| `ANFS_INSTALL_VARS` | a JSON file: `image.yml`'s `vars:` (`{}` with none) |
| `ANFS_INSTALL_STATE` | `$ANFS_PMM_STATE_HOME/installs/<image>/` (0700): what the install generates and keeps, an admin password at 0600, never printed or logged. Kept across builds: a kind reuses what it finds |
| `ANFS_INSTALL_QMP` | `run`: the VM's QMP socket (one client at a time: connect, send, close) |
| `ANFS_INSTALL_SERIAL`, `_SERIAL_LOG` | `run`: the serial console's socket (empty with `--console`) and its log |
| `ANFS_INSTALL_FORWARD` | `run`: a command, `$ANFS_INSTALL_FORWARD <guest port>`, that forwards a free 127.0.0.1 port (from `ANFS_PMM_SSH_PORT_BASE`+600) to that port of the guest and prints it: qemu's `hostfwd_add` on `net0` through QMP's `human-monitor-command` (`inst_forward_script`). How a kind reaches an installer's service at the guest's DHCP address (10.0.2.15 on the user-mode network) with no libvirt network and no port declared ahead |
| `ANFS_INSTALL_FIRMWARE` | `run`: `bios` (amd64, SeaBIOS) or `uefi` (arm64) |
| `ANFS_INSTALL_TIMEOUT` | `run`: `timeouts.install` |

- **An installer image's `test.sh` runs on the host** (`_test_on_host`, `image-test.sh`), in the
  image's directory, while a `-snapshot` boot of the build runs: it has `ANFS_PMM_IMAGE_*` (no
  `GUEST` ones), `_ANFS_TEST_FORWARD` (the same forward command), `_ANFS_TEST_QMP`,
  `_ANFS_TEST_SERIAL`, `_ANFS_TEST_SERIAL_LOG`, `_ANFS_TEST_TIMEOUT` (`timeouts.ssh`: the script
  waits for what it tests, as pmm cannot tell when such a guest is up) and `ANFS_INSTALL_STATE`.
- **The serial console is a socket** for every qemu run (`qemu_argv_io`): `-chardev
  socket,id=ser0,path=<sock dir>/<name>.serial,server=on,wait=off,logfile=<log> -serial
  chardev:ser0`, beside `<name>.qmp` (`qemu_serial_sock`). qemu writes the output to the log
  whether or not anything is connected, so `pmm logs` and the build logs are as they were, and a
  kind (or a later `steps` kind, anfs-a5mu) can type into the console. `--console` is stdio, as
  before.
- A kind is an entry point: a bash one sources `lib/anfs/bash.sh` first; one in another language
  is a bash wrapper doing that and calling it (stack's `truenas` runs a stdlib Python client).

### Networks (Linux)

Networks are not in sources (units/catalog.md, decided 2026-12-15): a host's networks are pmm's
config, `~/.config/anfs/tools/pmm/networks.yml` (`_PMM_NETWORKS_FILE`; `local/<name>` in `pmm network list`),
or made by `pmm network create`; a project's are its `pmm.yml`'s. `pmm help networks` documents
them; an entry's shape:

```yaml
lab:
  kind: nat               # nat | open | isolated | bridged
  subnet: 10.20.0.0/24    # nat, open, isolated: required
  interface: br0          # bridged: a bridge the host already has
  domain: lab             # optional
  dns: false              # nat, open, isolated, optional: libvirt's DNS off, its DHCP kept
  dns_servers: [10.20.0.1]  # with dns: false: what DHCP names (default the host address)
```

- **libvirt is used for networks only.** A nat, open or isolated network is a libvirt network
  `pmm-<name>` on a bridge of the same name (`net_lv`: a name over 11 characters, as a project's
  `<project>_<name>` often is, is `pmm-<8 hex of its sha256>`), with libvirt's
  dnsmasq for DHCP and DNS. nat is `<forward mode='nat'/>` (libvirt's rules let in only
  answers, and out only the subnet's sources), open `<forward mode='open'/>` (libvirt adds no
  rules at all: the host's routing and firewall decide, so a site's public addresses can be routed
  to a nested router; rws-xno2, anfs-vevwm), isolated no `<forward>`. pmm starts every qemu itself and attaches each interface with
  `-netdev bridge`, through qemu's setuid bridge helper. A bridged network defines nothing: it is
  the name of a host bridge, and **pmm never creates or changes a host bridge**.
- **The host setup is `anfs/pmm-network`**, one sudo: the libvirt packages, the `libvirt` and
  `kvm` groups, the helper setuid for `kvm` (`dpkg-statoverride`), `libvirt` in `nsswitch.conf`,
  and `/etc/qemu/bridge.conf` including `/etc/qemu/pmm-bridge.conf`, which the `libvirt` group
  writes. pmm adds a network's bridge there itself, so nothing after the package asks for root.
  `net_host_problems` (network.sh) says what a host lacks; validate, install and up all use it.
- **A machine lists `networks:`** (names, or `name: {ipv4_address, mac_address}`, as Compose's;
  `iface_defs` reads them as `network|address|mac`). At create each gets a MAC, kept in
  `state.yml` across `reset`; on a nat or isolated network it also gets an address to keep (its
  own, or the lowest free one; DHCP's own range is the upper half of the subnet), reserved in
  libvirt under the machine's name (`virsh net-update ... ip-dhcp-host`). Nothing is configured in
  the guest, so **an image must run DHCP on every ethernet interface** (pmm's Debian default does:
  dhcpcd's service instead of ifupdown's one stanza).
- **A made machine's interfaces follow its `networks:`**, as its `disks:` do (`mach_disks_ensure`):
  at `up` of a stopped machine, and at `install` with `ANFS_PMM_INSTALL=create`, `ifaces_sync`
  (interfaces.sh) compares `state.yml` with the resource (`ifaces_drift`) and, when they differ,
  gives back the reservations and records them again with `ifaces_record`, the old record as
  `<old>`: a network added gets a new MAC and its reservation, one removed is dropped with its
  reservation, an `ipv4_address` changed keeps the MAC and moves the reservation, and the order is
  the resource's, each MAC kept. An address another machine holds is refused before anything
  is given back. `up` prints a line per interface changed; `pmm validate` warns about each
  difference ("applies at the next up"; "after pmm down" while it runs). pmm still configures
  nothing in the guest: it runs DHCP on every interface and gets the new reservation from it (a
  guest with a static address of its own does not move). A tart machine has no such interfaces.
- **`dns: false` turns libvirt's DNS off on a nat or isolated network** (pmm 0.20, anfs-dh36x),
  so the host's own DNS server (a site's: cim's pcm-dnsmasq) can listen on the host address's
  :53, as on a real site. `net_xml` writes `<dns enable='no'/>`: libvirt runs its dnsmasq with
  `port=0`, DHCP only. dnsmasq names itself as the DNS server (DHCP option 6) only when it
  listens on 53, and libvirt adds none, so pmm adds `dhcp-option=option:dns-server,<servers>`
  through libvirt's dnsmasq namespace (`<dnsmasq:options>`, libvirt 5.6+): `dns_servers:`, else
  the host address. `domain:` is still handed out (option 15). The record keeps `dns: false` and
  `dns_servers` (comma-separated). **A changed `dns:` on an installed network** is applied by
  `net_dns_apply` at `up` (`ifaces_dns_sync`, before the machine starts) and at `network
  install`: the network is defined again from its record, keeping libvirt's `<uuid>`, its
  bridge's `<mac>` and every `<host>` reservation (`virsh net-dumpxml --inactive`), then
  destroyed and started. A restart deletes and remakes the bridge, and the taps of running qemus
  are not put back on it, so it is never done while a machine on the network runs (any project's:
  `net_machines`): up warns, naming them, and the next up with none running applies it. Nothing
  when the record agrees (a second up). `pmm network validate` (a project's: `machine validate`)
  warns while it differs. An external network's DNS is its owner's to set; one made by `network
  create` has no definition to follow.
- **A changed `kind:` on an installed network** (between nat, open and isolated; anfs-vevwm) is
  applied only by `pmm network install <network> -y` (a project's own network too, by its
  installed name: `net_def` reads its definition from the pmm.yml a machine of its project on it
  was made from): `net_kind_apply` stops the machines on it that run (`mach_stop_all`, any
  project's), defines it again from its record (`net_redefine`, as the DNS change does: uuid, MAC
  and reservations kept) and restarts it, then `net_make`, then `pmm up` of each machine it
  stopped. `-n` is `plan_net_kind`'s rows (stop, define, restart, start); without `-y` the same
  plan and a refusal naming what would stop. A change of kind opens or closes the machines to the
  host's LAN, so up never does it: `net_make` refuses, naming the command (`net_drift`: `kind`),
  and validate warns. To or from bridged, or another subnet, domain or bridge, is still `pmm
  network remove`, then install.
- **ssh goes to the first interface whose address pmm knows**, and that machine has no user-mode
  nic (`qemu_argv` with no port; `_PMM_SSH_HOST` in ssh.sh). A machine whose interfaces are
  all bridged keeps the user-mode nic and its forwarded port; `pmm show` asks the guest agent for
  the LAN's address.
- **A machine's networks are installed with it**, as its image is built with it (a host network
  from networks.yml; a project's own made). `pmm network install` takes networks.yml's names only
  (`source/` is refused: networks are not in sources). `pmm network remove` is refused while
  machines are on the network.
- **`pmm network create <name> --kind K ...` makes a network with no definition**, as `podman
  network create` does: its record (`$ANFS_PMM_DATA_HOME/networks/<name>/state.yml`, which every
  installed network has) is all of it, and a machine's `networks:` names it like any other
  (`net_known`, `net_setting` in network.sh). It is listed with no source.
- **`$ANFS_PMM_STATE_HOME/ssh_config`** (`_PMM_SSH_CONFIG`) holds a `Host` entry per running machine
  (any backend), rewritten by up and down. anfs/pmm links `~/.ssh/config.d/05-pmm.conf`, one
  `Include ~/.local/state/anfs/tools/pmm/ssh_config` line, so `ssh web1` works where `~/.ssh/config`
  includes that directory (anfs/ssh) and pmm never writes into `~/.ssh`. implode deletes the
  state file; `ppm remove anfs/pmm` unlinks the fragment. A moved `XDG_STATE_HOME` needs the
  fragment claimed and pointed there (`ppm file claim`).
- `_PMM_NET_BACKEND` is `libvirt` on Linux and `none` elsewhere, where a machine with networks
  does not validate. The tests stub `virsh` (`tests/stubs/virsh`) and point `_PMM_BRIDGE_CONF`,
  `_PMM_BRIDGE_HELPER` and `_PMM_SYS_NET` at a temp dir (`setup_net` in the helper).

## psm: skills

One model (plan catalog/03-skills, decided 2026-12-14): **a source's skill is live, everything
else is npx's, and whoever asks sets the scope.** `packages/psm/AGENTS.md` has the detail.
`npx` stays the name of how such a skill is installed (the record's `how`, `psm ls`): the skills
CLI's `add`, Homebrew's `skills` formula run directly, never npx itself (anfs-etut4).

- **Addresses** (`lib/anfs/skill.sh`'s `anfs_skill_parse`, shared by psm and wsm, over
  resource.sh's `anfs_res_parse`: "Resources: the standard"):
  `<source>/<name>` or a bare `<name>` (the highest-priority source's; a lower one is shadowed:
  resolve.sh's `anfs_find` with the marker `SKILL.md`, set per call) is a source's skill
  (`skills/<name>/SKILL.md`); `owner/repo`, `owner/repo:<skill>` and URLs are
  `npx skills`'s. psm intercepts: an npx address whose repo is a source's (its URL in the source
  lists), or whose `:<skill>` a source has, is that source's skill.
- **A source's skill is linked, never copied and never through npx**: its whole directory, one
  link (relative; a space's absolute: the one-link rule of `links: [<dir>/]`, "Linking"), at `.agents/skills/<name>`
  and in each installed harness's declared folder (`package.yml` `meta.skills.{user,project}`
  beside `meta.agent`; a folder that is, or links to, the shared one gets nothing more). Editing it
  in the source changes every install at once. **Live means the checkout's branch**: work on a
  skill in a worktree; it changes everywhere when merged.
- **npx's agents are the harness packages'**: `meta.agent` maps each skills-CLI id (what `add -a`
  takes) to its display name (what `list --json` says), `agent: {claude-code: Claude Code}`; one
  id or a list is ids with no display name, whose skills are always re-added. An agent whose
  `meta.skills.project` is the shared `.agents/skills` reads the CLI's copy itself, so a skill
  there counts as installed for it though the CLI's project list leaves it out. skill.sh reads
  both from the installed packages once per process (`_anfs_skill_table`; every source's packages
  for a name they lack, as for a harness being removed): core names no harness.
- **Who asks sets the scope**: the person, everywhere, through a stack's `skills:` (in their user
  source; `stm install` runs `psm install --by stack:<org>/<stack>`); by hand on this machine, `psm install`; a space,
  its `space.yml`'s `psm.skills` (wsm, below). A space never asks for a user-scope skill.
- **psm's record** (resource.sh's install record, the key `skills`), `$ANFS_PSM_STATE_HOME/skills.yml`: each install's canonical address and the
  addresses it was asked for by (`asked`), how (`link`, `npx`), scope, the source's commit (`ref`,
  a link) or npx's version, and who asked (`by`: `manual`, or a caller's `--by` label such as
  `stack:<org>/<stack>`; Records, above). `psm remove [--by <claim>]` drops one claim and removes the skill only when nobody
  asks. A linked skill's directory is re-resolved, not trusted: one moved to another source is
  `moved` in `psm ls`, and `psm apply` links it from there, claims kept. `prune [-n] [-y]` takes npx skills
  nobody recorded and dead links (no source has the skill, by address or name: not `moved`):
  their entries, every claim on them, and their links; it asks first, `-n` only says. `~/.config/anfs/tools/psm/*.yml` and `psm repo` are gone (`example.yml` is the migration
  note).
- **A space's skills** (anfs-fk39q): wsm hands a space's string entries of `psm.skills` to
  `psm __space`, which expands a selector as `psm list --all` selects (anfs-2fev4: `anfs/
  --audience user`, a `skill.yml` field being the list's `meta`), adds what each linked source
  skill requires (`skill.yml`, recursively) and the umbrella `anfs` (every space has it, at its
  root space's place), each unless the user scope has it (`~/.agents/skills/<name>`); wsm links
  what it returns. Asked once a run per chain's entries (wsm's `SK_ADDR_MEMO`). The user scope is
  the person's (a stack of theirs, `psm install`), never anfs's tool skills by default.
- **A tool names its skill, never installs it**: `package.yml` `meta.skill: <name>` (a source's
  skill) or `meta.no_skill: "<why>"`; `anfs tool validate`'s `skill` row fails on neither, on a
  skill no source has, and on an empty why. `psm pointer show` (agm's machine default start reads
  it first) points a session at the umbrella when it has one, the user scope's or its space's.

## hrm: people

`packages/hrm/README.md` has the detail; the `hrm` skill tells agents how to write records and
seats.

- **Two things, both hrm's alone**: the resource type `people/` (`people/<handle>/person.yml`:
  `name`, `identities` {`git` (a list), `github`, `tailscale`}, `level`, `timezone`; never a
  secret) and `space.yml`'s `hrm.people` (hrm's block: a space's seats, `role`, `person`, one
  `owner: true`; its schema hrm's `section.schema.yml`). Every other tool asks hrm through its
  lists' `--json` (`hrm ls`, `hrm seat list`, `hrm show --identity`), never reads the records or the block
  itself.
- **Records are resources**: found with resolve.sh (`anfs_sources people`, marker
  `person.yml`), a bare handle the highest-priority active source's, a lower one shadowed. They
  are read in place, never installed: hrm is not one of `ANFS_TOOLS`, and `anfs source install`
  does nothing for `people/`. A bare handle in a seat is the space's own source's record first.
- **The spaces are wsm's**: hrm reads them from `wsm ls --json` (`space`, `file`) and writes a
  seat into that `space.yml` in its source (yq, comments kept; atomic, under hrm's run lock).
- **The levels are a setting** (`ANFS_HRM_LEVELS`, lowest first: `consultant employee trusted`); the
  first is the default for a record without one. No access is granted by hrm yet: a level and a
  seat are recorded, nothing reads them to grant anything.
- **Validate**: `hrm validate` (the kind's, `--staged` at pre-commit) and `hrm validate
  seat` (the spaces' `people:`), the validate group's rows.
- Tests: `packages/hrm/tests/{hrm,seats,identity,validate}.bats` on a made-up organisation
  (`tests/fixtures/acme`): core's fixtures and docs never name a real person.

## dvm: devices

`packages/dvm/README.md` has the detail; the `dvm` skill tells agents how to join, approve and
revoke. The plan is anfs/docs anfs-u8krt.

- **The resource type `devices/`** (`devices/<name>/device.yml`: `owner`, an hrm handle or the
  organisation itself; `os`; `identities` {`tailscale`, `ssh`, `bus`: public facts only, the bus
  key a NATS user nkey's public half}; `joins` [{`hub`, `spaces`, `state`:
  `invited|joined|active|revoked`}]; `posture`, facts that gate nothing yet; never a secret).
  Found with resolve.sh (`anfs_sources devices`, marker `device.yml`), read in place, never
  installed. The name is the host's name on the bus (`ANFS_HOST`).
- **The identity is the host's; the spaces are each join's.** One record per organisation, in
  the source of the spaces it shares there; one source per join. The inviter is the hub.
- **Git is the channel**: `anfs device invite|join|approve|revoke` (dvm underneath) each commit to
  the source and push; the other host pulls. The invitation's code is a one-time nonce whose
  hash only is recorded; the bus key's private half stays on the host
  (`~/.local/state/anfs/tools/dvm/bus.nk`, 0600).
- **The tailnet is an adapter's**: `~/.local/lib/dvm.d/<package>/tailnet` (`facts`, `remove
  <node>`; 69 unavailable; a node's approval is the tailnet's deployment's), found by dvm (`anfs_lib_ext dvm`: the package root's too), `ANFS_DVM_TAILNET` overriding; dvm names no
  provider (`dvm help tailnet`).
- **The bus is anfs/nats's**: it renders from `dvm __bus` (plumbing: this host's key and seed
  path, the leaves of its active joins, the hubs it joined), each leaf its own NATS account
  on the hub; "The bus", below.
- **Validate**: `dvm validate` (the kind's, `--staged` at pre-commit), the validate group's
  rows; an owner is asked of hrm through `hrm show`.
- Tests: `packages/dvm/tests/{dvm,bus}.bats` on made-up organisations (`tests/fixtures`): the
  flow between temp-HOME hosts, and on real nats-server processes on loopback (two hubs, a space
  not shared does not pass).

## Reports: the facts, the report skills, their routines

A report accounts for what a space did, after the work: agm's hooks act before and during it (the
guard, a session's start), dsm holds the record (beret, 1z8u88k7lm, which retired rsm). Three parts,
each with one owner; the dsm skill's `references/reports.md` is the guide.

- **A report is a record**, a document of kind `report` of the schema `anfs/report`
  (`schemas/report/`): its fields flat, the window (`window_from_at`, `window_to_at`, each
  repo's commit), the items, the counts, the findings and the scores, written through dsm (`dsm
  doc create --kind report`), never a store's files.
- **The facts are dsm's**, gathered with no AI (`packages/dsm` `facts/`): `dsm fact list`
  (the claims of the store, the evidence of its repos, their reconcile, the report's draft front
  matter, heading and appendix) and `dsm fact reconcile` (the findings and counted scores alone;
  exit 1 on a finding `--fail-on` counts). The window of an entry starts where its last report
  ended (no gap, no overlap); `--release '<name> <version>'` reads a release record's window and
  items. vrm's gate reads the facts' reconcile.
- **The narrative is a skill's**: the report skills (`skills/{weekly-summary,digest,rollup,
  release-notes}/`), each its reader, sections and voice in `SKILL.md`, its settings in
  `skill.yml` (`schemas: [anfs/report]`, which psm adds to a space's store when the skill is
  installed there). None names a role, a deliverable or a harness; opinionated ones belong in
  other sources.
- **The checks are core's**: `anfs report check <file> --facts <facts> --checks
  trace,internals,percent` (`lib/anfs/checks.sh`), the narrative against its facts, exit 1 on a
  finding.
- **A routine runs them** (`routines/{weekly-summary,digest,rollup,release-notes}/`, agm's kind):
  a `run:` step for the facts, the `skill:` step, a `run:` step for the checks. A space names
  the routines it runs in its `agm.routines`, with its schedule, audience and inputs (`agm
  routine list|show|run`, the agm skill). Every policy a report could have (its checks, a
  finding's weight, the first window) is a setting of the skill or the routine, never a
  constant (core's "Policy is configuration").
- **The old shape**: a space.yml's `rsm:` block is retired: `wsm validate` warns, and `agm
  routine migrate -n` prints its entries as `agm.routines` entries for the person's `wsm section
  set`.

## Contexts: dsm context and the context keeper

A space's context says what it is, what is active, what was decided lately and what it is made
of (beret, 1z8u88k7lm, which retired cxm). The context-keeper skill has the commands and the record.

- **The facts are dsm's**: `dsm context gather` writes a record of kind `context` (the schema
  `anfs/context`) in the space's store only when the facts changed; `dsm context show --json`
  reads the latest; `dsm context render` writes `CONTEXT.md` beside `space.yml` in the space's
  source, whole, short, only when it differs. People write `AGENTS.md`, which points to it;
  nothing edits `AGENTS.md`.
- **The summary is a skill's**: the context keeper (`skills/context-keeper/`) writes the summary
  at the top (`dsm context update --summary`) when the facts changed; dsm names no agent,
  harness or model.
- **A routine keeps it** (`routines/context/`: gather, the summary, render), named in the
  space's `agm.routines`, its schedule its own. A space.yml's `cxm:` block is retired: `wsm
  validate` warns.

## vrm: releases

vrm (packages/vrm, plan anfs-s1gc3; a placeholder name) releases a set of repos together: a
release is a resource of a source's `releases/` (`<name>/release.yml`, data only, through
resource.sh: `anfs_res_type releases release.yml vrm release`), its parts in order, each an
`owner/name` repo found among the sources, the document store's repos and `ANFS_VRM_CHECKOUTS` by its
remote's address. Its README has the commands and the fields.

- **Stages**: cut (the window: the last release's record in the store, else the parts' tags, to
  each branch now), gate (the validate family on each part's repo at the cut's commit, a fail
  stopping it: `anfs source validate` on a detached worktree of the commit, removed after, each
  installed tool's `validate <noun> --at <commit> --repo <checkout>` for the kinds it holds
  (lib/anfs/git.sh's `anfs_git_kinds_at`), the hooks path from `anfs installation validate`; then
  the window's facts and their reconcile (`dsm fact list`), a row a finding, and the notes the
  store holds for the window (the gate writes none: the person or the release-notes routine
  does); `gate.waits` says what
  stops it; the person may go on past its findings, at a terminal or `-y`, and the record names
  the override and the findings), freeze (per part: ci, versions, pins, notes, tag, push,
  artifacts), record (a document of the store of Quire's kind `release`, `type: document, kind:
  release`, `releases/<release>-<version>.md`, every step's outcome: its fields Quire's, read and
  checked through core's `lib/anfs/quire.sh`; `vrm validate` checks the store's records by Quire's
  rules, `vrm migrate` moves one written before Quire 3). The gate's output is one table of the validate family's rows (`anfs_finding`:
  the parts', the reconcile's, perf's; `vrm gate -n --json`). Each step is written to `$ANFS_VRM_STATE_HOME/<release>/current.json` as it happens:
  a failure stops there and says the part and the step, and freeze again resumes at it. Pushed is
  never undone; a part's branch that moved after its tag is recorded with `vrm part update <release> <part> head=<commit>`.
- **CI before the tag, and the tag's run** (anfs-ov2uo): `ci` reads the last CI run at the
  cut's commit (a failure stops before the part is changed; asked first, `-y` tags anyway, the
  step `waived`), and `artifacts` watches the run the tag started, stopping at once on a failure
  with its job, step and link, before it waits for the sums. The runs are GitHub Actions'
  (`ANFS_VRM_GITHUB_HOST`, `ANFS_VRM_GITHUB_API`; `GH_TOKEN` when set): the one forge vrm reads; another's
  are unknown, said, never a stop.
- **Policy is the resource's**: the tags' form, the notes' report and place, what the gate
  waits on, where a part releases to; vrm.env holds only this machine's (how long and how often
  the freeze waits for a part's sums, more checkouts).
- **Where a part releases to is data**: `releases_to: {sums: <URL template>}` (`vrm help
  releases-to`), `{web}` (from the checkout's remote: ssh and https forms to `https://host/path`),
  `{tag}`, `{version}` filled in; vrm asks for it over plain HTTP until it appears. The template
  names no forge: it is in the forge's own form. Public files only.
- **Events**: `release.frozen` and `release.recorded`, subject `<release>/<version>`
  (`anfs_event_log --at` the store). Their catalog entry in anfs-io/events is proposed in
  anfs-s1gc3, not yet in REGISTRY.md.
- **Versions change at a release only** (anfs-0iq1y): freeze's `versions` step sets every
  resource of a part, and its `version_file`, to the release's; nothing bumps them on a commit
  or a push. cut takes the resource's version less its pre-release, the next minor when that one
  is released already.
- **Plugins** (`steps:` by stage) are the next slice: `_vr_plugin_seam` is the seam, and a
  resource that names one stops its stage saying so.

core's own release is `releases/anfs/release.yml` (events, runtime, core; runtime releases
its SHA256SUMS, core pins anfsd from it). Its version is core's own too: core's part names
`version_file: distro/lib/anfs/VERSION` (a part's file of one line, which freeze's `versions`
step sets with the resources, in the same commit), the one file anfs's readers read
(`anfs --version`, `anfs_installed_version`, `anfs rpc`'s version, the upgrade check's upstream),
at the same path in a checkout as in an install (anfs-3l4nz); none parses the release resource.

## Updates: anfs upgrade, anfs updates (lib/anfs/upgrade.sh)

Core keeps a host up to date (anfs-io/docs anfs-c1d9b, anfs-x3638; the person, 2026-12-23),
because a host with core alone (ppm for a person's own packages) needs upgrades too. The words
(anfs-x3638 Q4): a **host** is the computer running anfs (the consumers' glossary; a "machine"
there is a VM pmm runs), and `updates:` is the **host's update settings**, never a "policy" (a
value a space may tighten). **It behaves like macOS**: it tells the person an update is ready and
what it brings, downloads it ahead when the settings allow, and **installs only when the person
says** (`anfs upgrade`, or `--tonight`: once, in the window; `install: tonight`: each new set in
the window). Nothing installs at once on its own. Its fleet half (a release on the bus, a
breaking one upgraded together after a stand-down) is anfs-ewjz8, on the same settings and
hooks; its ui page, anfs-0ha10's, calls `anfs upgrade -n` and `anfs updates` through RPC.

- **The host's update settings** are `updates:` in `machine.yml` (`~/.config/anfs/machine.yml`), merged over
  core's defaults through layers.sh (`anfs updates show`, each value's layer; `anfs
  updates set KEY=VALUE`, `KEY=` the default again). `check` (`never`, `hourly`, `daily`, `weekly`
  or a schedule.sh schedule; default `daily`), `download` (`brew fetch` ahead; default `false`),
  `install` (`ask`, the default, or `tonight`: the tick schedules a new set for the window, once
  per set, never at once), `window` (`HH:MM`, two hours, or `HH:MM-HH:MM`, local; default
  `03:00`), `notify` (`anfs notification send` when a new set is ready and when an upgrade ends;
  default `false`), `development` (anfs-x3638 Q7 b; no default: unset, it is what the core
  source follows, true on its default branch, false at a `v*` tag). `development=true` also sets
  the core source's ref to its default branch (`anfs source update <core> ref=`, checked out by
  the next pull); `false` leaves it until a release's tag (the newest `v*` after a `git fetch
  --tags`) is newer than what runs: until then the core source is held (not pulled; `anfs
  updates show`'s `leaves_main`: "leaves main at the next release"), then the tick sets its ref
  to the tag and the upgrade's sources step checks it out (set there too when the tick has not;
  the way back puts the branch back at its commit). Off it, the core source's organisation's
  other sources (anfs's: its extensions and its own; anfs-lje1i, from 0.52.0) follow the release
  too, since every part is tagged with it: each is held at its newest release tag (a `held` item,
  never pulled at its default branch), and moved to a newer one when there is one (an `update`
  row, `<ref> → <tag>`; the sources step sets its ref and the pull checks it out; the way back
  sets it again); a source of theirs with no release tag yet is held where it is. The other
  organisations' sources keep following their branch (pulled). On Homebrew's anfs the formula follows
  releases: `development` is not its to set (a `skip` row, nothing written). A value not valid,
  or an unknown key, is warned about and the default used.
- **The check** (`anfs upgrade -n --fetch`; the timer's tick runs the same) fetches, then lists what is ready and what it brings: anfs
  itself (ppm's `lib/ppm/anfs.sh`: Homebrew's tap after `brew update`, its owner only, or a
  checkout's upstream `distro/lib/anfs/VERSION`; the release's notes, `docs/releases/<major>-<minor>.md`), each
  source behind its upstream (the commits' subjects), and `ppm upgrade -n`'s packages and
  software. A set not said before is `upgrade.available`. `-n` alone reads what is known and fetches
  nothing. Its rows are THING CHANGE STATUS DETAIL (an `update` row per thing ready, a `run` or
  `skip` row per step, kind `step`); its `--json` those rows as JSON Lines, then a `result`
  (`version`, `available`, `ready`, `checked`, `scheduled`, `scheduled_until`, `put_off`, `last`,
  `last_at`, `last_step`, `last_error`, `notes`: anfs's release notes).
- **The sequence** (`anfs upgrade`: the rows, then it asks, `-y` not; the timer runs the same for `--tonight`): `upgrade.started` (event,
  then callback: the layers' before hooks; one that fails stops the upgrade before anything
  changed), brew (anfs's formulas, where anfs is Homebrew's, the old kegs kept with
  `HOMEBREW_NO_INSTALL_CLEANUP`, then the source core moved to the new tag when it follows one;
  skipped from a checkout, as ppm does), `anfs source pull`, `ppm upgrade`, a health check
  (anfs, ppm and stm run; anfs not older), then the outcome (event, then the callback of the same
  name): `upgrade.completed`, `upgrade.failed` or `upgrade.rolled-back`.
- **The way back** on a failure: each source that moved goes back to the commit it was at (its
  ref set back, or `git reset --keep` when it is clean: every commit it had is still in it; one
  with changes of its own is kept, its command said), then each package whose version changed is
  installed again (`ppm install -r`). Homebrew has no way back: an upgraded formula stays, and the
  source core with it at its tag. What went back and what stayed is said, recorded
  (`$ANFS_STATE_HOME/upgrade/last.json`, with `way_back`) and `upgrade.rolled-back`'s data;
  what stayed is the `next:` lines.
- **A busy host** (the person, 2026-12-29, Q5): the drain is the before hooks' (agm's wait for
  its runs) and the updater's (`anfs service down --all --save`: a package's save that refuses).
  Still busy after it, the upgrade stops with nothing changed and says what was busy (the hooks
  by name, or the services' drain): no "install anyway". At the window it is put off to the next
  night instead, counted in `scheduled`'s fourth field (`put_off` in `anfs updates show` and in
  `upgrade -n --json`'s result: the ui says why after three), `last.json`'s status `put-off`.
- **Telling the person** (`anfs notification send`, through `_anfs_up_notify`): with `notify:
  true`, a new set ready (its version and `anfs upgrade`, or when it installs with `install:
  tonight`), an upgrade done, a put-off; a failed or rolled-back upgrade always, notify off too,
  each with the run's log (the updater's `runs/<id>.log`, or `anfs logs anfs`).
- **Core names nothing above it**: the hooks are callbacks (`anfs_callback_invoke anfs <callback>
  <run id>`; `_ANFS_CALLBACK_FAILED` counts the handlers that failed, `_ANFS_CALLBACK_FAILED_NAMES`
  names them). The anfs layer's are
  anfs/agm's (its install.sh registers `agm __upgrade`, lib/anfs/tools/agm/upgrade.sh): before, `agm dispatch pause`
  unless dispatch is paused already, then a wait for the runs working to end
  (`ANFS_AGM_DRAIN_TIMEOUT`, default 30 minutes; still working: it fails, so nothing changes); after,
  anfsd restarted when its binary changed and nothing restarted it, and `agm dispatch resume` only when
  the before hook made the pause (a pause the person made stays: this Mac's, since 2026-12-16).
- **The timer** is the package anfs/updates (layer core): a launchd agent with `StartInterval`
  or a oneshot systemd user service and its `.timer` (service.sh's timers: `anfs_timer_write`,
  `_load`, `_remove`, `_state`; the spec `_ANFS_UPGRADE_TIMER`), every 15 minutes running `anfs
  __upgrade_tick`: an upgrade scheduled for the window runs when it has come (one missed, the
  host asleep, moves to the next night); else the check when `updates.check` is due (the
  download, a new set scheduled with `install: tonight`, and the person told of a new set). In the
  system stack, so a fresh host has it. Its remove takes the timer away and drops a
  scheduled upgrade; `--tonight` is refused without it (69, `next: ppm install anfs/updates`).
- **The updater** is the package anfs/updater (layer core, anfs-zv09d): `anfs upgrade` and
  the window's tick run the check and the before hooks, then hand the rest to it
  (`_anfs_up_handover`): a plan of `anfs __upgrade_step brew|sources|packages|health` ([apply]),
  `rollback` and `after`, the run's state between the steps in `run.env` (declare -p of
  `_ANFS_UP_STATE`). Its runner is the paths register's `lib.updater`,
  `~/.local/lib/anfs/updater/anfs-updater` (`ANFS_UPDATER_BIN`, a test's stub only; the package's
  `anfs-updater`, copied, never linked; `~/.local/bin/anfs-updater` links to it, anfs-3zpg1): one
  bash file for 3.2 and 5 that sources nothing of anfs, in a place no source holds and `anfs
  migrate` never moves (migrate.sh's `ANFS_MIGRATE_NEVER`; `anfs path update` refuses it), so no
  step changes the program running them. In every install: the system stack names it, with
  `anfs/linger` for its units on Linux. It brings every service down first (`anfs
  service down --all --save`: the packages' save hooks, agm's sessions and dispatch), runs the
  steps, brings back what ran (`anfs service up --saved`), the way back with the services down on
  a failure, and the plan's [after] (the outcome's event and callbacks) with them up again. A
  reboot mid-run is put back at its service's next start (the way back, then up). Its service is
  its own (a launchd agent `io.anfs-updater`, systemd `anfs-updater.service` and `.path`), never
  service.sh's, so `anfs service down --all` never stops it. Without it `anfs upgrade` and `--tonight`
  are refused (69, `next: ppm install anfs/updater`); a run with it refuses a second (75) and the
  tick waits. `anfs upgrade` follows its log (`anfs-updater follow`); under `--json` it gives the run's
  id.
- **State**, `$ANFS_STATE_HOME/upgrade/`: `checked`, `ready.tsv`, `available` (the set last
  said), `installs` (the set `install: tonight` last scheduled), `scheduled` (at, until, by,
  put off), `before.tsv` (the run's snapshot), `last.json`, `lock`
  (one upgrade at a time; a tick during one does nothing), `run.env` and `plan` while the updater
  has a run.
- **A locale in every unit** (anfs-8ypbp): Homebrew's bash 5.3 on macOS segfaults, now and then,
  in a subshell whose function unwinds a `local LC_ALL=C` with no locale set (an empty
  `$(anfs_version_cmp ...)`). service.sh writes `LANG` into every unit's environment
  (`anfs_service_lang`: the host's, else `en_US.UTF-8` on macOS, `C.UTF-8` on Linux), the
  updater's own units too, and the tests' setup_suite exports it (a helper's `env -i` passes
  `LANG="$LANG"`); upgrade.sh sets none of its own.
- Tests: `packages/core/tests/upgrade.bats` (the command, the steps through the real runner),
  `packages/updates/tests/updates.bats` (the timer), `packages/updater/tests/updater.bats` (the
  updater's install, and the runner's self-test), `packages/agm/tests/upgrade.bats` (the hooks).

## Git hooks

core ships a thin git hook runner, the installed anfs's `lib/anfs/git-hooks/` (`run`, and `pre-commit`,
`commit-msg`, `pre-push` links to it), at one fixed place, `~/.local/lib/anfs-git-hooks` (paths.sh's
`_ANFS_GIT_HOOKS`: anfs/core's `links:` entry to it, which ppm makes and a move of core makes again);
a repo uses it through its own `core.hooksPath`, which names that fixed place, never the global
one: `anfs source pull` sets it on every source that has none (anfs-fzo46: a source runs the
hooks from its clone or link on), and a repo that is no source sets it itself (`git config
core.hooksPath ~/.local/lib/anfs-git-hooks`). The runner runs the
repo's own `.git/hooks/<hook>` first, then each installed tool's checks, `<tool> git check <hook>
<args>` (the git group, "A tool's records in git"): at pre-commit every tool whose kinds' files
the index changes (lib/anfs/git.sh's `anfs_git_validators`, from the kinds register, one awk over
the staged paths, so a commit of no kind's records runs no tool), and at any hook the packages
whose package.yml lists it in `meta: {git: {checks: [...]}}` (`anfs_git_checkers`, a cache rebuilt
when an installed manifest changes; `_ANFS_GIT_CHECKERS` in tests names them all, the validators
too): 1 refuses, any other failure lets the commit go. Then every package's piece,
`~/.local/lib/anfs.d/<package>/hooks/<hook>` (`_ANFS_HOOKS_PIECES` in tests), but a package's whose
package.yml lists that hook, all of them, exiting with the first failure; `git config
anfs.hook.<package> off` skips one's check and piece. The runner names no tool; each check and
piece decides whether it applies, so a repo none applies to is untouched.

A check is a verdict in the validate group's rows (anfs-g2buy, "Is it right"): the rows not ok,
aligned, on stderr with the counts and `next:` (nothing when all are ok); a `fail` refuses, a
`warn` lets git go on.

- **pre-commit is core's** (`lib/anfs/validate.sh`'s `anfs_validate_hook`, no tool code): `<tool>
  git check pre-commit` runs each kind the tool keeps as `validate <noun> --staged` does, in its
  own process, on the records the index changes (a resource whose manifest is deleted alone too:
  `ppm validate` fails it, "no package.yml"; one removed whole is not looked at). ppm's
  are its packages' manifests (`ppm validate`: a YAML map, categories a list,
  description one line); dsm's its items' and units' own rules (`dsm item|unit validate`: front
  matter, type, id, title, kind, state, objective, fields) with the store's, refs and git (`dsm
  validate`, which was `dsm lint`). A tool's rules are its `cli_validate_<noun>`;
  pre-commit's budget is a second, so they stay static.
- `dsm git check commit-msg`: in a repo a document store counts (its source or one of its repos, a
  worktree included), a message whose `Dsm-Item:` is in a paragraph above the last is refused
  (`trailer.block`: git reads only the last, `git commit --trailer`), one with none gets a warning
  (`trailer.none`); merges and fixups are skipped. dsm has no piece.
- anfs/core's pre-commit piece keeps only what no tool owns, a repository's rules rather than a
  kind's records, and says so: a shell snippet is in a band,
  where the repo has a `.layering-allow`, its layering check (`tests/layering.sh`;
  `anfs.layering warn|off`, `anfs.layeringCheck`), and where it has an `.ownership-allow`, the
  ownership ratchet (`tests/ownership.sh --cached` on the staged files; `anfs.ownership
  warn|off`, `anfs.ownershipCheck`), and where it has a `.calls-allow`, the calls ratchet
  (`tests/calls.sh`; `anfs.calls warn|off`, `anfs.callsCheck`). Each checker is the repo's own
  `tests/<script>`, else the one in the core checkout the hook's library is in, else the kernel
  source's. `anfs source validate [dir...]` runs the same checkers, found the same way, on a
  checkout's work tree, a row a hit (its file and line).
- No pre-push piece: versions are bumped at a release only (vrm freeze, anfs-0iq1y), so a push
  is a plain `git push`.

A `core.hooksPath` naming core's checkout went stale when core moved (sources/core to
sources/anfs/kernel, anfs-mku3m): git then runs no hook at all, and says nothing. So it names the
fixed place, never a checkout (lib/anfs/repo.sh's `anfs_repo_hooks_runner`: the fixed place when
its link leads to a runner, else the installed library's own). `anfs source list` warns of a
source whose hooks path is not there (its `hooks` key: none, ok, missing), `anfs source show`
names it (Git hooks), and `anfs source pull` wires one with none (`anfs_repo_hooks_wire`) and
moves one naming core's runner elsewhere (missing, or a checkout's) to the fixed place
(`anfs_repo_hooks_repair`); a path of the repo's own is said
when missing, never changed. Worktrees share the config, so one move covers a source's jobs.
`agm job` wires a job's worktree only by moving a source on core's runner elsewhere to the
runner. `anfs installation validate [source|dir...]` says it of each source (or checkout): `hooks`
ok (the runner there), fail with none or one not there (fix: `anfs source pull <source>`, or the
directory's `git config core.hooksPath <runner>`), warn for a path of its own with no `run`.
`vrm gate` takes its parts' rows from it (`anfs installation validate --json <dir>...`): none or
one not there fails the release, naming the fix.

## wsm: spaces

A **space** is any directory of a source's `spaces/` that holds a `space.yml`, at any depth. `wsm
help` documents the commands.

- **Ids are paths.** A space's id is its source and its path below `spaces/`: `spaces/space.yml`
  is the space `lgat` (the source's root space), `spaces/tech/web/space.yml` is `lgat/tech/web`.
  A directory without a `space.yml` is only a directory (`spaces/a/b/c/space.yml` alone makes one
  space, `lgat/a/b/c`); hidden directories are content like any other, and a `space.yml` in one
  makes it a space. There are no levels and no other constraint on how `spaces/` is organized.
- **A file belongs to the nearest enclosing space**: the closest directory above it with a
  `space.yml`. A child space's files are its own, not its parent's. A file under no space is not
  linked, and is warned about once per run (`not in any space, not linked: <source>/<path> (and N
  more)`).
- **Specs are ids or prefixes.** `lgat/tech` is that space only; `lgat/` or `lgat/tech/` (a
  trailing `/`) is every space at or under it. The first segment is the organisation when it
  names one with `spaces/` (an organisation wins over another's top-level directory of the same
  name); otherwise the spec is a path, from the highest-priority organisation that has it. An
  organisation's default source serves `<org>/<path>`; any other source mounts at its label
  (`anfs/kernel/...`).
  Installing a space installs only it (a space has no dependencies since units/machines/08),
  never the spaces above it. A spec that names
  nothing fails before anything is touched.
- **`space.yml`**: `repositories: [{url, path?}]`, cloned into the space's directory (a path left out is git's name for it). A
  repository's id is `<space id>/<path>`; a path that leaves the space, lies inside a child space or
  holds one is `invalid` (warned, counted as failed), so the longest prefix of an id that is a
  space is its space (`_repo_split`). Cloned with `anfs_repo_clone` (`lib/anfs/repo.sh`; a failed
  clone leaves nothing). Install never pulls (wsm never calls
  `anfs_repo_update`: what is checked out is the user's), and never deletes a clone.
- **What units/machines/08 dropped** (no space used them; wsm 0.17): `depends:`, `files:`, a
  repository's `ref:`, and every `links:` entry but `{src, dest?}` (`docs/`, `{path, platforms}`).
  Each is an error row of wsm's yq (`WSM_MF_EXTRA`, beside lib/anfs/manifest.sh's read), so a
  space.yml that has one is `invalid` (NOTE its first error) and `wsm install` fails it, every
  error said, each naming what to do instead. wsm no longer uses `anfs_resolve` (`_space_deps` is
  gone), nor lib/anfs/files.sh's copies.
- **`space.yml`'s schema** (anfs-18cb): `packages/wsm/home/.local/share/anfs/tools/wsm/space.schema.yml`,
  JSON Schema (draft 2020-12) in YAML, declares the top (`id`, `repositories`, `sections`) and
  wsm's block (`wsm:`) once: `title` (label), `description` (help), `default`, `enum`,
  `examples`, constraints; the source the terminal's and the ui's forms will render from (one
  declaration, two renderings: anfs-5993, anfs-2ywq). Every other block's schema is its package's
  (`section.schema.yml`, the space-sections contract below): wsm composes the installed packages'
  into it at `properties.<package>` (anfs-98gdy). wsm reads them with yq and bash only
  (`_schema_load`, `_schema_check`): `type`, `enum`, `pattern` (ERE-compatible), `minLength`,
  `properties`, `additionalProperties: false`, `required`, `items`, type-discriminated `oneOf`;
  the rest is for forms and editors. `x-wsm-check: manifest|anfs|id` marks a key wsm's own reader
  checks, in its own words, so the schema never says it twice; `x-wsm-check: sections` the
  `sections:` map (checked by each block's contributor at `wsm create`); `deprecated` the keys that
  went and the old shape's (an error naming the key's block, `next: wsm migrate <space>`);
  `x-wsm-blocks` the blocks' order. `_WSM_SCHEMA` points at another schema (tests).
  **`wsm validate [SPEC]`** (no SPEC: the space at `.`): `SPACE LEVEL FIELD MESSAGE` (`:description`
  in `--json`), `ok` or one row per finding: the schema's (`<field>: is a map: it takes a list
  (<the description's first sentence>)`, `is required`, `has no key k (it takes ...)`), each
  block against its package's schema (a block whose package is not installed here: a warning,
  kept), the manifest's `MF_ERR` (and `MF_INVALID` as warnings), `_repo_invalid`'s, `invalid id`,
  and the coordinator's and `wsm.anfs` warnings, each with the words wsm ls and install use. A key
  the schema does not know is a warning (kept: the file in git is the source). Exit 1 on an
  error. `wsm ls` and `install` do not read the schema: what they refuse is unchanged.
- **A space.yml's shape is by package** (anfs-98gdy, superseding anfs-pvkbg's by resource): the
  space's own keys at the top, wsm's (`id`, `repositories`: `url`, `name`, `path`, `source`;
  `sections`), then one block per package that reads a part, keyed by the package's name (not
  the command's), each under its package's one-line comment (`# psm: <its schema's title>`), in
  one order (`x-wsm-blocks`: wsm, psm, dsm, pcm, pmm, agm, anfsd, telemetry, hrm; then
  any other, as written; `wsm validate` never enforces it): `wsm.{on_enter,anfs}`;
  `psm.{skills,inherit}`; `dsm.{stores,notices}` (`stores`: `docs:`, `register:`, by name);
  `pcm.containers`; `pmm.machines`; `agm.coordinator` (`{harness, wake, window, arm}` and what
  its runs get), `agm.hooks` (the lifecycle hooks; the guard is `before-edit`'s),
  `agm.mcp`; `anfsd.{approvals,access,routes,post_merge,dispatcher}`; `rsm.reports`;
  `cxm.context`; `hrm.people`. A block's keys are its package's own words, read by it alone,
  which names a repository by its `name` (`wsm repo ls --json`'s: the entry's `name:`, default
  the URL's last part). `parent` is never written (the tree says it). **The old shape is
  invalid**: a top-level `skills`, `stores`, `notices`, `containers`, `machines`, `agents`,
  `mcp`, `coordinator`, `anfs`, `approvals`, `access`, `rules`, `post_merge`, `dispatcher`,
  `reports`, `context`, `people`, `dispatch`, `notify`, `guard`, `policy`, `links`, a
  repository's `role:` and `wsm.inherit_skills` are each a schema error naming the key's new
  place, `next: wsm migrate <space>`; no tool reads them. **`wsm migrate [SPEC] [-n]`**
  rewrites a file (`_mg_file`, then `_mg_blocks`): one YAML document (anfs-jj5e3); the older
  shape first (`role: docs`/`register` to `dsm.stores` by name, `role: reference` dropped and
  said; `policy:` to `notices`/`approvals`, its guard dropped and said; `stores.also`,
  `guard.also`, `policy.governs` and `links:` to `source:` repositories entries, anfs-mtsyn;
  `dispatch:` to `rules:`, `as:` to `wake:`); then the block step, written as text so the
  person's comments move with their keys (a commented-out key too), each block under its
  package's comment, its keys in its schema's order: `skills` to `psm.skills`
  (`wsm.inherit_skills` to `psm.inherit`), `stores`/`notices` to dsm's, `containers` to pcm's,
  `machines` to pmm's, `coordinator` to `agm.coordinator` (`claude|none` as `{harness:
  X}`), `agents`' `coordinator` to `agm.coordinator` and its `hooks` to `agm.hooks` (its other
  entries, roles, dropped and said: anfs-5biq8; `agm.agents` likewise), `mcp` to `agm.mcp`, `anfs` to
  `wsm.anfs`, anfsd's five to `anfsd`, `reports`/`context`/`people` to rsm's, cxm's, hrm's,
  checked against the same move done by yq on the data (when they differ the file is left as it
  was, and said); a space with no id gets one (as `wsm id create`); a source's skill no source
  has (`anfs/chorus`) is dropped from `psm.skills`, and said (anfs-98gdy Q11). `-n` prints each
  file's diff, `--commit` commits them; a file in the new shape is left as it is. `wsm role
  ls|show` and `wsm repo ls`'s `role` are gone. `wsm ls --json`'s `file` is each space's
  space.yml; what other tools take of it is `sections` beside it (every block but wsm's, as
  written, documents merged: `{psm: {...}, dsm: {stores, notices}, agm: {coordinator, hooks, mcp},
  anfsd: {approvals, access, rules, post_merge, dispatcher}, pcm, pmm, rsm, cxm, hrm, <any
  other>}`, a block absent when the file has none, `{}` none), with `parent` and `stamp` (its
  blob hash), so no tool reads a space.yml itself: a tool reads `.sections.<its package>`
  (anfs-860hm: agm's guard, hooks and coordinator read `sections.agm`, anfsd the coordinator's keys there, dsm
  `sections.dsm`). A repository's id is `.anfs/id` on its default branch
  (lib/anfs/repo.sh: `anfs_repo_id <dir>` 0 id / 1 none / 2 invalid, `anfs_repo_id_file`,
  `anfs_repo_id_new`, `anfs_repo_id_write`, never changing one); `wsm repo show [SPEC] [--new]`
  (`REPOSITORY STATUS ID`: `ok`, `no id`, `uncommitted`, `invalid id`, `duplicate id`, `not
  cloned`). A space.yml is one YAML document: `anfs_space_id_write` puts the id after a leading
  `---`; `wsm validate` warns about two.
- **`space.yml`'s `pcm.containers` and `pmm.machines`**: references, as a stack's lists (a name
  or `<org>/<name>`), pcm's and pmm's blocks (each package's `section.schema.yml`: another form is
  `wsm validate`'s error). wsm neither checks nor starts them: `pcm up`/`pmm up` do
  (units/machines/08, decision 4); `wsm ls --json` gives them only as `sections.pcm` and
  `sections.pmm`.
- **`space.yml`'s `links:` is gone** (anfs-mtsyn, wsm 0.51): a source in the space is a
  `repositories` entry with `source:` (its clone stays where anfs keeps it; install links it at
  the entry's `path`, `wsm show --json`'s `links: [{dest, src, status}]`). A `links:` is a schema
  error naming that; `wsm migrate` rewrites it (a link that is no source's is left, and said).
  - A refused manifest (every refusal of a package's, plus wsm's own above) makes the space
    `invalid` in `wsm ls` (its first error the NOTE) and `wsm install` fails it with every error,
    nothing linked.
- **`space.yml`'s `psm.skills`** (`[<address> | {repo, skills?}]`, psm's block; anfs-98gdy):
  agent skills in the space's directory, installed by wsm. A string is psm's address ("psm: skills"): a source's skill is **linked** at
  `<dir>/.agents/skills/<name>` and in each installed harness's project folder
  (`meta.skills.project`: `.claude/skills`), relative, live, never through npx; when the space's
  directory is inside a git repository the links are listed in its `.git/info/exclude` (they
  point at an absolute place on this machine; no tracked file changes), and `remove`/`skill rm`
  take the links and the lines (a dangling link into a source's `skills/` too). An npx copy of
  the same name that the space's `skills-lock.json` names gives way (removed with `-a`); anything
  else in the way fails the space's skills and stays. Any other address, and a `{repo, skills?}`
  map, goes to the skills CLI (`lib/anfs/skill.sh` with the space's directory as the scope,
  `skills` without `-g`): `owner/repo:<skill>` is one skill, `owner/repo` all. A map's `repo` is what the CLI takes (`owner/repo`, a URL, a path); a relative
  path is from the `space.yml`'s directory in the source, resolved with `cd -P`. `skills` left out
  is every skill: a path's by name (each gets a real status), a remote's as `*`. The agents are the
  detected ones (ppm packages with `meta.agent`). **Only the declaring space**: a child space's
  directory is never a scope for its parent's skills (Claude Code itself loads `.claude/skills`
  from parent directories up to the repository root: `packages/psm/AGENTS.md`).
  - Install ends with them (after files, clones, `source:` links): a path's skills are copied again every
    run (they are the space's own, edits arrive that way), a remote's when missing for an agent.
    No agent yet is `waiting`; no skills CLI is one warning. Neither fails. A space with no
    `psm.skills` never runs it.
  - `wsm skill install [SPEC] [-n]` is that half alone; `wsm skill ls [SPEC]` (`SKILL STATUS
    REPO`) runs one `skills list` per installed space that declares any; `wsm skill rm SPEC...`
    takes a space's declared skills from it, or one (`<space id>/<name>`), asking first.
  - `remove` and `implode` take a space's skills first. **Never an unscoped `skills remove` in a
    space**: in a project it sweeps every agent's directory, `skills/<name>` and
    `data/skills/<name>` included (a space's own files, or the user's). wsm removes with `-a` for
    the agents the skill is on, then deletes what the CLI keeps for universal agents: the copy in
    `.agents/skills/<name>` and its `skills-lock.json` entry. A skill the space does not declare (a
    `npx skills add` by hand, a `*` repo's that the lock does not trace to it) is never removed.
  - What the CLI writes is wsm's to step around: `wsm file adopt` skips (refuses when named)
    `skills-lock.json` and the files of the skills that lock names under `.agents/skills/<name>/`
    and `<.agent dir>[/<sub>]/skills/<name>/`, read with yq, no npx. Then `remove` deletes a
    `skills-lock.json` whose `skills` is empty and the empty skill directories (`rmdir` only).
  - Agents come and go: `wsm_ppm_changed` (wsm's `install.sh`, registered with ppm like psm's) runs
    `wsm skill install` when a package in an install run declares `meta.agent`, and on a remove
    unlinks each removed id no installed package still declares from every installed space's
    declared skills (`wsm __agents_rm <id>...`, plumbing). wsm's own: it needs neither psm nor psm
    it.
  - `wsm list` never runs the CLI: skills are not in its STATUS.
  - Every links:/skills: function acts only in a space's directory that is set, below the root and
    a real directory (`_home_ok`), and `anfs_skill_cli` refuses a scope that is not an existing
    absolute directory (`cd ""` would leave the CLI in the cwd).
- **`wsm install [SPEC...] [-n] [-f] [-y]` links, as ppm does** (`lib/anfs/link.sh`): each space's
  files into `<spaces home>/<source>/<path>/`, one absolute link per file (a directory link one
  link; `_ANFS_LINK_ABSOLUTE`, a relative one rewritten), so a space moved to another depth keeps
  its links, directories stay real and a clone never lands in the source. Every file is linked but `.DS_Store`, `README.*`
  and `.gitignore` included. Then its leftovers go, then its repositories are cloned. Several specs
  in one run (`anfs source install a b` passes every source to one `wsm install`); a prefix asks.
  With no SPEC, the space at `.`, which must hold a `space.yml`.
  - Anything in the way (the plan's `other` and `conflict`) fails the space before anything is
    linked, every file named. A link into the source's `spaces/` (moved, renamed, absolute,
    dangling) is the plan's `replace`. **`-f` moves what is in the way aside**, as ppm does: to
    `$ANFS_WSM_STATE_HOME/backup/<source>/<path>` (`.1`, `.2` when taken). Nothing restores it, not
    `remove` (there is no record). An obstacle on the way (a file where a directory goes) is never
    moved.
- **Each organisation's spaces are its own** (anfs-384f5): `organizations/<org>/spaces/` under the
  paths register's `data.organizations` root (`$XDG_DATA_HOME/anfs/organizations`), the root
  space's directory, its child spaces below: the space `<org>/<rest>` is
  `organizations/<org>/spaces/<rest>` (paths.sh's `anfs_space_dir`, `anfs_space_path` the other way,
  `anfs_spaces_dirs` each organisation's; `anfs path show space <org>/<rest>`; the claude hook's
  gate the same paths without a fork; anfs-46eb9, anfs-72pd1). There is no DIR argument. A root
  inside a source checkout is refused.
- **Nothing in home outside XDG** (anfs-46eb9): the spaces and the jobs are each organisation's,
  `$XDG_DATA_HOME/anfs/organizations/<org>/{spaces,jobs}`, beside the sources, the paths register's
  (no `WSM_SPACES_HOME`, no `ANFS_JOBS_HOME`): no old place is read (`anfs migrate` moved them
  once) and wsm moves neither
  (anfs-72pd1; elsewhere is the person's own link at that path; no command says where they
  are, the path is the standard: `wsm ls`/`wsm show --json` give each space's `dir`; wsm's
  README, "The homes"). A path another program reads only
  from its own place (`~/.ssh`, a shell's rc files, a harness's folder, `~/Library/LaunchAgents`)
  is that program's: only the package that needs it writes it, its plan says so, its remove takes
  it out.
- **Nothing is recorded.** The sources' `spaces/` say what exists (one `find` per source per run,
  `_spaces_load`); the links say what is installed. `$ANFS_WSM_STATE_HOME` holds only `backup/`.
  - A space is **installed** when `<root>/<source>/<path>/space.yml` is a link to its
    `space.yml`. Each file's state is `anfs_link_check`'s: `ok`, `missing`, `wrong`, `in the way`,
    one check (one `readlink` for every link) per source.
  - A **leftover** is a dangling link into the source's `spaces/` that no file of the source owns.
    The walk (`_leftovers_scan`) lists only the directories of `<root>/<source>/` that mirror a
    directory of the source's `spaces/` (bash globs, no `find`), and for an entry that is a real
    directory and no mirror, only `<entry>/space.yml`: the one level that notices a vanished space.
    So a clone of any size costs one directory entry. **The limit is kept on purpose**: a space
    that vanished two or more levels below the nearest mirrored directory, and the links under a
    directory the source no longer has, are not seen. A leftover counts against the nearest
    installed space above it; a dangling `space.yml` where the source has no space is a `not in the
    source` row.
  - The old `~/.local/state/anfs/tools/wsm/installed/` trackers are neither read nor deleted.
- **`wsm ls [SPEC]`**: `SPACE STATE HARNESS LEASE NEXT` (the person's, 2026-12-24; the directory,
  always `<spaces home>/<space>`, is `--json`'s `dir` and `wsm show`'s). STATE has one meaning
  each: `ok`; `not installed`; `incomplete` (something space.yml declares is missing or wrong on
  disk: a file's link, a clone, a source's link, a skill's link, a leftover, a path in
  the way, no id); `stale` (installed from an older space.yml: what install records elsewhere,
  the coordinator's policy and `wsm.anfs` beside the lease, differs; `_coord_state` outdated);
  `invalid` (space.yml does not validate: `_ls_invalid`, the manifest, the id, a repository that
  cannot be, the schema's errors in one yq); `not in the source`. Incomplete wins over stale, NEXT
  naming both. NEXT is the command that fixes the row, its reason in parentheses (`wsm install
  rws (1 repo missing); wsm id create rws (no id)`), `-` when fine. HARNESS is the kind of the
  `coordinator` lease's holder, LEASE its state off its file as `lease holder` reads it (`live,
  2m ago` its last renewal, `expired 3h ago` when it lapsed, `dead`, `-` never held or free).
  STATUS (`ok`, `partial`, `invalid`, `not in the source`) and NOTE stay in `--json` as they
  were, for their readers. With no SPEC (`ANFS_SCOPE=directory`, no `--space`) the active
  space and below (the current directory's), as `ls`: in a space it and the spaces below it, in a directory between
  spaces those under it, in an organisation's root space the organisation, in a space's own
  directory with none below (a clone) that space, outside every organisation all; a SPEC that
  is a directory (`.`, `..`, `../x`, `/...`, `~...`) the same way, resolved logically from
  `$PWD`, whatever ANFS_SCOPE says (`_active_space`, `_ls_dir`); the line on stderr says which.
  `wsm ls <id> --json` adds `files: [{file, status}]` (the check's states
  plus `leftover`, relative to the space) and `links: [{dest, src, status}]` (its `source:`
  entries'); its containers and machines are `sections.pcm`, `sections.pmm`. The listed spaces'
  `repositories:` and schema are read with one yq each per run. `wsm status` is gone; drift across the machine is `anfs status` (linker plan 03).
- **wsm acts only on what it derives from the source**: the spaces' files (links), their
  leftovers, the repository paths, the `source:` entries' links, the skill directories and lock the skills CLI writes for declared
  skills, and `space.yml`. The user's files, their links and other tools' (ovm's links into
  vaults) are never listed, changed or removed.
- **A space's id** (`id:` in `space.yml`, "Events" below): `wsm create` writes one, `wsm show`
  says it (`id`; `wsm ls`'s `id` column, its NOTE `no id`, `invalid id`, `duplicate id`), `wsm id create SPEC`
  writes one into each space that has none and never changes one (`SPACE STATUS ID`; `commit it
  in <source>`; an installed space given one gets its `coordinator.policy` recorded at once, by
  install's helper: `<space>: coordinator: claude hooks`), before the first line that is not a comment. `wsm ls` says `no id`, `invalid id`
  or `duplicate id (also <space>)` in NOTE, after the counts, and leaves STATUS alone. `wsm event
  ls [SPEC...]` is the event log of the space around `.` or of the spaces SPEC names.
- **`space.yml`'s `anfsd:` block** (`anfsd.{approvals,access,routes,post_merge,dispatcher}`;
  anfsd's `section.schema.yml`, a block with no command: anfs-98gdy) is anfsd's ("Dispatch"
  below): who answers each step that lands a run's work (`approvals: {merge, install, push}:
  person|auto`; in force only once the person accepts it at a terminal: no agent changes its own
  space's approvals), what the space's dispatched agents may reach beyond their job (`access`),
  which events you are told of (`routes`, each `- {on: TYPE, notify: person}`, none by default;
  "Notifications" under "The bus"; `dispatch:` and `notify:` are refused, and a route that wakes the
  coordinator is agm's, `agm.routes`: anfs-gptfs Q25 with Q33 b), which source's suite
  anfsd runs on its main after main moves (`post_merge: {core: [packages/core/tests/all, ...]}`;
  "Dispatch"), and whether anfsd dispatches the space at all (`dispatcher: anfsd`, the default, or
  `none`, for a space another tool dispatches). What a run of the coordinator gets is
  `agm.coordinator`'s (model, budget_usd, tools, concurrency, queue), which anfsd reads, with
  `agm.routes`, from agm's projection on the bus (`routes.<host>.<space id>` in agm's bucket, `agm
  route apply`; a block is read only by its package: anfs-1e99h Q5, Q13; a space without it
  dispatches nothing). anfsd calls no wsm: the installed spaces, their blocks (its own among them)
  and the policies merged down them are wsm's projection (`spaces.<host>`, the list, and
  `space.<host>.<space id>` in wsm's bucket, `wsm projection apply`, Q6; without the list no space
  loads). wsm links the file (and a
  rule's `prompt_file:`, as any file) and neither reads nor checks the block but against
  anfsd's schema (`wsm validate`): `agm route list` does, through anfsd.
- **`space.yml`'s `agm.coordinator`** (agents/06b, 06b2; anfs-98gdy Q8: the key and its
  schema agm's; `agm.agents` before anfs-5biq8) is `{harness: claude|none, wake: [TYPE...],
  window: 5s, arm: hooks|task}` and, for its headless runs, `model`, `concurrency`, `queue`,
  `budget_usd`, `tools`, `disallowed_tools`; absent `{harness: claude}` (every installed space has a
  coordinator); `harness: none` is none. wsm still reads it for the policy it records, in its own
  pass, until its resolution moves to agm (anfs-6g8un). An unknown
  key or value is warned about and read as `none` (the runs' keys anfsd reads, `model`,
  `budget_usd`..., are passed over; anfsd accepts and ignores `wake`, `window` and `arm`). `wake` and `window` are what `agm __listen` wakes the space's
  coordinator on and how long it gathers (else `ANFS_LEASE_WAKE` and 5 s); `arm` is how the
  listener is started (`task`: the model runs it). **The policy is read at run time**: `wsm
  install` (and `wsm id create`, for an installed space it gives an id) records it in
  `$ANFS_STATE_HOME/leases/<space id>/coordinator.policy`, beside the
  space's lease, one line (`claude hooks`, `claude task` or `none`: the harness is data), which the
  harness's adapter reads (anfs/claude's hook for Claude Code; no yq; no file: `claude hooks`); `wsm remove` deletes it; a space with no id has none (and no
  coordinator). `wsm ls` notes `coordinator outdated` (STATUS `partial`) when space.yml no longer
  says what was recorded; `--json` has `coordinator` (`ok`, `outdated`, `""` without an id).
  `wsm show` prints the policy merged (`_policy_merged`, lib/anfs/layers.sh: `coordinator: claude
  # wsm's default` when space.yml says nothing, `# space.yml` when it does; `anfs:` (`wsm.anfs`)
  the same, or `# ANFS_WSM_ANFS (wsm.local.env)`), then, apart, Recorded at install against it: the
  drift check.
- **`space.yml`'s `wsm.anfs`** (agents/06's anfs-key; the top-level `anfs:` before anfs-98gdy) is wsm's: `enabled` or `none`, whether anfs acts for coding-agent sessions in the space at all. `enabled`: the coordinator's policy (`agm.coordinator`) decides as above, the status line and the messages line are shown. `none`: nothing for an agent session there, of any harness: no claim, no listen, no takeover, no brief, no messages line, no status line (it prints nothing, as outside the spaces). Absent: the machine's default, `ANFS_WSM_ANFS` (wsm's setting, `~/.config/anfs/tools/wsm/wsm.env`: `enabled` or `none`, default `enabled`; `wsm config set ANFS_WSM_ANFS=none`). Any other value is warned about (`wsm install`, `wsm ls`) and taken as `none`. A space below another uses its own `space.yml` (the deepest space at or above the session's directory, as the adapter finds it). `wsm install` (and `wsm id create`) records an explicit value beside the coordinator's, `$ANFS_STATE_HOME/leases/<space id>/anfs.policy` (one line, `enabled` or `none`; absent: no file, and install deletes one left there), `wsm remove` deletes it, a space with no id has none (the machine's default applies). **Editing `wsm.anfs` takes effect at the next `wsm install`**, as the coordinator's does; until then `wsm ls` says `coordinator outdated` (it covers both). Every harness's adapter asks `anfs_space_enabled <space id>` (lib/anfs/lease.sh: the record, else `ANFS_WSM_ANFS` from the environment, `wsm.local.env` or `wsm.env`, read by paths.sh's `anfs_conf_value wsm ANFS_WSM_ANFS`, else `enabled`; plain reads, no fork; 0 enabled, 1 none) before anything else in every entry; no adapter has a setting of its own for it. `ANFS_AGM_COORDINATOR=off` and `ANFS_AGM_MESSAGE_HINT=off` stay one session's environment, not settings.
- **`space.yml`'s `wsm:`** (anfs-7lsa5) is wsm's settings, each a scalar (`WSM_SETTINGS` in the
  tool: its choices, wsm's default, the machine's default and override settings): a setting, the
  glossary's, inherited down the spaces and changed by any space, never held to a direction (a
  policy is `lib/anfs/policies`'). `_settings_merged <id>` merges them with lib/anfs/layers.sh, no
  yq of its own (each space's `wsm:` comes with its manifest, `_meta_load`'s `META_WSM`): wsm's
  default, the machine's default (`ANFS_WSM_ON_ENTER`), the root space, each space down, the machine's
  override (`ANFS_WSM_ON_ENTER_OVERRIDE`); a value that is no choice is warned about and left out.
  `wsm show` prints them merged (`settings`). There is one, `on_enter` (`auto`, `ask`: the default,
  `off`): what `wsm exec` does, which completes the active space (the one named, else the current directory's; then runs
  `-- CMD` in its directory with `ANFS_SPACE` its id, CMD's exit status run's) (what `wsm ls` calls
  `incomplete` or `stale`) by install's own steps for that space: the links silently, a clone or
  the coordinator's setup by `on_enter` (auto does it, ask asks at a terminal and names it without
  one), what is in the way never; `space.completed` when it did something. `wsm.anfs` (above) is
  the space's own, not inherited. A space's skills' inheritance is psm's, `psm.inherit` (anfs-49rxo,
  `wsm.inherit_skills` before anfs-98gdy; true by default): a space's skills (`_skill_rows`) are its own and,
  while it inherits, its parent's as that one has them (`_skill_chain`, up to the root space or the
  first that does not); installed in the child space's directory at its install or entering, and a
  link into a source's `skills/` no space of the chain declares any more is taken then
  (`_skill_undeclared`; `wsm ls`: `N skill links no longer declared`). The shell's `wsm cd`
  runs it once there; every harness's start hook (agm's: anfs/claude's
  `~/.local/lib/agm.d/claude/hook start`) runs it in the session's directory with no terminal and
  puts what it said first in the session's context. agm's runner (`agm hook run start`) does not:
  it is a read (its grant), and `wsm exec` writes.
- **Claude Code settings** (agents/06b2, the status line; moved to anfs/claude by agents/06's to-stack): **core does not depend on any one coding agent.** Core owns what every harness uses: leases, events, `agm __listen --hook`, the space's coordinator policy (`agm.coordinator`) and its recorded `coordinator.policy`, the summary of what waits on the person (`agm message count`). The glue for one harness is that harness's package, `stack/<harness>`: Claude Code's adapter (`~/.local/lib/wsm.d/claude/hook`: it extends wsm, whose contract it implements) and the writer of its hooks and status line into `~/.claude/settings.json` (`~/.local/lib/wsm.d/claude/settings install|remove|status`, run by anfs/claude's `install.sh`; no setting of its own: whether a space shows anything is its `wsm.anfs`, above) are anfs/claude's, described in that package's README. A second harness is a new `stack/<harness>`, with no change here. wsm writes no Claude Code settings: not the person's `~/.claude/settings.json`, not a space's `.claude/`; `wsm ls` says nothing of them (`settings status` does).
- **No spaces' directory in the shell**: `sh/20-tools/wsm.sh` exports nothing of the kind; a coding
  agent's hooks derive the organisations' spaces from `XDG_DATA_HOME` themselves (Claude Code's: anfs/claude's
  adapter, anfs-72pd1).
- **The tree mirrors the source, both ways.**
  - `wsm create [SOURCE/]PATH` creates a space in the source: a qualified id anywhere, a bare path
    below where you are (in the tree, or below a checkout's `spaces/`). It is installed when the
    nearest space around it is; a space made inside one takes the files below it, whose links are
    already right. With `ANFS_SCOPE=directory` a bare name (no `/`) is a child of the space the
    directory is in, else of its organisation (scope.sh's `anfs_scope_name`; `wsm create marketing` in
    `<spaces>/anfs` is `anfs/marketing`), said with `-v` or `-n` (`anfs_scope_note`); outside every
    organisation only an organisation's own name is taken. `show`, `path`/`cd`, `install` and
    `remove` take a bare name the same way when that child is a space (`_spec_named`), else as
    always.
  - **Its blocks** (the space-sections contract: anfs-01amm, anfs-98gdy, lib/anfs/sections.sh,
    docs/concepts/space-sections.md): every package that declares a block of space.yml
    (`package.yml` `meta: {section: {schema: section.schema.yml}}`, its block's schema; the block
    keyed by the package's name; cached from `ppm list --meta section` in
    `$ANFS_STATE_HOME/sections/declared`) and says its command has a `section` command
    (`command: true` beside `schema:`; anfs-usj6z) is called
    for its block (`<tool> section`, a read, no key argument: `{"key": "<package>", "value":
    <the block, a map, or null>}`): with `-i` each asks at the terminal, without each takes its
    default, from the `sections:` maps (by block) of machine.yml, the organisation's file and the
    ancestors' space.yml (layers.sh), else its own. A package without `command: true` (anfsd, cxm,
    hrm, pcm, pmm, rsm) declares its schema alone, and wsm create leaves its block out. wsm writes the blocks in their
    order, each under its package's one-line comment (its schema's `title`), validates against
    the composed schema and writes once; a tool's failure, a block declared by two packages of
    one name or one of wsm's own (`id`, `repositories`, `sections`, `wsm`), or a result that
    does not validate writes nothing. Silent but for `next:`; `-v` says which package wrote
    which block and from where. `wsm section list SPACE` is the read the ui's wizard calls, `wsm create
    --answers JSON` (by block: `{"dsm": {"store": "own"}}`) its write. wsm names none of the
    packages: dsm (`stores`), psm (`skills`) and agm (`coordinator` and `mcp`: wsm's `section_mcp_*`
    moved to agm) contribute; anfsd, cxm, rsm, hrm, pcm and pmm declare their schemas alone.
  - `wsm file adopt` moves files from the tree into the source and links them back, absolute
    (`anfs_link_one`), so the next install's plan keeps them. The file's space (its nearest) must be
    installed. It never takes clones, repository paths, what the source's `.gitignore` ignores, or
    a file under no space; a copy where the source has the file goes back only when named.
  - `wsm repo ls [SPEC]` is the repositories' git state (`anfs_repo_status`), `wsm repo install
    [SPEC|REPOSITORY]` clones what an installed space declares and is missing (install's clone
    half). `wsm repo push [SPEC|REPOSITORY...|--all] [-n]` is `anfs source push` over the
    repositories (the same helper, below); an argument is an exact
    repository name, else a spec resolved as `repo ls` does (`_spec_parse`/`_spec_match`), expanded
    in list order to its clones with an upstream (pushed when ahead, `up to date` when not),
    deduplicated. A bare id whose space has none but whose children do: `did you mean <id>/?`, 1.
    None named (`-a`/`--all`, or the usage error's list): the active space's (`_active_space`),
    each clone once; `--space SPACES` those spaces', `--space all` every space's. A `source:` entry is the source's clone (when
    the link is there), pushed by the same helper as `anfs source push`, said on stderr
    (`_push_sources_say`); `repo show` reads its id and never writes one (anfs-pdmzq).
    `wsm repo move REPOSITORY SPACE [-n] [-v] [-i]` (anfs-u4xd4) moves an entry from one `space.yml`
    to another as text (`_rm_entries`, `_rm_span`: the entry's lines and its own comments above it;
    yq would rewrite flow maps and blank lines), both results checked against yq's reading (`del` of
    the entry, the entry appended) before either is written; the clone in one `mv` (same device,
    else refused), a `source:` link re-made and the old one removed; then `git worktree repair` and
    the `.job.yml` origins that named the old path. Destination file first, each step undone when a
    later one fails. As `mv`: silent on success, `-v` says each step once done (`_rm_step <plan
    word> <done word>`: the plan's layout, past tense), `-n` the plan; no question but with `-i`.
    `RM_SRCS` are the sources edited (the shared `--commit` commits them). The group follows `anfs
    source` where it is cheap: no `update` (space repositories are never pulled), no `add`/`remove`
    (a repository is declared in the source's `space.yml`; `move` edits it only to move an entry).
  - `wsm path`/`cd [-s] [QUERY]`: an installed id, else the installed ids that end in `/QUERY`
    (`web`, `tech/web`; several: exit 2), else a source names `<root>/<source>`; no QUERY, the
    deepest installed space around `.`. `path`, `cd`, `new`, `add` and `repo` read only the
    `space.yml` links, never the full check. `-s` gives the directory in the source.
  - wsm commits only in `wsm move` ("Moving a resource between sources"); `wsm repo move` edits
    two `space.yml` files and commits them only with `--commit` (commit.sh).
- `remove` takes, per space: its files' links that are still `ok`, its leftovers, then
  `space.yml` last (an interrupted remove leaves it `partial`), then the directories that leaves
  empty up to `<root>/<source>`; clones, the user's files and a child space's links keep a
  directory alive. A `not in the source` space is removed by walking its directory for dangling
  links into the source (not into clones or live spaces). `implode` does that for every space,
  then deletes `$ANFS_WSM_STATE_HOME`, backups included.
- Names nest to any depth in `resolve.sh` (`_ANFS_NAME_NEST`, `_ANFS_RESOLVE_MARKER=space.yml`);
  spaces don't layer: a name is its highest-priority source's (the rule for every kind but ppm's).

## The toolkit API (anfs rpc)

`anfs rpc [--grant read|write]` is the toolkit as an API, for a program (anfs-ui) rather than a
person: JSON-RPC 2.0, one request per line on stdin, one response per line on stdout, until EOF
(anfs-73dj6). bash and yq only. Its socket (socket-activated) puts it in reach of containers
(below); the grant comes from the caller's `container.yml` (`toolkit: read|write`, pcm above).

| Request (`{"jsonrpc":"2.0","id":1,"method":...,"params":{...}}`) | Result |
| --- | --- |
| `ppm.package.list` `{}` | the `--json` output, parsed; a text result is a JSON string |
| `ppm.package.install` `{"package":"x","yes":true}` | an action: `[<each line of its --json>]` (its JSON Lines, "Messages"; `[]`: it printed nothing), or a string when it printed text |
| any method with `"streaming":true` (a streaming call) | `{"jsonrpc":"2.0","method":"call.output","params":{"id":1,"stream":"stdout","out":"<line>"}}` per line of stdout and stderr, `stream` the one it came on, each stream's lines in order (an action's JSON line on stdout: `"data":<the object>`; stderr's are text only), then the result `{"exit":0}` |
| `rpc.discover` `{}`, or `{"method":"pcm.*"}` | the OpenRPC 1.3.2 document: the built-in methods and every reachable tool's, each with its grant, its tool, package and source, and its result schema; `x-anfs-tools`, each tool's summary; `info.version`, the API's version; `info.x-anfs-timeout`, the default limit. `method` (a name, a glob with `*`, or a list of them) keeps only the methods it matches and their tools, and asks only the tools a name's first word can be for their schema; anything else is `-32602` |
| `anfs.version.show` | `{"version":"0.51.0","anfs":"0.51.0","release":"0.51.0","tools":{"ppm":"0.51.0",...}}`: `version` is the API's (as `info.version`), then the installed tools |
| `anfs.call.create` `{"calls":[{"method":"pcm.container.down","params":{..}}, ...],"name":"ui-restart","yes":true}` | `{"name":"ui-restart"}` at once; the calls go on outside the request (below). A call is a method and its params |
| `anfs.call.show` `{"name":"ui-restart"}` | `{"name":"ui-restart","status":"running"}`, or `"ok"`/`"failed"` with `"exit"`, `"ended"` (epoch seconds), and a failure's `"command"` and `"error"` |

- **Methods are the tools' commands** (lib/anfs/methods.sh): `<tool>.<the command's words>`
  (`ppm.package.list`, `pmm.image.list`, `anfs.agent.list`), from each tool's `__schema`, which cli.sh
  builds from its `cli_cmd` declarations. Params are by name: an option's long name (`-` is `_`;
  a short letter when it has none), a flag a boolean, a value option a string or number (an
  array too when it repeats: `--opt "--link REF..."`, `"x-anfs-repeat": true`; an array for a
  one-value option is `-32602`); an argument by its word (`<item>` is `item`; a name an option has too gets `_arg`);
  a `--table`'s keys as filters, with `sort` and `columns`; `passthrough` (an array) for a
  passthrough command; `yes` on every method; `streaming` and `rpc_timeout` are the API's (no
  command may declare an option or argument whose param would be either: cli.sh refuses it at
  load). `__argv` maps params to the
  argv (options as `--long=value`, then `--` when a value starts with `-`, then the arguments in
  order; a passthrough's `--` goes before its first word that starts with `-`, unless that is the
  first positional: `pcm.container.exec {"container":"x","passthrough":["wget","-qO-",..]}`
  runs `pcm exec x -- wget -qO- ..`, anfsd's argv.go the same); the API runs that argv. `__schema`, `__argv`, `__grant` and `__mapping` are cli.sh's plumbing, in
  every tool; a tool that serves no schema cannot be run through the API. Every param's name is
  an identifier (`[spec-or-file...]`, never `[spec|file...]`).
- **A call starts its tool once** (anfs-77f675df): `anfs rpc` maps a method's params itself, with
  methods.sh's `cli_method_argv` on the tool's declarations (`<tool> __mapping`: the variables
  `__argv` reads, as `declare -p`, `_AM_ARGV_VARS`; `rpc.bats` holds the list to what it reads),
  kept in anfs's tool cache beside the schemas (`schemas/<name>.mapping`) with the stamps of what
  they are made from (the schema's files, and their directories); a call stats those again (one
  process) and the same stamps are the same declarations, else they are asked again. Nothing is
  kept under `ANFS_JOB`; a tool that answers no `__mapping` maps by its `__argv` each call. And
  `anfs rpc`'s start (`rpc`, `rpc --token`, `rpc --grant read|write`) declares only its own
  command: anfs's others and those it forwards on the first request that needs them (an
  `anfs.*` method, `rpc.discover`, `anfs.version.show`).
- **The result schema is the declaration's** (methods.sh): a `--table`'s rows, a `--detail`'s
  object (`records`: the command's own object; `text`: a string or an object), `cli_cmd --result
  text|messages|records` for a command that declares neither (a path or a log: `text`; a check
  that says what it did: `messages`; its own JSON: `records`), and every other action's
  `{"$ref":"#/components/schemas/Messages"}`: its JSON Lines as an array, or a string when it
  printed text. A read that declares none has `{}`; registry.bats holds core's tools to one, to
  a summary (`CLI_DESCRIPTION`) and to identifiers.
- **Each method names what runs it**: `x-anfs-tool` (the tool's `__schema` name: `anfs bus` for
  `anfs.bus.*`; the API's own methods are `anfs`'s), `x-anfs-package` and `x-anfs-source`, from
  ppm's tracker (the package that made the link `~/.local/bin/<executable>`; null when none did).
  `x-anfs-tools` has each tool's summary, description, version, package and source.
- **The grant is the command's verb's** (the verbs file, `lib/anfs/verbs`: "The command line"):
  a `list`, `show`, `validate`, `status`, `logs`... is a read, a `cd`, `shell`, `attach` or `edit`
  a terminal's, every other verb a write; `--grant-write-if <long>` a read that is a write with
  that option (`logs --follow`). `<tool> __grant <argv>` prints it, and both the schema
  (`x-anfs-grant`) and the API read it. A last word that is no verb yet (a command its tool's
  grammar job has not renamed) keeps its declaration's `--grant read`, and so does a write verb
  declared `--grant read`; `anfs tool validate`'s grammar row fails both. A write is refused under `--grant read` (the default).
  A command that changes nothing MUST declare `--grant read` (a check, a lint, a `config show`, a
  `ps`): anfsd denies a dispatched run every write its rule does not name (anfs-x11ls), so a read
  left a write is a read the run cannot do.
- **Never through the API: `cli_cmd ... --grant terminal`**, a command that needs a person at a
  terminal whatever it is given (it signs in, opens a browser, or changes how the API itself is
  reached: anfs/tsm's `join`, `set`, `serve apply`). Its grant is `terminal`: `__grant` prints
  it, `rpc.discover` lists the method with `"x-anfs-grant":"terminal"` (listed, not left out, so
  a UI can map params to the command line and say what to run, and an SDK's method raises its
  NeedsTerminal), and `anfs rpc` responds to it, under either grant, by method or in
  `anfs.call.create`, with error 77 (`needs: terminal`, the command) before anything runs. It is the
  API's refusal only: a tool that runs another's such command itself is not stopped. `--grant
  read` and `--grant terminal` are one or the other.
- **Only the toolkit's tools**: `anfs` and `ANFS_TOOLS`, run from `$_ANFS_BIN_DIR` (never `PATH`);
  an argv, never a shell string or `eval`. Refused: `anfs rpc`, plumbing, any tool's `implode`.
- **A tool outside the toolkit, opened by its own package** (anfs-skck: a stack tool, for its ui
  plugin's pages): `meta: {rpc: true}` in its package.yml. It opens the tools the package ships
  (its ppm tracker records the link `.local/bin/<tool>`, which one package alone can own), never
  `anfs` or a toolkit tool; installed (`installed` or `outdated`). Which commands, and under which
  grant, is the tool's schema. The declarations are one `ppm list --meta rpc --json`, cached in
  `$ANFS_STATE_HOME/rpc/declared` (`tool<TAB>package`) and read again when anything in ppm's
  tracker (`$XDG_STATE_HOME/anfs/tools/ppm/installed`) is newer: an install, upgrade or removal.
  `packages/core/tests/rpc-declared.bats`.
- **A method a resident server keeps** (anfs-klmu0): a package declares the server and which of
  its own tools' methods it answers, `meta: {served_by: {<server>: {socket: <file>, methods:
  [<method>...]}}}` (dsm's names dsmd). anfs reads every installed package's through
  `lib/anfs/declared.sh` (`anfs_declared served_by`: one `ppm list --meta served_by --json`,
  cached in `$ANFS_STATE_HOME/declared/served_by`, built again when ppm's tracker, a declaring
  package.yml or the library is newer); a method of a tool another package ships is skipped. The
  method says `"x-anfs-served-by": "<server>"`, and `anfs __rpctable`'s `servers` gives each
  server's socket, the paths register's `socket` (`runtime.sockets/<file>`). anfsd forwards the
  method there and runs the tool when the server refuses or is down: the answer is the same either
  way. Core names no server and no package.
- **Each call's run**: stdin `/dev/null`, `ANFS_RPC=1`, and a limit (error 124, its message naming
  it; a streaming call has none). The limit is the API's default, `ANFS_RPC_TIMEOUT` seconds (60;
  `rpc.discover`'s `info.x-anfs-timeout`), unless the request asks with the param `rpc_timeout`
  (whole seconds, above 0): then the lower of that and the method's most, `x-anfs-timeout`, which
  a command that may outlast the default declares (`cli_cmd --timeout 600`: pcm's `install`, `up`,
  `bind`); a method that declares none has the default as its most. A command's own `--timeout`
  stays its own param (`agm.session.wait`'s). anfsd's runs take the same limits. The SDK asks
  through `Client.new(rpc_timeout:)` or `with(rpc_timeout:)` and waits for it, 5 s more; its
  `timeout:` is only how long it waits. Every run gets `--json` but a read's streaming call (its text, as a
  person reads it). A read also gets `ANFS_LOG=off` (a poll is not an event). anfs-ui shows a
  streaming call's objects as the lines the tool prints at a terminal (the SDK's `Output#line`;
  `Output#stream`, `#stderr?`, which stream it came on). The caller's environment never reaches a
  run: what a run is given is its params (`pcm.container.run`'s `setting`, `NAME=VALUE` of the
  variables its `.env.schema` declares, a secret or one pcm sets refused).
- **A call leaves no files** (anfs-lhj86, merlin anfs-n5phd): `anfs rpc` keeps a request's files in
  a directory of its own, `$TMPDIR/anfs-rpc.<pid>.XXXXXX` (0700), clears them as soon as the
  request is answered and removes the directory on every exit (EOF, an error, HUP, INT, TERM);
  anfsd keeps a run's output in unnamed temp files. What a KILL leaves, anfsd sweeps at its start
  and every 10 minutes (runtime's `rpc.Sweep`): a directory whose pid is dead, and one of the old
  form (`anfs-rpc.XXXXXX`) older than an hour.
- **Two departures from JSON-RPC 2.0, deliberate** (the person's decision, anfs-73dj6): a batch
  (an array) is refused, `-32600`, one request per line instead; and a JSON-RPC notification (a request
  without an id) is neither run nor responded to, where JSON-RPC runs it without a response. A call has a
  grant, a timeout and a response the caller acts on; one sent without an id would be a write
  nobody hears fail. Clients send one request with an id per line.
- **Errors** are JSON-RPC's: `-32700` not JSON, `-32600` not a request (a batch is not served:
  one request per line; the old `{"run":[...]}` form gets this, naming the new one), `-32601`
  no such method, `-32602` bad params; anfs's are `-32001` unauthorized, `-32002` refused (a
  write under the read grant, plumbing, implode), `-32003` busy (a detached call of that name is
  running), `-32004` no such detached call, `-32603` an internal error. A call whose tool exits N
  (1-255), streaming or not, is error N, the tool's own refusal: its message the reason (a field
  error's `error`, below; else stderr's last line that is no `next:`), `data` `{"exit":N,
  "command":[...], "stderr":"<the last 64 KiB of its stderr>"}`, with `field` and `code` for a
  field error and `next` (the command of its last `next: <command>` line, `anfs_die_next`'s) when
  it gave one. bash's `_rpc_failure` and anfsd's `failureOf` read it the same way. The SDK raises
  it by its code's class with `#field`, `#field_code`, `#next_command` and `#stderr`. Not found
  (66) and no store (68) are codes of their own ("The Command Line", its exit codes), so a
  page tells a missing record from a missing store and from any other failure (the SDK's
  `NotFound` and `NoStore`; dsm and wim keep them, other tools adopt them as they are touched). A request
  without an id (a JSON-RPC notification) is neither run nor responded to; the next line is still
  read.
- **A field error** (anfs-sbfx0): a tool that refuses a value says which field with cli.sh's
  `cli_field_err [--exit N] <field> <code> <message>` (64, or N: 73 a value taken, 1 what it
  names is not there). Under `--json`, so through the API, stderr's last line is one object,
  `{"error":"<message>","field":"<field>","code":"<code>"}` (code one word: `invalid`,
  `required`, `taken`, `unknown`, `reserved`, `too_long`), which the API lifts: the error's
  message is its `error`, `data` its `field` and `code`; an SDK reads them into the error's field
  and code (a model's `errors.add`). Tools adopt it as they are touched (wim and wsm first).
- **A secret's param says so**: `cli_cmd ... --sensitive <option>` (its long name, one of the
  command's `--opt`s; anything else is refused at load) gives its param `"x-anfs-sensitive": true`
  in `rpc.discover` (`anfs.subscription.create`'s `auth`), so a UI masks it and an SDK keeps it out
  of what it logs; and every tool's log masks its value on the start line (`--auth <sensitive>`,
  `--auth=<sensitive>`: cli.sh's `_cli_log_argv`), which otherwise records the command line as
  typed. The same mask is on everything of a call that leaves `anfs rpc` (report 5fb2155f): a
  failure's `data.command` (and a 77's, a timeout's), a detached call's log and its result's
  `command` (the tool's `__mask <argv...>`, that function), and the value itself, wherever its
  stderr quotes it (`data.stderr`, the message, `next`, a streaming call's stderr lines, the
  detached log: mask.sh's forms, 8 characters or more). A command that takes a secret declares
  it.
- **A record's version, and a stale edit** (anfs-sbfx0): a record's `show` and its `list` rows
  carry `version`, an opaque string that changes when the record does (a file in git: its blob);
  the command that changes it takes `--if <version>` and, when the record is no longer at that
  version, changes nothing and exits **75**, "changed since it was read" (an SDK's `Stale`, a
  model's stale-object error). dsm's store layer has its own: `blob`, `dsm record update --if
  <blob>` (its `version` is the store's); wim's items (`dsm item update --if`) and wsm's spaces (their
  space.yml; no command rewrites one for a caller yet) carry `version`.
- **Each method is stable or experimental**: `rpc.discover` gives it `"x-anfs-stability"`,
  `stable` when its declaration says `cli_cmd ... --stable`, else `experimental`; the API's own
  methods are experimental. None is stable yet: a method is promoted (`--stable`) as it settles.
  An SDK says which in each method's docs.
- **The compatibility policy** (the person's decision, anfs-73dj6): before 1.0, a stable method
  (its name, its params, what they mean, its result's shape) changes incompatibly only with a
  release note that says so and what to do; from 1.0, semver: only in a major release. An
  experimental method may change or go in any release, without a note. Adding a method, an
  optional param or a result field is compatible. The contract's version (below) is what a
  client checks.
- **The contract's version** is anfs's release (core's `distro/lib/anfs/VERSION`, which vrm sets
  with `releases/anfs/release.yml`; anfs/core's own version when there is none): `rpc.discover`'s `info.version` and `anfs.version.show`'s `version`.
  An SDK records the version it was generated from and checks the server's before its first
  call: the same MAJOR.MINOR, a pre-release (`0.51.0-dev.3`) compared on its base (`0.51.0`).
  The Ruby SDK raises `Anfs::SDK::Incompatible`; `version_check: false` or
  `ANFS_SDK_VERSION_CHECK=0` skips it, for development.
- **77, needs a terminal**: a confirm without `yes`, sudo that cannot run unattended (under
  `ANFS_RPC` there is never a terminal), or a command declared `--grant terminal`, is error 77 with `data`
  `{"exit":77,"needs":"terminal","command":[...]}`, for a UI to say "run this in a terminal".
  The command is the argv, without the `--json` the API added.
- **Detached calls** (anfs-zpilh: anfs-ui's Restart, whose `anfs ui restart` stops the process that
  asked): `anfs.call.create`'s `calls`, each checked as a method is (before any starts) and a write
  whatever its grant. They run in order, each only when the one before exited 0, with stdin
  `/dev/null`, `ANFS_RPC=1` and no timeout, in `anfs __detached` (plumbing; refused through rpc):
  on Linux a transient unit (`systemd-run --user`) when the request came through the socket's
  unit, else a process group of its own, so they outlive the connection. `name` (lowercase,
  digits, `-`; else one is made) keeps the record in `$ANFS_STATE_HOME/rpc/detached/<name>/` (each
  command's output in `log`) until the next detach of that name; one of a name runs at a time.

### The socket (lib/anfs/rpc.sh)

Nothing runs between connections: each connection starts one `anfs rpc` with the connection as
its stdin and stdout (unless anfsd serves it: resident, below). anfs/core's `post_install` writes and loads it, `post_remove` unloads and
deletes it, and `anfs implode` does that first, before anything else, and deletes the tokens.
The unit files are written (absolute paths and the install's `PATH`, which launchd cannot
expand), not stowed.

| | macOS | Linux |
| --- | --- | --- |
| Unit | `~/Library/LaunchAgents/io.anfs.rpc.plist`: `Sockets`, `inetdCompatibility` `Wait` false | `~/.config/systemd/user/anfs-rpc{,-write}.socket` (`Accept=yes`) and `anfs-rpc{,-write}@.service` |
| Listens on | TCP `127.0.0.1:$ANFS_RPC_PORT` (47100), one port | `$XDG_RUNTIME_DIR/anfs/rpc.sock` (read), `rpc-write.sock` (write), mode 0600 |
| Runs | `anfs rpc --token` | `anfs rpc --grant read` / `--grant write` |
| Who may call | whoever has a token | the user (file permissions) |

- **The token (macOS)**: loopback is open to every local process, a container included (it sees
  `127.0.0.1`). `$ANFS_STATE_HOME/rpc/token.read` and `token.write`, 64 hex, 0600 in a 0700 dir,
  made once (a reinstall keeps them; `ppm remove anfs/core` keeps them too, implode deletes
  them). Under `--token` the first line must be `{"token":"..."}` (that key only); the token that
  matches is the grant, whatever `--grant` says; anything else is error `-32001`
  (unauthorized, id null) and closes (exit 1). Without `--token` (a unix socket, a pipe)
  a first token line is read and ignored, so a client sends it either way.
- `$ANFS_STATE_HOME/rpc/port` is the port the agent was written with (pcm reads it); the agent's
  stderr goes to `$ANFS_STATE_HOME/rpc/rpc.err`.
- Loading never fails an install: no GUI session (`launchctl bootstrap gui/<uid>`) or no systemd
  user manager is a warning; launchd loads the agent at the next login, and on Linux
  `systemctl --user enable --now anfs-rpc.socket anfs-rpc-write.socket` does it by hand. Unloading is done only when
  this `$HOME`'s unit file exists (the launchd label is per user, not per `$HOME`).
- Try it: `printf '{"token":"%s"}\n{"jsonrpc":"2.0","id":1,"method":"ppm.package.list"}\n' "$(cat ~/.local/state/anfs/rpc/token.read)" | nc 127.0.0.1 47100`
  (Linux: `... | nc -U $XDG_RUNTIME_DIR/anfs/rpc.sock`). Tests stub `launchctl` and `systemctl`
  (`_ANFS_RPC_OS` picks the platform): never the real ones.

### Resident: anfsd serves it (anfs-rgori)

An anfsd that serves the API (`anfsd rpc check` says `anfsd rpc: on`; `ANFS_ANFSD_RPC=off` says off)
takes the socket over: anfs/anfsd's install writes the marker `$ANFS_STATE_HOME/rpc/resident`
and installs the socket again (`anfs_rpc_socket_install`, which reads it); its `post_remove`, or
an anfsd that says off, deletes the marker and puts anfs rpc's own back. The wire is the same
(the token line, the grants, the errors, the results above): a client changes nothing, but may
keep its connection and send several requests at once (the Ruby SDK's socket does).

| | macOS | Linux |
| --- | --- | --- |
| anfs/core writes | no agent (the io.anfs.rpc one there is unloaded and deleted); the tokens and `rpc/port` still | `anfs-rpc{,-write}.socket` with `Accept=no`, `Service=anfsd.service`, `FileDescriptorName=rpc-read` / `rpc-write`; no `@.service` |
| anfsd | binds `127.0.0.1:<rpc/port>` itself (while it is in use: again 1, 2, then every 5 s, said every minute) | `Sockets=` in anfsd.service (bus.sh's `anfs_bus_anfsd_unit`): the two sockets as `LISTEN_FDS` |

- **The cutover ends the old instances**: an instance of anfs rpc's own socket still serving a
  kept connection (the ui's, through gvproxy) keeps the old agent's listener on the port (macOS)
  after its bootout. So installing the socket for a resident server, when this HOME had anfs
  rpc's own, ends them before anfsd starts: macOS `<this install's anfs> rpc --token` and what
  runs under it (TERM, then KILL after `_ANFS_RPC_END_WAIT`, 5 s; never anfsd's fallback, which is
  `--grant`), Linux `systemctl --user stop 'anfs-rpc@*.service' 'anfs-rpc-write@*.service'`.
  Their clients connect again, to anfsd. `_ANFS_RPC_PS` (tests: a stub) lists the processes.
- **No logic of its own**: anfsd's table is the CLI's, from `anfs __rpctable` (plumbing: refused
  through rpc): `rpc.discover`'s document (with each param's `x-anfs-param` and an option's
  `x-anfs-option`, methods.sh's mapping), each tool's executable, anfs's forwarders (`aliases`:
  `anfs package` is ppm), the files whose change makes it stale (the tools, `lib/anfs/cli.sh`,
  `methods.sh`, ppm's tracker, a served_by declaration's package.yml) and the resident servers a
  method names (`servers`: `{<server>: {"socket": <path>}}`, above). A method whose command is
  `cli_cmd --cache store` says `"x-anfs-cache": "store"`: its result may be kept by the versions
  of the stores it names. The same table is what a run may not run: every command whose
  grant is not read, in both forms, unless the run's rule names it (runtime's `harness.Denied`:
  a hand list no more, so a command renamed or added is denied, never missed). A tool's method whose
  params map, under a grant that allows it, is one process: the tool with `--json`, the argv
  `__argv` would make, the environment and timeout `anfs rpc` gives it, its JSON passed through.
  Everything else (the built-ins, `anfs.call.create`, a refusal, bad params, a value yq writes its own
  way, a malformed line) is `anfs rpc --grant <the connection's>`'s, its lines relayed.
- `anfsd rpc serve --stdio [--grant g]` is the same server on a pipe: `packages/anfsd/tests/rpcd.bats`
  compares it with `anfs rpc` (`ANFSD_RPC_BIN=<an anfsd built from anfs-io/runtime>`; skipped
  without one).

## Repository Layout

Every source is cloned once under `~/.local/share/anfs/sources/`:

```
~/.local/share/anfs/sources/   (<org>/<label>: each source's id)
  anfs/anfs/        ← anfs-io's .anfs, the organisation anfs's default source (its organization.yml)
  anfs/kernel/      ← this repo (the toolkit itself; anfs-io/system)
  anfs/extensions/  ← the packages, containers and skills (anfs-io/anfs-extensions)
  <you>/anfs/       ← your customization repo, your organisation's default source, priority 1
                      (install.sh's --as names it, or one `anfs setup` starts: --repo-name,
                      default your user name). Never `user` or `local`
```

This repo (`anfs/kernel/`) contains:
- `distro/` — what is packaged, the installed anfs (the `anfs-core` formula installs it, and only it:
  `bin/` and `lib/` into Homebrew's prefix, the release in `lib/anfs/VERSION`): `bin/anfs`, the `anfs`
  command; `lib/anfs/`, the library every tool sources (paths, sources, resolve, link, manifest,
  ...); `bin/ppm` and `lib/ppm/`, the package installer (`anfs package` runs it). One tree: in a
  checkout it runs in place ("Where the library is"). Everything else in core is a package below.
- `packages/iso/` — `iso`, the ISO catalog and store (on core's `lib/anfs/iso.sh`; pmm and
  extensions' ventoy depend on it).
- `packages/core/` — what of anfs goes in your home: the settings
  (`~/.config/anfs/anfs.env`), the shell helpers, the git hook pieces
  (`iso` is anfs/iso's; `anfs tool` and `anfs callback` are the developer package's, anfs/tool
  (`packages/tool/`, with the stack `anfs/tool` that adds the anfs-tool skill); a source's git
  hooks are `anfs source pull`'s). The whole toolkit is the stack `anfs/system` (`stacks/system/`). Its
  `tests/` hold the shared-lib and the `anfs` command's bats suites (Testing; the round trips are
  anfs/anfs's).
- `packages/ppm/` — ppm's settings (`~/.config/anfs/tools/ppm/ppm.env`) and shell integration
  (`~/.config/{sh,zsh,bash}/{ppm,mise}.*`); other packages extend ppm in
  `~/.local/lib/ppm.d/<package>/`. Its `tests/` are the installer's suites
- `packages/{pcm,pmm,psm,wsm}` — the other tools, each its own package (deps, hooks, tests)
- `packages/{podman,varlock,node}` — the software the tools run on, part of the base install;
  `packages/qemu` is pmm's, installed with it
- `packages/{nats,anfsd}` — the bus: NATS with JetStream (pinned binaries) and anfsd (anfs-io/runtime's
  daemon, pinned or built from source), each a service of the user's, the bus's library
  (anfs/nats's `lib/anfs.d/nats/bus.sh`) and `anfs bus` (anfs/anfsd). Not in the base:
  the `bus` stack installs them ("The bus")
- `stacks/system/` — the toolkit as a stack, the base: `anfs/core`, `anfs/ppm`, `anfs/pcm`, `anfs/psm`,
  `anfs/wsm` and `podman`, `node`, `varlock`, the updater and linger; no other service. Not pmm or qemu
  (`ppm install anfs/pmm`), not the bus nor `anfs/ui` (the `bus` and `ui` stacks)
- `stacks/bus/`, `stacks/ui/` — the bus (NATS, anfsd, agm, their skills) and the
  dashboard on them
- `packages/pmm-network` — the root-owned host setup pmm's networks need (Linux); not part of the
  base install
- the round trips and the test boxes (pcm services and a pmm machine) are the anfs/anfs source's
  (`anfs-io/.anfs`), not here. `agm job` (jobs in their own worktrees) is agm's (anfs-x11ls;
  anfs/anfs's `anfs work` before): a dispatch rule's `job:` needs it on every host that runs
  anfsd, and anfs/anfsd depends on anfs/agm
- `packages/vrm/` and `releases/anfs/release.yml` — the release manager and core's own release
  ("vrm: releases"); the git hook runner is anfs/core's `lib/anfs/git-hooks` ("Git hooks")
- `tests/layering.{sh,bats}` and `.layering-allow` — the layering ratchet over the whole repo
  ("Layering")
- `tests/ownership.{sh,bats}`, `lib/anfs/ownership.sh` and `.ownership-allow` — the ownership
  ratchet ("One tool keeps each kind")
- `tests/calls.{sh,bats}` and `.calls-allow` — the calls ratchet ("A package calls what it
  declares")
- `skills/` — the tools' own skills (`pcm-containers`, `pmm-images`, `anfs-interactions`, `anfs-tool`, `anfs-ui-page`, `orient`, `releases`, `agm`, `context-keeper`, `dsm`, `hrm`, `dvm`; the report skills `weekly-summary`, `digest`, `rollup`, `release-notes`): developed here, installed (linked, live) where someone asks for them, like any source's skill ("psm: skills")
- `isos/isos.yml` — the ISOs the base images install from: the catalog entries their `image.yml`
  names by id, each with a pinned sha256 (`iso pull`)
- `images/` — the base VM images (`debian-13`, `fedora-44`), each with its answer file,
  steps, test and README; other sources build on them with `from:`. Core has no machine
  resources: the test boxes are anfs/anfs's
- `containers/ui/` — anfs-ui, the toolkit's dashboard (Roda, Phlex, Puma): the app the anfs/ui
  package runs as the service `io.anfs.ui` (`anfs-ui __serve`; `anfs ui status|restart|logs`;
  `_ANFS_UI_APP=<worktree>/containers/ui` runs a job's copy instead). Its container way (a pcm
  service the `ui` stack runs) is on hold: deprecated, not developed further. Its `Containerfile` has a `dev` target (Ruby and the gems; compose mounts the
  directory read-only at `/app` and `views/` reload) and a `release` one (the source copied in).
  Styled by Tailwind 4 (the `tailwindcss-ruby` gem's standalone binary, no Node) and ruby_ui's Phlex
  components (`include RubyUI`, `lib/anfs/ruby_ui.rb`), beside app.css (in the lowest cascade layer,
  `public/styles.css`) while pages move over: both targets start with `bin/serve`, which builds the
  CSS with `bin/tailwind` over the ui, the ruby_ui gem and every plugin in `_ANFS_UI_PLUGINS` (mounted
  at run time, so a release image builds again at start; its image-build CSS is the fallback) into
  `$TMPDIR/anfs-ui/tailwind.css`, then Puma; in development it also watches, and a page rebuilds it
  when a source is newer (a watcher in the podman machine misses host edits on macOS). The ui's
  README, "Styles".
  Its own suite (Minitest, as Ruby ships it, then RuboCop): in its dev image, `cd containers/ui &&
  podman run --rm -v "$PWD":/app:ro -v "$PWD/../..":/core:ro -e _ANFS_UI_DOCS_DIR=/core/docs
  localhost/anfs-ui:dev bundle exec rake`; a plugin's, `containers/ui/bin/plugin-test <plugin dir>`. Plugins (other packages' pages, `meta.ui.plugin`)
  are its README's "Plugins". In a container it
  reaches the tools only through the toolkit API, with the Ruby SDK it vendors
  (`containers/ui/vendor/anfs-sdk`, `bin/vendor-sdk`; `lib/anfs/rpc.rb` the one seam): the
  socket in its container (`ANFS_RPC_URL`/`ANFS_RPC_TOKEN`), a pipe to `anfs rpc` on the host;
  reads and lists the SDK's typed methods, commands as streaming calls with `yes`. It hears what changes from the bus, as NATS's `reader` (`lib/anfs/bus.rb`, the durable
  consumer `ui` on `ANFS`; the password a read-only mount of `users/reader`, which anfs/nats makes:
  the ui's `container.yml` `depends: [nats, anfsd]` has pcm install them first), the address
  `_ANFS_UI_BUS_URL`), updates only the kind an event names (container.* from the event's data;
  lease.* (each space's coordinator) into Spaces' Coordinator column, from the event's data;
  `source.pulled` and `podman.*` with one list of that kind; the 2 s guard on both), and lists
  every kind again every 5 minutes (Spaces with `wsm list`, its harness and lease). The bus is a dependency, never an install hint: unreachable (down) says so with
  `anfs bus status` and retries (1, 2, 5, 10, 30, then 60 s); a missing or unreadable reader file is
  "Bus broken" (anfs/nats half-installed: `ppm install -r anfs/nats`), looked for every 60 s. `/events` shows the latest events.
  Each kind's `statuses:` (`lib/anfs/kinds.rb`) is what each status means, the Status column's `?` help: a status a list starts to give needs a meaning there, and the keys table in "Lists and --json" is what its spec holds it to
- `install.sh` — bootstrap installer for new machines: Homebrew's prerequisites on Linux (apt,
  dnf), Homebrew, then a door's formula (anfs-mku3m's names: `brew install anfs-io/tap/anfs-agents`,
  the default; `--fleet` anfs-io/tap/anfs-fleet; `--core` anfs-io/tap/anfs-core alone, just the
  package manager; `--tap <path>` taps a local copy of the tap first), whose `depends_on` brings
  yq, jq (and bash on macOS), then `anfs setup`, then anfs's line in the login shell's rc
  (below; `--no-modify-rc`: said instead).
- `anfs setup [--sources <dir>] [--repo <url>] [--as <name>] [--base] [--dev] [package...]`
  (`lib/anfs/setup.sh`) — what makes a machine's anfs: clones core into the sources (or links it
  from `--sources`, as every source there), makes it follow the installed release's tag (a
  pre-release or `--dev`: the default branch), installs the base packages `anfs/ppm` and
  `anfs/core`, then `anfs/linger`, `anfs/updater` and `anfs/updates` (every door's, so every
  install is upgradable: anfs-3zpg1; `--base` stops there), then the known hosts, `--repo`, `anfs source pull`, `anfs
  install system -y` and the packages named. `--dev` makes the machine run core's checkout
  (`~/.local/bin/{anfs,ppm}` to its `distro/bin`, `ANFS_LIB` in `anfs.local.env`: "Where the
  library is"). setup writes into no shell config; install.sh, after it, puts the line,
  `eval "$(<anfs> shell init <shell>)"` (anfs by its path), which gives a new shell the XDG base
  directories, Homebrew, `~/.local/bin` and the snippets (Shell Integration), at the end of the
  login shell's rc in a block marked `# >>> anfs >>>` / `# <<< anfs <<<` (zsh's `.zshrc`; bash's
  `.bashrc`, and its login file sourcing it when it did not; anfs-ly8tf): created when missing,
  skipped when the rc has the line, never through a link, recorded in the bootstrap record
  (`rc_blocks`, `rc_created`) so `anfs implode --all` takes out exactly the block (a file it
  made, once empty); `--no-modify-rc` says the line instead. A second block, PATH alone
  (anfs-h8y1b: `anfs shell path`'s directories, written as they are, no shell start, no eval),
  marked `# >>> anfs path >>>`, goes at the top of the file a non-interactive shell reads (zsh's
  `~/.zshenv`; bash's `~/.bashrc`, above a distro's interactive-only guard, and its login file),
  so `ssh <host> <command>` finds the tools; the same rules, recorded as `rc_path_blocks` (and
  `rc_newline`, the newline the rc's block gave a file that had none), so implode leaves each file
  byte for byte as it was. `--shell` adds the login shell's package (`anfs/<shell>`) to setup's
  `--install`: the opt-in to anfs's whole shell. setup alone prints it, and setup
  `--check`'s shell row says whether the home's rc has it. A shell package (stack's bash and zsh)
  carries it only where the packages are linked into the home: under a package root (a new
  machine's) the home's rc is the person's, and needs the line (anfs-u2r9o)
- `docs/` — the consumers' documentation ("Documentation" above); plans and design docs are not here:
  they are in [anfs-io/docs](https://github.com/anfs-io/docs)

The tools don't declare `depends: [anfs]` although they source `lib/anfs`: anfs depends on them,
and like yq it is base software that is always present.

Every tool, anfs included, keeps to `<dir>/<tool>`: `~/.local/bin/<tool>`, `~/.local/lib/anfs/tools/<tool>/`,
and `$XDG_{CONFIG,DATA,STATE,CACHE}_HOME/<tool>/` for its own files, each kind in its own
directory ("Where files go", next). Nothing is namespaced under anfs except anfs's own (the
sources, the lists, `anfs.env`). A tool's settings are `~/.config/anfs/tools/<tool>/<tool>.env`
(Configuration).

## Where files go (the XDG rule)

What a file is decides where it goes. A tool writes into a config directory only what the
person declared.

| Kind | Holds | Where | Examples |
| --- | --- | --- | --- |
| CONFIG | what the person declares: by hand, or by an explicit `set`/`add` command; **never** as a side effect of another command or an install. Also what a package links there (a declaration in a repo) and the local resource directories | `$XDG_CONFIG_HOME/anfs/tools/<tool>` (`ANFS_<TOOL>_CONFIG_HOME`) | `<tool>.env` (linked), `<tool>.local.env` (`config set`), `machine.yml` (`anfs organization create`), `isos.yml` (`iso catalog create`), pcm's `containers/` and pmm's `machines/` (the `local` source, like Quadlet's `~/.config/containers/systemd`) |
| STATE | what a tool records about what it did | `$XDG_STATE_HOME/anfs/tools/<tool>` | trackers, stack records, backups, a machine's run (`run/<name>/`, its pid with it), pmm's `ssh_config`, pcm's `containers/<name>/state.env` (a fetched tunnel token, the shared postgres's generated role passwords), pmm's `installs/<image>/` (what an installer kind generates: an admin password), the event log, the reports' records and the interaction candidates (`anfs/events/`, `anfs/reports/`, `anfs/interactions/`), the test runs' history (`anfs/tests/<YYYY-MM>.jsonl`, Testing), anfsd's runs (`anfsd/runs/<run id>/`) |
| DATA | content a tool manages, its own: what a person names is not here (below) | `$XDG_DATA_HOME/anfs/tools/<tool>` | a service's binaries (`anfsd/<version>`), the ui's bundle, a schema, ruby's `default-gems` (a list packages add to) |
| CACHE | what can be rebuilt | `$XDG_CACHE_HOME/anfs/tools/<tool>` | compose overrides, ISOs, update stamps |

What an organisation publishes and what it runs are not a tool's (anfs-384f5, planet): the sources
are `$XDG_DATA_HOME/anfs/sources/<org>/<label>`; what an organisation runs on this host is
`$XDG_DATA_HOME/anfs/organizations/<org>/<kind>/`, a directory per kind it uses (`spaces/`,
`jobs/`, `machines/<name>` with its `snapshots/`, `containers/<name>/volumes/`), made as its kinds
need them, so an organisation is removed, backed up or moved as one directory; built images are the
cache's, by their definition, `$XDG_CACHE_HOME/anfs/images/<org>/<name>/<arch>`. An instance is in
the organisation that runs it (the one whose space declares it; the person's own for this host's),
its definition's address (`anfs/postgres`) recorded in it; a service several organisations use is
run by one and named by address by the others. `tools/<tool>` is a tool's own files only: `anfs
validate` fails a resource left there.
| RUNTIME | sockets and temp files that die with the session | Linux: `$XDG_RUNTIME_DIR`; macOS: `/tmp` (socket paths are short) or `$TMPDIR`; always overridable for tests; the register's `runtime` base: `$XDG_RUNTIME_DIR/anfs` (`ANFS_RUNTIME_HOME`), else the state base's (macOS) | pmm's sockets (`_PMM_SOCK_DIR`, default `$XDG_RUNTIME_DIR/pmm` on Linux, `/tmp/pmm-<uid>` on macOS), anfs's RPC sockets (systemd's `%t`), ppm's message file (`$TMPDIR`), a resident server's socket (the register's `socket`: `runtime.sockets/<name>`, dsmd's `dsmd.sock`) |

- **The paths register says where every activity's files go** (anfs-61j5z; `distro/lib/anfs/paths`,
  read by `roots.sh`): a tool's (`tools/<tool>` in each base), a source's clone
  (`sources/<org>/<label>`), an organisation's (`organizations/<org>`, in data and cache), a space
  (`organizations/<org>/spaces/<path>`), a job's worktrees (`organizations/<org>/jobs/<job>`), its
  scratch (the cache's `organizations/<org>/jobs/<job>/scratch`; no job, `scratch/<name>`), its test
  VMs' pmm projects (`organizations/<org>/jobs/<job>/machines/<name>`), a machine
  (`organizations/<org>/machines/<name>`), a container (`organizations/<org>/containers/<name>`),
  a built image (the cache's `images/<org>/<name>/<arch>`) and a resident server's socket (the
  `runtime` base's `sockets/<name>`: `$XDG_RUNTIME_DIR/anfs/sockets/dsmd.sock` on Linux, the state
  base's `sockets/dsmd.sock` where there is no runtime directory, macOS; anfs-klmu0). A job's organisation is its space's,
  found from its directory (`anfs_job_org`: a job's name and number are host-wide), so `--job`
  alone names it. Whatever ends a thing comes first in its path, so ending it removes one
  directory. `paths.sh` (`anfs_tool_paths`, `anfs_space_dir`, `anfs_space_path`) and `job.sh`
  (`anfs_job_dir`, `anfs_jobs_dirs`) read it, and nothing else builds those paths: a tool asks
  (`anfs_path_reply <activity> <base> <key>=<value>...`), a person or an agent runs `anfs path
  show` (or `agm job path <job> scratch|vms`). The kinds whose instances are there name their
  activity (the kinds register's `path:`: spaces, jobs, machines, containers, images,
  organizations; `anfs kind show`). The layout moved once, by `anfs migrate` (lib/anfs/migrate.sh:
  each package's declared step, `meta: migrate`, then core's passes over the links, the git
  worktrees and anfs's records). A root (a base and a template's first word: `data.organizations`,
  `cache.images`, `cache.scratch`) is the
  one thing a machine moves: the environment's `ANFS_<BASE>_<WORD>_HOME`, then `machine.yml`'s
  `paths:` (written by `anfs path update`, which moves the content and what names it), then the
  register. `ANFS_<TOOL>_*_HOME` stay, as the environment's overrides (a test's).
- **A side effect never writes CONFIG.** An install hook makes no empty directory, seeds no
  template and writes no default there; a command that runs (`up`, `install`) records what it
  learned in STATE. A file another command needs is made by the command that writes it
  (`anfs organization create` makes `machine.yml`, `pmm image create` makes `images/`), and every reader
  takes a missing one as empty.
- **Secrets a tool fetches are STATE** (mode 0600 in a 0700 directory), read below the person's
  own file: pcm reads a container's `local.env`, then `state.env`.
- **A config file someone else dictates is not written as it runs.** Where the location is fixed
  (`~/.ssh/config.d/`), the package links a static file that includes the tool's STATE
  (anfs/pmm's `05-pmm.conf`: `Include ~/.local/state/anfs/tools/pmm/ssh_config`).
- **Accepted exceptions**, each with its reason:
  - platform locations the OS or another program dictates: the RPC socket's launchd plist and
    systemd user units (anfs/core), the bus's (anfs/nats's `io.anfs.nats` / `anfs-nats.service`,
    anfs/anfsd's `io.anfs.anfsd` / `anfsd.service`: lib/anfs/service.sh), podman's machine (`pcm
    up` on macOS);
  - anfs/ssh's one `Include config.d/*.conf` line appended to `~/.ssh/config` (it is what makes
    `config.d/` work; idempotent), and roteoh/gam's `gam.cfg` (GAM fixes the place): future
    `setup:` steps;
  - anfs/firstmate's trust entry in Claude Code's `~/.claude.json` (that tool's file, mostly its
    state; its README says so);
  - pmm's pid files stay with the record of the run they belong to (`$ANFS_PMM_STATE_HOME/run/<name>/`),
    guarded by `pid_alive`: moving them would split one record across two places;
- **How it is held**: a new write into a config directory in review is held to this table. The
  audit of every write (2026-10-22) is `units/config/05-xdg-rule/log.md` in anfs-io/docs; the
  tests are `packages/core/tests/xdg.bats` (core's hooks), `pcm-local-env.bats` (the token),
  `pmm-runtime.bats` (sockets, ssh) and `isolation.bats` (no suite names either live socket
  directory).

## Configuration: `<tool>.env`

Each tool owns its settings, beside its other config (`lib/anfs/paths.sh`, "Settings"):

- **`~/.config/anfs/tools/<tool>/<tool>.env`**, shipped by the tool's package and linked like any file: every
  setting the tool reads, each a comment saying what it does and then `#NAME=default` (the
  documented built-in default), or `NAME=value` where the package sets one
  (`ANFS_UPDATE_CACHE_DURATION`, Homebrew's two, `ANFS_PPM_BREW_UPDATE_CACHE_DURATION`).
  `packages/core/tests/settings.bats` holds each core tool to it: a `${ANFS_<TOOL>_X:-…}` the code reads
  with a default has its line, a line names something the code reads.
- **`~/.config/anfs/tools/<tool>/<tool>.local.env`** beside it: this machine's values. The person's file:
  nothing writes it as a side effect (install.sh seeds no settings file); `<tool> config set` is
  the one command that does.
- **anfs's own** are `~/.config/anfs/anfs.env` and `anfs.local.env`: `ANFS_*` (what more than one
  tool shares: the sources' TTL, the API's port,
  `ANFS_SCOPE`: whether the lists follow the directory, "Lists and --json"; `ANFS_COMMIT`, `auto`
  to commit what a command writes into a source, and `ANFS_COMMIT_TRAILERS`, "The Command Line") and
  Homebrew's `HOMEBREW_NO_AUTO_UPDATE`, `HOMEBREW_NO_ENV_HINTS`, which every tool runs brew with.
- **A layer's `<tool>.env`** (the person's layer shipping its own anfs.env) replaces core's whole
  when linked, and may lack lines core's has. What a tool declares is still every installed layer's
  (ppm's records), core's included, read from the sources: `<tool> config update|show|list` know a
  name the linked copy lacks (list: FROM `default` for a commented line, `layer` for an active one
  nothing loads), and `config list` says in one line on stderr which names the copy lacks
  (anfs-qw88). The loader still reads the linked file only.
- **Precedence**: the environment, then `<tool>.local.env`, then `<tool>.env`, then the code's
  default. A variable already set is never overwritten, so `ANFS_PCM_HEALTH_TIMEOUT=300 pcm up x` does
  what it says.
- **Who loads what**: sourcing `paths.sh` loads anfs's (every tool); `anfs_tool_paths <tool>` loads
  the tool's. Nothing else: a tool not installed contributes nothing, and pcm's settings never
  reach ppm. **A package hook that needs its tool's setting calls `anfs_load_conf <tool>` itself**
  (hooks run inside ppm: anfs/tsm's `ANFS_TSM_AUTOJOIN`). The values are exported, so what a
  tool runs (pcm's edges, pmm's provisioners) sees them.
- **A library reading one setting on a tool's behalf**, where that tool's settings are not loaded (an adapter's process, the status line), uses paths.sh's `anfs_conf_value <tool> <name>`: the environment when set and not empty, else `<tool>.local.env`, else `<tool>.env`'s active line, `~` expanded, into `REPLY`; no fork, nothing exported. Today wsm's one: `ANFS_WSM_ANFS` (lease.sh's `anfs_space_enabled`).
- **Format**: `NAME=value` lines, read and never sourced: a setting can't run code or clobber a
  variable a tool set itself. Blanks and `#` comments skipped, a leading `export ` allowed, one
  pair of matching quotes stripped. **One expansion**: a value that is exactly `~`, or starts with
  `~/`, has that `~` replaced by `$HOME` when loaded (`anfs_conf_expand`); nothing else (no
  `$VAR`, no `~user`, no globbing, no `~` past the start), so `ANFS_REMOTEFS_MOUNT_DIR=~/mnt` works
  and `$HOME/mnt` does not. `anfs_conf_read` returns values as written.
- **Environment-only** (`anfs_conf_env_only`): every `*_{CONFIG,DATA,STATE,CACHE}_HOME` (they
  locate the files: `ANFS_PCM_CONFIG_HOME` pointed at a temp dir moves pcm's two files there),
  `ANFS_JOB`, `ANFS_JOB_TMP_DIR`, `ANFS_SCOPE_RUN`. A line naming one is ignored with a warning
  (`anfs: <file>: <NAME> is read from the environment only`).
- Names: a tool's settings carry its prefix (`PCM_`, `OPM_`); `ANFS_` is for what tools share.
  Paths that locate a tree (`_PCM_CONTAINERS_DIR`), test hooks and internal switches (`*_IN_FNOX`,
  `*_BASH_REEXEC`, `*_LIB`, `*_BIN`) are not settings and are not listed.
- The API, for code that reads or writes the files (`lib/anfs/config.sh`, pcm's per-container
  settings): `anfs_conf_files <tool>` (the two paths, local first), `anfs_conf_read <file>`
  (`NAME<TAB>value` per line as written, nothing exported), `anfs_conf_expand <value>` (what the
  loader exports, into `REPLY`), `anfs_conf_env_only <name>`, `anfs_load_conf [tool]`, and
  `_ANFS_CONF_LOADED` (the names the loader exported in this process; not exported).
- A layer (`<you>/anfs`) may ship its own `anfs.env`, which replaces core's whole; a machine's
  values belong in `anfs.local.env`. The one file for every tool's settings is gone: nothing
  reads a settings file but the two of anfs's and the two of the running tool's.

**`<tool> config`** (`lib/anfs/config.sh`): every tool that ships a `<tool>.env` has the group,
scoped to its own settings, so `pcm config set ANFS_PCM_HEALTH_TIMEOUT=300` (or `anfs container config
set ...`, through the seam) writes `~/.config/anfs/tools/pcm/pcm.local.env`.

| Command | Does |
| --- | --- |
| `<tool> config list` (typed `ls`) | `SETTING VALUE FROM TOOL`: every setting the tool declares, its effective value (a file's `~` expanded) and where it is from |
| `<tool> config list --export` | `export NAME='value'` per setting, for `eval "$(pcm config list --export)"`; what is from `env` (and an empty default) left out |
| `<tool> config show NAME` | the value `list` shows; exit 1, nothing printed, when it has none (an empty default) |
| `<tool> config update NAME=VALUE...` (typed `set`) | into `<tool>.local.env`: the line replaced in place or appended, the file created with a header line; a value that is not plain is single-quoted; atomic (a temp file beside it, then `mv`; through a link, its target). A warning when the environment sets the name too (it wins) |
| `<tool> config remove NAME...` (typed `rm`) | the name's lines out of `<tool>.local.env` (never the shipped file); not there: a note, exit 0 |
| `anfs config list --all` | anfs's, then every installed tool's (each `$XDG_CONFIG_HOME/<d>/<d>.env`, and a tool whose `ANFS_<TOOL>_CONFIG_HOME` the environment sets), with `TOOL` (shown on every tool's `config list`); read in anfs's process, nothing of the other tool runs |

- **FROM**, the first that applies: `env` (exported by the environment the tool started in, not by
  the loader: a tool run by another inherits the parent's settings, and they are `env` there),
  `local` (a line in `<tool>.local.env`), `shipped` (an active line in `<tool>.env`), `default`
  (the commented `#NAME=value`: the documented built-in default). FROM is not a state (rule 3 of
  "Lists and --json").
- **Declared names only**: a tool's settings are the names its shipped file has a line for, active
  or commented (`#NAME=`, no space after the `#`; a prose comment is not one). `show` and `update`
  refuse anything else (64, `pcm config: ANFS_PMM_INSTALL is not a pcm setting (pcm config list)`);
  there is no owner lookup by prefix. A name only in the local file is listed (FROM `local`) so a
  stray line is seen, and `remove` takes it away.
- `update` refuses (64) a malformed name, `ANFS_JOB` and the environment-only `*_HOME` names, and a
  value with a single quote (the reader strips one pair of quotes and has no escapes) or a newline.
- `anfs config list` also has `ANFS_JOB` when it is set (FROM `env`; never in a file).
- Through `anfs rpc` `config list` and `config show` are reads (their verbs'); `update` and `remove` are
  writes, refused under `--grant read`: the methods `<tool>.config.list|show|update|remove`.

## Package Structure

Each package is a directory under `<repo>/packages/<n>/`, and every one has a `package.yml`
(the pre-commit hook refuses a commit that would leave one without). A directory without one (a
removed package's untracked `__pycache__` left behind) is no package: every lookup of ppm's, and
anfs's of packages (resolution, list, show, completion, the catalog, stm, onboarding), passes it
over (`_ANFS_RESOLVE_MARKER=package.yml`; report 05a9b927):

```
packages/<n>/
  package.yml     # required: version, author, depends, categories...
  install.sh      # optional: pre/post_install hooks, OS-specific install
  home/           # optional: linked into $HOME (the only directory of a package that is)
```

A package that ships a tool with settings ships `home/.config/anfs/tools/<tool>/<tool>.env` documenting every
one of them (Configuration).

A `macos/` or `linux/` beside `home/` is not linked and not warned about: what is per platform is
said in `package.yml` (`links:`, below). `PPM_GROUP_ID` is gone.

### package.yml

package.yml is for the package's operations and configuration: what it is, what it needs, what it
installs and provides, and its settings' defaults. Never runtime behaviour: a command's scope (the
space or organisation it acts on) is declared on the command, by the shared `--space` or
`--organization` option it takes, not here (anfs-0zvi6 Q13).

```yaml
version: 0.1.0
author: rjayroach
depends:
  - ruby
  - node
```

- `version` — semver; set at a release, never between (vrm freeze's `versions` step: anfs-0iq1y); the tool's `--version` reads it, so there is no second number
- `author` — package author
- `description` — optional, one short line (under ~80 characters) saying what the package is for, not how: `description: Neovim, with ripgrep and its plugin config`. `ppm show` prints it as `Description:`, under the package's name, `ppm list --json` has it as `description` (null: none), and the ui shows it when the package's name is hovered
- `depends` — list of package names (resolved across repos in source order). A bare name must be
  found in the package's own source or a lower-priority one, and then means every layer of it, as
  `ppm install <name>` does (anfs/pmm's `core` is the person's layer of core and anfs/core); `<org>/<name>`
  is that layer only. A dependency whose every layer is installed and current (the tracker's
  version is the source's) is left as it is: not linked again, no hooks; `-r` installs it again,
  and one layer missing or outdated installs the name whole
- No `depends` key if package has no dependencies
- `categories` — list of groups the package belongs to (`categories: [ai]`). Only metadata:
  names, layering and `depends:` never see it, and packages stay flat under `packages/`. A name
  is in a category when any of its layers says so, so a user repo can add packages to one.
  `ppm category list` lists the categories, `ppm list --categories=ai` the layers in one, and `ppm install @ai`
  (or `remove`) expands to its bare names, skipping those whose `platforms` exclude this machine.
- `meta` — free-form map that ppm never reads, for other packages to read. `ai/*` agent packages
  declare `meta: {agent: <skills-cli-id>}` (one id or a list), which `psm` targets, and beside it
  `skills: {user: <folder>, project: <folder>}`, where the harness reads skills (psm and wsm link
  a source's skills there; "psm: skills"). A package whose
  command reads secrets declares them as `meta: {fnox: {wrap: {<command>: [<VAR>...]}}}`, which
  anfs/fnox reads from every installed layer to wrap the command (its AGENTS.md, "Declared wraps").
  A package that provides something to another tool says so here too: a vsm backend declares
  `meta: {vsm: {backend: 1password}}` (anfs/1password). **`ppm list --meta <key>`** (a dotted path under
  `meta:`, `vsm.backend`) lists only the packages that declare it, with its value (`VALUE` on a
  terminal, `value` in `--json`: a scalar as it is, a list space-separated, a map as JSON); `--all`
  adds those not installed, as for any list, and `--json` is every one. That is the one query for
  "the packages that provide X to tool Y", from the sources rather than what is installed: vsm's
  onboarding offers its backends with it (`ppm list --all --meta vsm.backend
  --columns=package,value`); agm's harnesses, psm's skill folders, pdm's providers and pmm's
  provisioners can ask it the same way. Two such keys are read by core: `meta: {ui: {plugin:
  <dir>}}`, pages the package adds to anfs/ui (pcm's `plugins:`, the ui's README "Plugins"), and
  `meta: {rpc: true}`, the package's opt-in that `anfs rpc` may run the tools it ships, the
  commands and grants their schema says ("The toolkit API").
  Package metadata goes here rather than in a new top-level key, which makes the package.yml invalid ("The keys ppm reads").

**How the files are placed: `links:`, `files:`, `platforms:`** (`lib/anfs/manifest.sh`; the same
vocabulary in a space's `space.yml`, see wsm). Everything under `home/` is linked file by file,
relative, unless an entry says otherwise:

```yaml
platforms: [macos]                 # the whole package (unchanged)
links:
  - .local/lib/anfs/tools/pcm/                # a directory (a trailing /), as one link
  - {path: .ssh/config.d/99-op.conf, platforms: [macos]}     # only on those platforms
  - {path: .config/mise/conf.d/op.toml, platforms: [linux]}
  - {src: ~/Library/Mobile Documents/x/apex, dest: vaults/apex, platforms: [macos]}  # out of the tree
files:
  - .config/foo/defaults.conf      # copied when missing, never again: then it is yours
  - {path: .config/foo/local.conf, platforms: [debian]}
```

| Entry | Means |
| --- | --- |
| `<dir>/` | the directory as **one link** at the same path: a file added upstream is there after a pull, no reinstall |
| `{path, platforms}` | only on those platforms: a file; a directory without `/` per file; with `/` one link |
| `{src, dest?, platforms?}` | a link at `dest` (default: `src`'s basename) to `src`, relative; `~` and `$NAME`/`${NAME}` expanded (no eval); `src` must be absolute here (a space's may be relative); `missing src` is said, not made. An entry wrong on its own (an unset variable, a relative `src`, a `dest` outside `$HOME`, a link to `/`) is `invalid`: said (`ppm_fail`, `-n` and `ppm show` list it), skipped, the rest of the package installed |
| `files:` `<path>` or `{path, platforms}` | copied (mode kept) when nothing is there, never again; `-n` says `differs` when yours changed; remove leaves it |

- `platforms:` is `macos`, `linux` (any distro), `debian`, `fedora`, matched as the package's own.
  What another platform's entry leaves out is `off` in `ppm install -n`.
- **Refused** (the package is not installed, every error said; the rest of the run goes on): a
  `links:` string without a trailing `/` or a `{path}` without platforms (they say nothing the
  default does not), a path not in `home/`, absolute or with `..`, a trailing `/` on a file, a
  `files:` directory, a directory link inside another, **a platform entry or a `files:` entry
  inside a directory link** (it brings the whole directory), the same path twice, an unknown
  platform or `platforms: []`, a map with both `path` and `src` (or neither, or another key).
  (A `src:` entry wrong on its own is only `invalid`, above.) Checked wherever the manifest is read: `ppm install`
  (and `-n`), `ppm show`.
- **One plan** over the links, the copies and the links out of the tree before anything changes:
  everything in the way is in the one `WARNING! ... would cause conflicts` block. `-f` moves it
  aside (`_backup_file`; a whole directory where a directory link goes, when it holds only this
  package's links); a copy that `differs` is never touched; nothing on the way (a file where a
  directory goes, a link out of `$HOME`, a path through another package's directory link, a
  directory holding another package's links) is ever cleared.
- **`replaces: [<name> | <source>/<name>]`**: files that moved here from another package. A live
  link in the way (the plan's `other`) that is that package's link of the same path is taken over
  with no `-f` (`-n`: `replace`, "<source>/<name>'s, which this package replaces") and the path
  comes off that package's tracker (`_pkg_replaces`, installer.sh; install.sh's `stow_base` too).
  Any other package's link stays in the way. The first was `anfs-work`, from anfs-dev/dev to
  anfs/anfs (anfs-7834); no package replaces one today.
- The tracker's `files` are the links made, a directory link as one path; `links:` holds the links
  out of the tree (`{dest, src}`); copies are not recorded. All three join `_PPM_SKIP_FILE`.
- Each tool says which entry kinds it takes (`_ANFS_MF_KINDS`); ppm and wsm take all of them.

Software a package needs is declared, not installed from hooks:

```yaml
platforms: [macos]          # optional: macos, linux, debian, fedora; omit = every platform

brew: [tmux, bat]           # list: every platform
cask: [claude-code]         # Homebrew casks install on Linux too; GUI apps need a map (below)

system:                     # distro package manager
  debian: [nfs-kernel-server]
  fedora: [nfs-utils]         # keys are platform() values: debian, fedora (or linux for any distro)

# a map picks per platform: exact platform first, then "linux" on any distro
brew:
  macos: [podman, podman-compose]
system:
  linux: [podman, podman-compose]
cask:
  macos: [ghostty]          # GUI apps: macOS only
```

- A tap-qualified name (`brew: {macos: [openai/tools/tart]}`) is installed from that tap, and
  ppm runs `brew trust <tap>` first: declaring it is the decision to trust the tap, and Homebrew
  otherwise refuses the formula's dependencies from the same tap.
- `ppm install` refuses packages whose `platforms` exclude this machine (`ppm install repo/` and `@category` skip them), then installs what is missing in one batch per manager before any hook runs: system packages (one sudo prompt), brew formulas, casks (on macOS and Linux). Only the Homebrew owner installs brew/cask; other users get the command to ask for.
- A `system` map with entries for other distros but not this one (and no `linux` key) is an error.
- Mise tools: link `home/.config/mise/conf.d/<tool>.toml`; after linking, ppm runs `mise install` for the tools named in the toml files the run's layers actually linked (`PPM_MISE_TOMLS`): a toml another platform's entry leaves out (anfs/1password's Linux-only `op.toml` on macOS) or that a higher layer replaced is not read. mise is **not core's** (anfs-k61py): the common package `anfs/mise` (extensions) brings it and its shell activation, so a package that ships a mise toml `depends: [mise]`; without mise ppm links the package and says which tools were not installed and how to get mise.
- Trackers record the formulas/casks ppm installed (`installed_deps`). `ppm remove` uninstalls them when no other installed package recorded or declares them. System packages are never removed, but under a package root, where ppm records the ones it installed and removes them with the last package declaring them ("The package root").
- **`ppm remove -n`** (anfs-zcfzt; `_remove_plan`, `_remove_layer_plan`): the plan, nothing
  changed: remover's own decisions in its order (keep, refuse, remove; the layers planned so far
  count as gone, nothing is written), then per layer its links (`unlink`), its remove hooks, each
  formula and cask that goes (ppm installed it, nobody else asks) or stays (who asks for it, or
  not ppm's), the mise tools that stay (ppm never uninstalls them) and the backups it restores;
  last, what brew's autoremove would take after it (brew's own `brew uninstall --dry-run`). Without
  `-y` the same plan comes before the question; `ppm prune -n` prints it for what nobody asks for,
  and `stm remove -n` and `pcm remove -n` run it for what they let go of.
- **brew's autoremove is off for every brew ppm runs** (`HOMEBREW_NO_AUTOREMOVE=1`, `platform.sh`,
  its hooks' brew included): after `brew uninstall`, and in the periodic cleanup a `brew install` or
  `upgrade` runs, it takes formulae ppm never planned (a remove of anfs/dev took libgit2 and
  libiconv with bats-core). A remove that uninstalled formulae names what it would take, as a
  notice (`brew autoremove would take: ...`), and leaves it to `brew autoremove`.
  `ANFS_PPM_BREW_AUTOREMOVE=true` (ppm.env) leaves it to brew. brew's install cleanup (old versions of
  what it installs or upgrades, its cache) is brew's and stays on (`HOMEBREW_NO_INSTALL_CLEANUP`).
- **A remove is put back by `ppm install`**: the run ends with the line (`To put it back: ppm
  install [--by <claim>] <layers>`); the links come back, and the software they declare (what the
  remove uninstalled is missing again, so it is installed and recorded); what brew autoremoved is
  a formula's dependency, so it comes back with it. Not: a version the source has moved past, and
  under `-f` the claims of others.
- **`ppm upgrade [-n] [--greedy] [--system] [pkg...]`** (`lib/ppm/upgrade.sh`, units/ppm/01-upgrade)
  brings what the installed packages brought in up to date; install never upgrades. With names,
  those layers and their installed dependencies; none, every installed layer a source still has.
  In order: layers whose source version is newer (`ppm list`'s outdated) are installed again
  through `cmd_install` with no claim (`_PPM_CLAIM=""`: `by:` unchanged); the declared formulas and
  casks `brew outdated --json=v2` lists (a tap's formula by its own name), one `brew upgrade --yes
  --formula|--cask` each (Homebrew's owner only: a non-owner's are `skipped`, a note names the
  owner; pinned ones are a `pinned` line, not counted; `--greedy` is brew's); the tools in the mise
  tomls the layers linked (`$HOME/<rel>` resolves to the package's file) that `mise outdated
  --json` lists, one `mise upgrade` (no `--bump`: a toml's exact version never moves); each
  layer's upgrade hook (below); `--system`: the whole host (`apt-get upgrade`, `dnf upgrade`,
  sudo; nothing on macOS). What is still outdated after a batch (asked again) is `failed`. What
  waits is what the lists say (units/ppm/02-software): the packages are `ppm list`'s
  (`_list_status`, `outdated`), the software `ppm software list`'s (`_software_collect` in
  `lib/ppm/software.sh`, the one function that computes its rows: `outdated`; `pinned` is said, not
  upgraded; a hook row `unknown` runs). **`-n` is those two lists**: `ppm list --status=outdated`'s
  rows, then `ppm software list --status=outdated`'s (and its `pinned` ones), each printed through
  `anfs_table` with that list's own declaration (headers on a terminal, tab-separated piped, a
  blank line between); a hook that runs every time and `--system`'s whole host are notes. `-n
  --json` is one object, `{"packages": [...], "software": [...]}`, each array exactly that list's
  `--json` rows (`[]` when nothing waits). `-n` asks only `brew list --versions`, `brew outdated`
  (`HOMEBREW_NO_AUTO_UPDATE=1`), `mise ls --json`, `mise outdated`, `upgrade_check` and `apt list
  --upgradable`: no pull, no `brew update`, no run lock; a run pulls stale sources and
  runs the daily `brew update` first, as install does. A run's output is 06's A (`<n> packages checked:
  upgrading <k>`, a line per thing, `upgraded 5.6.1 → 5.7.0 (brew, anfs/podman)`, a summary,
  `next: ppm upgrade -v <pkg>` on failure; exit 1 when anything waiting was not upgraded). Each
  thing upgraded is recorded in the trackers of the layers that declare it, `upgraded.<kind>.<name>:
  {version, at}` (kind `brew`, `cask`, `mise`, `hook`), which `meta_mark_installed` keeps and
  `ppm show` prints (`Upgraded:`).
- **A package its source renames** (lib/ppm/rename.sh, anfs-mku3m: anfs/anfs is anfs/core,
  anfs/anfs-temp anfs/agents): the directory moves (`git mv packages/<old> packages/<new>`) and the
  old name stays a stub, `meta: {renamed: <new>}` and `depends: [<new>]`, nothing else, for a
  release or more. An older ppm upgrades through the stub as through any package (the new one comes
  in as its dependency; the old links dangle into the moved directory, the link plan's `replace`).
  This ppm's tidy (`ppm upgrade`'s first step, `ppm __tidy`) folds an installed old name into the
  new one with no hook: the tracker moves (or merges into the new one's: `by`, `files`, `links`,
  `installed_deps`), its `dep:<old>` claims, the claims, callback registrations, backups and stack
  records follow, and the old links are made again into the new package (`renamed` line). Another
  organisation's layer of the old name (a person's `packages/anfs`) is folded once its own source
  renames it; till then a `waits` line says how. A formula its tap renames (`formula_renames.json`;
  `brew update` moves the keg) is renamed in the trackers' `installed_deps` (`_tidy_formulas`). A
  stub is removed in a later release, when no supported ppm needs it.
- **`ppm software list`** (`ls`; `lib/ppm/software.sh`, units/ppm/02-software): the software the
  installed layers bring in, one row per thing (keys in "Lists and --json"). The same read-only
  questions as `upgrade -n`, plus `dpkg-query`/`rpm` for system packages; while completion runs
  it (`anfs_list_completing`) nothing is asked about what waits, and what is installed is `unknown`.
  A formula declared by an alias (`openssl`, brew's `openssl@3`) is asked for by that name and
  matched in brew's answers (`PPM_SW_ALIAS`). An `upgrade_check` line whose `<from>` is its `<to>`
  is `current`.
- `-c` skips all of this, like hooks.

### The keys ppm reads (and no others)

ppm owns `version`, `author`, `title` (the package's name for a person, "1Password": what onboarding's choices show; optional), `description`, `depends`, `platforms`, `categories`, `brew`, `cask`, `system`, `meta`, `onboard`,
`links`, `files` and `replaces` (`PPM_CORE_KEYS` in `packages.sh`). **Any other top-level key makes the
package.yml invalid** (`_pkg_key_errors`): `unknown key '<key>': not a key ppm reads (put metadata
under meta:)`, the package is not installed, and `ppm show` lists it under the manifest's errors.
Metadata for other tools goes under `meta:`; a typo is caught rather than silently ignored.
(ppm's "declared resources", a top-level key another package's `ppm_resource_<key>` handler
implemented, were removed in anfs/ppm 0.17.0 (anfs-d0jy): no package in any source used one. wsm
declared spaces that way once; anything that is not a package is a source's top-level directory
with a tool, not a package.yml key.)

Libraries a package links into `~/.local/lib/ppm.d/<package>/` are **re-sourced as soon as
they are linked** (`_reload_stowed_libs`), so `ppm install <thing that depends on them>` gets
their functions (a hook helper, a contributed command) in that same run rather than needing a second one.

Load order: ppm's own `lib/ppm/*.sh`, then `lib/ppm.d/*/*.sh` (by package, then file), so a
contributed lib is sourced after ppm's own and *can* redefine core functions. Don't: a
redefinition silently wins over ppm core with no way to tell.

### install.sh Hooks

```bash
pre_install()      # runs before stow
install_macos()    # OS-specific install (brew)
install_linux()    # OS-specific install (apt)
post_install()     # runs after stow + OS install
pre_remove()       # runs before unstow
remove_macos()     # OS-specific removal
remove_linux()     # OS-specific removal
post_remove()      # runs after unstow
upgrade_macos()    # ppm upgrade: what only this package's code brings up to date (a vendor
upgrade_linux()    #   installer); upgrade() when there is no OS one. None: ppm upgrade leaves it
upgrade_check()    # optional, read-only: "<thing> <from> <to>" per thing upgrade would change
install_check()    # optional, read-only: one line per change post_install would make beyond the
                   #   package's files (a stack, another package): `ppm install -n` shows each
```

**The install check** (`install_check`): a post_install that changes the machine beyond the
package's own files says so in the plan (core's rule: every change is shown). ppm calls it for
`ppm install -n`, in a subshell with install.sh sourced, and shows each line it prints as a `hook`
line under the package's links. It must change nothing. anfs/agents is the first: the agents
layer's stack and packages it would install.

**The upgrade hook** (`ppm upgrade`, above): ppm runs `upgrade_<os>`, else `upgrade`, once per
layer, in a subshell with install.sh sourced, its output in the run's log. With `upgrade_check`,
ppm calls it for `-n` and before a run, runs the hook only when it lists something, and calls it
again after: a thing it still lists is `failed`, the rest `upgraded <from> → <to>` and recorded
(`upgraded.hook.<thing>`). `upgrade_check` must change nothing (it is all `-n` runs); a non-zero
exit means it could not tell, and the hook then runs. Without `upgrade_check` the hook runs on
every `ppm upgrade` and its line is `ran` (or `failed`, its exit). anfs/herdr is the first:
herdr-core's vendor installer for the newest release (`latest.json`).

Hooks are for imperative work (services, generated config, vendor installers). Software a package needs is declared in `package.yml` (`brew`, `cask`, `system`) and installed by ppm before the hooks run.

Available functions packages can call from their hooks:
- `debug "message"` — log debug info (visible with `--debug` flag)
- `user_message "message"` — queue a message for the user (displayed after install completes). Supports `\n` for line breaks. Auto-prefixed with `[repo/package]`.
- `user_notice "message"` — `user_message` for a change to this machine outside the package (systemd's linger): said under `-q` too, where notes are not (`stm install` runs ppm with `-q`; anfs-bfq9).
- `ppm_fail "message"` — signal a non-fatal install failure. Prints to stderr immediately and queues for end-of-run summary. Caller should `return` after calling.
- `_system_sudo "<what>" ["<message>"]` — obtain sudo for a hook that needs root. Returns 0 with the credential cache primed, so the real command can use `sudo -n` and never block an unattended install; on failure it `ppm_fail`s with `<message>` (default: the system-package wording) and returns 1. `ppm_login_shell` uses it to write `/etc/shells`. Call it right before the command that needs root, not once up front: **every `brew` command resets sudo's cached credentials** (Homebrew's `brew.sh` runs `sudo --reset-timestamp`), so a cache primed before the brew phase is gone by the time hooks run. With no terminal it uses `SUDO_ASKPASS` (`sudo -A`) when that is set, as Homebrew's own scripts do; that is how the macOS round trip runs unattended. `anfs implode --all` authenticates the same way right before Homebrew's uninstaller.
- `ppm_login_shell <name> <path>` — make `<path>` the login shell for the shell package `<name>`
  (`bash`, `zsh`), only when `<name>` is `ANFS_PPM_LOGIN_SHELL` (below, Shell Integration).
- `anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" <function> [--on <callback>...]` — call from
  `post_install` to hear about every later run (below).
- `ppm_dirs_missing <dir>...`, `ppm_dirs_made <dir>...`, `ppm_prune_dirs <dir>...` (dirs relative
  to `$HOME`) — the directories ppm made (`$ANFS_PPM_STATE_HOME/dirs`). Linking records each directory
  it had to make, and removing a package removes those its links sat in once they are empty
  (deepest first, up the parents); implode, every one left. Never one that was there before, one
  that holds anything, or an XDG base directory (`~/.config`, `~/.local/{bin,lib,share,state}`,
  `~/.cache`). A hook that makes its own: `made=$(ppm_dirs_missing <dir>)` before, `ppm_dirs_made
  $made` after, `ppm_prune_dirs <dir>` in its remove hook (anfs/podman's systemd wants directory;
  anfs-ii85).

### Post-run Callbacks

A package that reacts to *other* packages coming and going registers a function defined in its
own `install.sh`:

```bash
post_install() { anfs_callback_register ppm "$_PPM_CURRENT_PACKAGE" psm_ppm_changed; }
psm_ppm_changed() { local callback="$1"; shift; ... "$@" ... }   # package.installed | package.removed
```

- Once a `ppm install` or `ppm remove` has finished everything (hooks, trackers, `mise install`),
  ppm invokes the `package.installed` or `package.removed` callbacks (`_ppm_callback_invoke`): it calls each
  registered function once with the callback and every `repo/pkg` that run installed (dependencies
  included) or removed. `--on package.removed` (or `package.installed`) narrows a registration to
  one. The registering package is in the list of the run that
  installs it, so that first callback can do the setup `post_install` would otherwise do.
- It runs like a hook: a subshell with the package's `install.sh` sourced and
  `_PPM_CURRENT_PACKAGE` set to the registering package. A failing callback is `ppm_fail`ed and the
  others still run.
- Registrations live in `~/.local/state/anfs/callbacks/ppm.yml`, keyed by `repo/pkg`. Removing
  the package drops its entry (`anfs_callback_unregister`), so it is never called about its own
  removal and needs no `post_remove` for it.
- Not called with `-c`, and `-r`'s internal remove is not a removal.
- For a removal, the package directory normally still exists, so the callback can read the
  removed packages' `package.yml`. It is gone only if its repo was removed first.
- `anfs/psm` uses this to sync skills when an agent package (`meta.agent`) is installed (its
  recorded skills linked into the new harness's folder, npx's added for the new agent), and to
  unlink them (`psm agent rm`) when one is removed. psm records the agent ids the installed
  packages declare (`$ANFS_PSM_STATE_HOME/agents`, at each callback that reads them), so a removed
  package whose `package.yml` is gone is compared with it: only an agent recorded and declared by
  no installed package now is said (`<id>: no installed package declares this agent now ...;
  unlink its skills with: psm agent rm <id>`). Every npx remove either makes is scoped with `-a`
  (`anfs_skill_remove`). `anfs/wsm` does the same for the spaces'
  skills (`wsm_ppm_changed`: `wsm skill install`, `wsm __agents_rm`). Both read the ids with
  `anfs_skill_package_agents` (`lib/anfs/skill.sh`).

The mechanism is not ppm's: it is `lib/anfs/callbacks.sh`, shared by every tool that invokes
callbacks, and packages call it directly. What ppm keeps is how a handler is run
(`ppm_callback_run`: a function of the package's `install.sh`), keyed on the tool name.

### Callbacks Between Tools (lib/anfs/callbacks.sh)

A tool **invokes callbacks** by calling `anfs_callback_invoke <tool> <callback> <arg>...` at the end of a
command; a **listener** is whatever registered a handler with that tool. The tool knows nothing
about its listeners. A callback is named for its moment, `<thing>.<verb>ed`, as the event logged for it is (`package.installed`): synchronous, on this machine, never sent.
These run in separate processes; the in-shell hooks of an rc (`anfs_hook_add`/`anfs_hook_run`) are a
different thing.

```bash
anfs_callback_register   <tool> <name> <handler> [--on <callback>...]   # add or replace <name>'s
anfs_callback_unregister <tool> <name>
anfs_callback_invoke     <tool> <callback> <arg>...  # call <tool>'s listeners of <callback>
anfs_callback_list       [tool]                    # tool, name, ok|stale, handler, callbacks
anfs_callback_file       <tool>                    # the registrations file
```

- The library owns the registrations: `$ANFS_STATE_HOME/callbacks/<tool>.yml`, one file per
  invoking tool, keyed by name: `name: handler` for one that hears every callback,
  `name: {handler: ..., on: [callback, ...]}` for one registered with `--on`, which hears only those. They are anfs's and not the tool's because a registration belongs
  to the listener: it lasts as long as the listener is installed. A tool's own implode deletes
  that tool's state and leaves its listeners installed, so it must not drop them. A listener
  unregisters in its `post_remove`; `anfs implode --all` clears what is left.
- By default a handler is a command line, run as `<handler> <callback> <arg>...`. A tool whose
  handlers are something else defines `<tool>_callback_run` (ppm does).
- Each handler runs in a subshell. One that fails is reported (`anfs_warn`) and the rest still
  run; one whose command is no longer on PATH is skipped and shows as `stale`.
- **Who invokes:** ppm (`package.installed`/`package.removed`, with the packages) and wsm
  (`_wsm_callback_invoke`: `space.installed` with the spaces that became installed,
  `space.removed` with the ones removed, by id: `lgat` for a source's root space,
  `lgat/tech/web`, no trailing `/`). wsm's are tied to the outcome, not the command: `wsm create`
  invokes `space.installed` for a space it installs, a re-install of what is installed invokes
  nothing, `--dry-run` invokes nothing, and `implode` invokes `space.removed` for every space.
  anfs (`anfs upgrade`, "Updates": `upgrade.started` before its steps, a handler's failure
  stopping it, then `upgrade.completed`, `upgrade.failed` or `upgrade.rolled-back`, each with the
  run's id; `_ANFS_CALLBACK_FAILED` is how many handlers failed). psm, pcm and pmm invoke none yet:
  add a callback when there is a listener.
- A package that listens to another tool registers from its own `install.sh` (stack's
  `obsidian`, for `ovm`):

  ```bash
  post_install() { anfs_callback_register wsm "$_PPM_CURRENT_PACKAGE" "ovm space apply --callback"; }
  post_remove()  { anfs_callback_unregister wsm "$_PPM_CURRENT_PACKAGE"; }
  ```
- `anfs callback list [pattern...]` (anfs/tool's, a developer's) lists them. It invokes nothing; run the invoking command with `-d`.

### Lists and --json (lib/anfs/table.sh)

Every list a tool prints goes through `anfs_table`: the tool adds rows (`anfs_row <field>...`)
and the library picks the form. A command whose output is one table declares its columns once,
and calls `anfs_table` with no arguments (`:key`: in `--json` only, after the headed ones):

```bash
cli_cmd "device list" "…" --table "DEVICE:device STATUS:status TAGS:tags[] :serial"
cmd_device_list() { { anfs_row "$name" "$status" "$tags" "$serial"; ... } | anfs_table; }
```

`anfs_table "<HEADERS>" "<keys>"` is only for a command that prints several tables (a status
screen).

A list whose rows may be of several kinds (dsm item list: items, and `--kind unit|feature|decision`)
declares each other kind's columns beside its own, `--table-kind <kind>=<columns>` (repeatable):
the declaration is every kind's keys (the filters, the schema's rows, `x-anfs-kinds` each kind's
for a client's models), and the command picks one at run time with `cli_table_as <kind>
[<what>]` before it prints (a filter on a key the kind lacks: 64; the kind's own columns and
sort unless given). A kind is data, never a tool's own table code.

**Every such list takes the same flags, and no tool writes its own filter, glob, match or
sort** (cli.sh and table.sh have the detail):

- `[pattern...]`: shell globs over the first column, any of them; only when the command declares
  no `--arg` (in `CLI_PATTERNS`). One ending in `/` is everything under it (`rws/` is `rws/*`).
- `--<key>=<globs>` for every key (a list key by its singular too: `--category`): a comma list,
  any of its plain globs and none of its `!<glob>` ones (anfs-2fev4: `--status '!installed'`;
  `\!` a literal `!`), in patterns too; flags, and a flag given twice, AND; case-insensitive; a
  field's value or its cell, a list key's items, and a `<org>/<name>`'s name too (in
  `CLI_FILTER`). A list that declares `:meta{}` (the resource's `meta:` as JSON: ppm's) takes any
  other `--<name>` as a filter on `meta.<name>` (dotted: `--ui.plugin`); a `<name>` no row's
  `meta:` has is an unknown option (64), so a typo never selects.
- **An action selects as its list does** (anfs-2fev4): one on several objects (install, remove,
  push...) declares `--selects "<list> [flags]"` (ppm install's `"package list --all"`, remove's
  `"package list --status=!-"`), takes that list's filter flags, and calls `cli_select "$@"`:
  names alone are as given (the tool's own lookup); a pattern, `<org>/` or a filter runs the list
  and selects its rows (`CLI_SELECTED`, `CLI_SELECT_WIDE`), whose plan the tool shows and asks
  unless `-y`. Nothing selected is 69. Stacks stay the named, reviewed selections.
- `--sort=k1,-k2` (version-aware, case-insensitive, stable) and `--columns=k1,k2` (every form).
- A list's defaults are the person's settings (anfs-0dy7o), one pair per list:
  `<PREFIX>_<COMMAND>_SORT` and `_COLUMNS`, the tool's settings prefix (`ANFS`, `ANFS_<TOOL>`) and
  the command as declared, the implicit noun off, upper case, `_` between words
  (`ANFS_SOURCE_LIST_SORT`, `ANFS_WIM_LIST_COLUMNS`), their values the flags'. Set once with
  `<tool> config set NAME=value` (its keys checked), or in the environment, which wins; the
  line's flag beats both, `--sort=` or `--columns=` the command's own for one run. A key the list
  lacks is one warning naming the setting, then the command's own order: a typo never breaks a
  list. The sort's holds in every form and pages as `--sort` does (the cursor carries its keys);
  the columns' is the aligned and piped forms only: `--json` keeps every key (a program reads
  them). Completion's runs take neither. No tool declares them: cli.sh's "A LIST'S SETTINGS"
  names them, and `config list` shows one when it is set.
- Pages, as SQL pages them (anfs-2osq0): no default limit (all the rows); `--limit N` and `--after
  <cursor>` (a page's `next_cursor`: opaque, the list's order and the last row's values of it and
  its id, so a page is stable while rows come and go). Paged, `--json` is `{"rows": [...],
  "next_cursor": "..."}` (`next_cursor` only when there are more); else `next:` on stderr. A key
  named `limit` or `after` has no filter flag; `--after` is the cursor everywhere, no command's
  own (`event ls` pages by id: anfs-2osq0).
- A list read from an index pushes the filters and the page into its query: `anfs_list_filters`
  (the parsed filters: key, column, values), its WHERE with bound parameters, then
  `anfs_list_filtered` or `anfs_list_paged <next>` so anfs_table does not do them again, and
  `_ANFS_LIST_ORDER` (the key of its ORDER BY) so a page anfs_table makes has the same cursor
  (dsm item list and dsm search).
- Reserved keys: sort, columns, json, help, yes, debug, trace, interactive. An `--opt` named like
  a key is refused at load (64); an unknown key flag, or key in `--sort`/`--columns`, at run time
  (64, listing the keys).
- A list whose `--json` is the records as written (`events ls`, `interaction ls`) filters them
  with `anfs_list_match`.
- Completion offers the flags, the keys and the values, from
  `~/.cache/anfs/lists/<tool>/<command>.tsv` (written by every unfiltered run, mode 600); a stale
  cache makes completion run a command named `list` (at most 2 s, `_ANFS_LIST_COMPLETING=1`;
  a slow list checks `anfs_list_completing` and skips its slow part).
- zsh: a tool with a list is `noglob <tool>` (`anfs.zsh`, from its completion script's
  `# anfs: noglob`); bash: quote patterns.
- `registry.bats` checks that every `list` and `<group> list` declares `--table`.

| When | Form |
| --- | --- |
| stdout is a terminal | headers, then the rows, columns aligned |
| piped | the rows, tab-separated, no header |
| `--json` | a JSON array of objects, one per row |

- Cells are the same on a terminal and piped: an empty field is `-`, a path at or under `$HOME`
  starts with `~`. JSON has the raw values: the whole path, `null` for an empty field, a string
  for everything else (a version or an id that looks like a number stays a string). A key
  declared with `[]` (`provides[]`) is a list: its items shown separated by spaces, and an array
  in JSON. `#` is a number (`AHEAD:ahead#`: `2`, not `"2"`) and `?` a boolean (`true`, `yes`, `1`;
  `false`, `no`, `0`), in JSON only, as `anfs_result` and detail.sh type theirs; a value not of the
  type is exit 70. Everywhere else the key is its name (`--ahead=0`, `--sort=-ahead`).
- `--json` is an option `cli.sh` gives every tool, taken anywhere on the line up to a `--`. It is
  not passed on to a tool this one runs. `anfs_result k v ...` is what a command that changes
  something did, one line `{"result":{...}}` of its JSON Lines ("Messages, Debugging and the
  Log"), typed by the key's end: `k?` a boolean, `k#` a number, `k[]` a list (items one per line),
  else a string; empty is `null`. In a list or a `--detail text` view it is the object alone. `anfs_json_on` asks whether `--json` was given.
- **A tool reads another tool's list with `--json`, never by column.** stack's ovm reads
  `wsm ls --json`; `agm job` reads `wsm repo ls`; the round trips read `ppm list --json`, `pmm list
  --json`, `pmm image list --json`, `pmm network list --json` and `psm ls --json`. Keys may be added to a list; renaming or
  removing one breaks its readers. The piped form is for a person's own pipes. There is no
  special flag for another tool's benefit: `pcm list --names` is gone (an address is `pmm list`'s
  `address`).
- A detail view (one thing: `show`, `info`, a one-object `status`) is not a table: it goes
  through `lib/anfs/detail.sh` ("Detail views and --json", below).
- `anfs_sorted` sorts rows by a leading key field and drops it: a list by name whose first column
  is `<org>/<name>` keeps a name's rows (the winner, then what it shadows) together.

**Every list has one shape, in one vocabulary**, so whoever reads one tool's lists reads them
all (anfs-tq2dn, decided 2026-12-21). The vocabulary is configuration, not code: one file,
`~/.config/anfs/columns.yml` (shipped by anfs/core, `packages/core/home/.config/anfs/`), lists
every word a header may be. A list may use only its words; a new word, or a list that needs one,
is a change to that file. No list is exempt:

1. **The first column names what a row is**, one singular word of the file. A list of
   resources starts with their kind (`kinds:`: `PACKAGE`, `CONTAINER`, `MACHINE`, `IMAGE`,
   `NETWORK`, `SKILL`, `SPACE`, `REPOSITORY`, `SOURCE`, `ISO`, `STACK`, `PERSON`, `DEVICE`,
   `REPORT`, `RELEASE`); any other list with its rows' noun (`rows:`: `ITEM`, `UNIT`, `QUESTION`,
   `NOTICE`, `DECISION`, `DOCUMENT`, `REPO`, `SERVICE`, `CHECK`, `STAGE`, `ENTRY`, `FILE`,
   `SNAPSHOT`, `SETTING`...). Never a field's name (`ID`, `NAME`, `PATH`, `DATE`) nor a sign
   (`#`, `P`): `dsm item list` is `ITEM`, its key `id`.
2. **A resource carries its source in the first column**, as `<org>/<name>`; there is no
   separate `SOURCE` column. Its JSON key is the kind in lower case (`container`, `skill`,
   `report`), the qualified value.
3. **The lifecycle column is `STATE` or `STATUS`, whichever the record calls it**, in the second
   column where a list has one: `STATUS` (key `status`) for ppm's, psm's, pcm's and the others'
   records, `STATE` (key `state`) for dsm's, whose items, questions, units and notices say
   `state:`. Never `NOTE`; no list is renamed to match another tool's.
4. **Common columns use the same word everywhere** (`DATE`, `TITLE`, `UNIT`, `KIND`, `PATH`,
   `VERSION`, `FROM`, `DETAIL`...), the file's (`columns:`); a word of two is joined by `_`
   (`STEPS_LEFT`). Before adding one, look for the word that says it already.
5. **`local` is a reserved name**: the tool's own config directory, the implicit origin
   pcm and pmm have (and `iso`'s catalog, for `~/.config/anfs/isos.yml`). `anfs organization create`
   refuses it as an organisation's name (64). psm has no `local` source and no local directory: a skill is developed in a source
   (`~/.config/anfs/tools/psm/*.yml` configs are gone; plan catalog/03-skills).
6. **What has no resource has no source**: a machine made by `pmm run`, a network made with
   `network create`, a build whose resource is gone. Its first column is its plain name (`web1`);
   a defined one is `anfs/web1`, and a shadowed resource's row is its own `<org>/<name>`.

The rule changes headers, not keys: a header names the column for a person, the key is the
interface (`DOCUMENT:path`, `MATCH:ref`). `lib/anfs/tool.sh`'s `anfs_tool_columns` is the check:
`registry.bats` holds every list in core's tools to it, and `anfs tool validate` (its `columns` row)
any package's, in any source. A column a person does not need can be in `--json` only: name
more keys than headers (`psm list`'s `config` and `repo`, `iso catalog ls`'s `catalog`).

The keys, which are the interface:

| Command | Keys |
| --- | --- |
| `<tool> git history list [NAME]` (every tool's: lib/anfs/git.sh) | `commit` (the short sha), `date` (the commit's, `%cs`), `author`, `subject`, `records` (a list: the tool's records the commit changed, in the order git lists its files), then the tool's own (ppm's and stm's `versions`, a list aligned with `records`: each one's version at the commit, `-` for none, and `was`, its parent's), `sha`, `time` (epoch), `trailers` (an object: each trailer's key, its values in order, `{}` for none), `files` (a list: the paths in its scope) (the last four `--json` only) |
| `<tool> git diff`, `<tool> git status` | `record`, `status` (`added`, `changed`, `removed`: a resource is added or removed with its manifest; status's `new`: untracked or added), `note`, `files` (diff: how many; status: a list of the paths) (`files` `--json` only); `ppm git diff`: `package` (`<org>/<name>`), `status` (`install`, `by hand`, `gone`), `note`, `source`, `files` |
| `ppm package list` (typed `ppm list`: what is installed, by default; `--all`, a pattern or a filter: every package; `--json`: every package, always. `--status=installed,outdated,gone`: what is installed; an installed package no source has is listed too) | `package` (`<org>/<name>`), `status` (`installed`, `outdated`: the source's `package.yml` version is newer; `failed`: its install hooks failed, its tracker's `failed:` says why, and the next install does it again; `gone`: installed, and no source has the package any more; null: not installed), `version` (the installed one, else the source's), `latest` (the source's version, what `ppm upgrade` installs; null: gone), `description` (package.yml's; null: none), `categories` (a list: package.yml's `categories:`), `by` (a list: who asked, Records; `[]` when not installed), `value` (with `--meta <key>`: the package's `meta.<key>`, and only the packages that declare it; null otherwise), `title` (package.yml's `title:`, a person's name for the package; null: none) (the last five `--json` only, or `--columns`; `--meta` shows `VALUE`) |
| `ppm software list` (`--greedy`: casks that update themselves count, brew's) | `software` (the formula, cask or mise tool as the package declares it, a tap's formula by its own name; a hook's thing as `upgrade_check` names it; the package's `<org>/<name>` for a hook with no check, or whose check lists nothing), `status` (`current`; `outdated`: a newer version waits, `ppm upgrade` brings it; `missing`: declared, not installed; `pinned`: a newer formula waits and `brew pin` holds it; `unknown`: its manager could not be asked, a hook without `upgrade_check` or whose check failed, or while completion runs), `kind` (`brew`, `cask`, `mise`, `hook`, `system`: a distro package, Linux only, shown, never upgraded but by `--system`), `version` (installed; null: missing), `latest` (null: missing or unknown), `packages` (a list: the installed layers that declare it), `by_ppm` (`true`: ppm installed it, its tracker's `installed_deps`, every mise tool and hook thing; null: it was there before, or a system package) (the last `--json` only) |
| `pcm container list` (typed `pcm list`; `-a`: in a project, the catalog too) | `container` (`<org>/<name>`; a project's `<project>/<service>`), `status` (`running`, `stopped`, either with `, shadowed`, or `shadowed`; null: never started), `version`, `from` (`source/<alias>`, `local`, or a project's file, as `pmm list`'s; `--columns`/`--json` only); `description`, `upstream`, `license`, `url`, `memory`, `toolkit` (from `container.yml`; `--json` only) |
| `pcm ps` (`-a` as `pcm list`'s) | `name` (the service's name; a project's `<project>/<service>`), `status` (podman's: `Up 2 hours (healthy)`), `service` (the compose service; a one-off's container name), `image`, `ports` (a list: `127.0.0.1:5432->5432/tcp`), `from` (as `pcm list`'s; another project's: `project`); `container` (podman's name), `oneoff` (`true`; null) (the last two `--json` only) |
| `pcm snapshot list` | `name`, `status` (`active`: the one the service runs from; null) |
| `pcm container upgrade -n` (typed `pcm upgrade -n`; `--json`: `{"services": [the rows]}`, with one container `"steps"` too: upgrade_check's lines) | `container`, `status` (`current`, `minor`: a newer tag in the pinned major, `major`: a newer major every dependent allows, `blocked`: the newest major is outside a dependent's `requires:` range, `unknown`: the registry could not be asked or the tag is no version), `pinned` (what runs: local.env over the schema), `target` (what `pcm upgrade` installs: the newest tag every dependent allows; null: none), `next` (the newest major; null), `source` (the schema's default: the source's pin), `source_behind` (boolean: the source's pin is older than `pinned` or `target`), `variable`, `image`, `latest` (the newest in the pinned major), `dependents` (a list), `blocked_by` (a list: `<dependent>:<range>`), `support` (`supported`, `ended`, `unknown`; null: endoflife.date has no such product), `product`, `cycle`, `eol` (a date, `true` or `false`, as endoflife.date says) (`variable` on, and `support` aside, `--json` only) |
| `pmm machine list` (typed `pmm list`; `-a`: in a project, every machine, not only the project's) | `machine` (`<org>/<name>`; the plain name: run from an image, or the resource is gone; `<project>/<name>`: a project's), `status` (`running`, `stopped`, `defined`, `shadowed`, `orphan`: a project's whose pmm.yml is gone, moved or no longer has it, `running, orphan`, `renamed`: a project's made under its pre-0.5 name, which its next `up` adopts, `running, renamed`), `image`, `address`, `from` (`source/<alias>`, `local`, or a project's pmm.yml, its whole path; null: run from an image, or the resource is gone) |
| `pmm image list` | `image` (`<org>/<name>`; the plain name: the resource is gone), `status` (`built`, `stale`, `unbuilt`, `shadowed`), `arch` (null: not built), `built` (when), `held` (a list: `web1`, `web1@s1`); `key`, `disk` (a tart build: its VM's name), `backend`, `user`, `sshkey`, `tested` (true when this build passed `image test`) (`--columns`/`--json` only) |
| `pmm network list` | `network` (`<org>/<name>`; the plain name: made with `network create`, or the resource is gone), `status` (`active`, `inactive`, `missing`, `defined`, `shadowed`), `kind`, `subnet` (a bridged network: its bridge), `machines` (comma-separated) |
| `psm skill list` (typed `psm list`) | `skill` (the address as recorded, canonical: `<source>/<name>`, `owner/repo`, `owner/repo:<name>`), `status` (`ok`, `partial`, `missing`, `replaced`, `moved`: its skill is elsewhere now, `psm apply` links it; `missing src`, `waiting`, `unknown`; with `--all` also null: a source's skill not installed, and `shadowed`), `how` (`link`, `npx`), `by` (`manual`, `stack:<org>/<stack>`, comma-separated), `name`, `path` (the skill's directory as last linked, or the npx repo), `asked` (a list: the addresses it was asked for by), `ref` (a link: the source's commit; npx: its version; null: unknown) (the last four `--json` only) |
| `psm show <skill>` | `psm list`'s keys for one recorded skill (`by` and `asked` lists), then `links` (a list of objects: `path`, each place it is linked at, and `state`: `ok`, `missing`, `wrong`, `in the way`, `missing src`) and `skill_md` (its SKILL.md as written; null: none) |
| `vrm release definition list` | `release` (`<org>/<name>`), `version` (`release.yml`'s), `parts` (a list: the parts' names, in order), `path` (its `release.yml`), `shadowed` (a boolean: a higher-priority source has the name) (the last two `--json` only) |
| `wsm space list` (typed `wsm list`) | `space` (the id: `lgat`, `lgat/tech/web`), `state` (`ok`, `not installed`, `incomplete`, `stale`, `invalid`, `not in the source`: wsm ls's STATE), `harness` (the `coordinator` lease's holder's kind, live, expired or dead; null: none), `lease_summary` and `next_summary` (the LEASE and NEXT cells), `status` (`ok`, `partial`, `not in the source`, `invalid`: space.yml refused (a key of the old shape or a dropped one, `links:` among them), the note its first error; null: not installed), `dir` (null: not installed), `note` (`2 missing, 1 leftover`: the counts of `missing`, `wrong`, `in the way` and `leftover`, then `coordinator outdated`; then `no id`, `invalid id`, `duplicate id (also <space>)`), `missing`, `wrong`, `in_the_way`, `leftover` (counts, `--json` only), `id` (the space's `id:`; null: none), `coordinator` (the policy `wsm install` recorded against space.yml's: `ok`, `outdated`; null: no id), `coordinator_kind` and `coordinator_holder` (the live holder of the `coordinator` lease: its kind, and `{kind, session, pid}`; null: free, expired or dead), `lease` (`{state, last, kind}`: `live`, `expired` or `dead`, its last renewal, its holder's kind; null: never held or free), `next` (the commands that fix the row, `; `-separated; null: none) and `reason` (theirs, `; `-separated); `wsm list <id> --json` adds `files` (`[{file, status}]`), `links` (`[{dest, src, status}]`: `ok`, `missing`, `missing src`, `wrong`, `in the way`, `invalid`), `containers` and `machines` (the names as written); every row has `file` (its space.yml; `""` vanished), `parent` (the nearest space above it; null at a root), `stamp` (its space.yml's git blob hash: a reader caches on it; null vanished), `sources` (the sources it works on, its `source:` entries, by path: `{source, name, dir, status}`, `dir` the source's clone, `status` the link's; `{}` none: how agm's guard finds them) and `sections` (what other tools read of its space.yml: every block but wsm's, by package, as written, documents merged: `psm`, `dsm` (`stores`, `notices`), `pcm`, `pmm`, `agm` (`coordinator`, `routes`, `hooks`, `mcp`), `anfsd` (`approvals`, `access`, `routes`, `post_merge`, `dispatcher`), `rsm`, `cxm`, `hrm` and any other block, each absent when the file has none; `{}` none: a tool reads `.sections.<its package>`, never the file, anfs-860hm, anfs-98gdy); `wsm show --json` has `parent`, `stamp` and `sections` too |
| `wsm space show <space>` (typed `wsm show`) | `wsm list <id> --json`'s keys for one space (`space`, `state`, `status`, `dir`, `note`, `id`, `coordinator`, `next`, `reason`, `parent`, `stamp`, `sections`; not a prefix: `files`, `links`), then `skills` (`wsm skill list`'s rows for it: `skill`, `status`, `repo`, `name`), `repos` (`wsm repo list`'s: `repository`, `status`, `url`, `ahead`, `path`, `dir`, `name`; wsm 0.23.0: no `roles` or `policy`, the other tools' keys), `merged` (its policy, `coordinator` (`agm.coordinator`) and `anfs` (`wsm.anfs`), merged: lib/anfs/layers.sh's object: `values`, `provenance` (each value's path: its layer, `default` (wsm's), `machine` (`ANFS_WSM_ANFS`) or `space` (space.yml)), `layers` (`name`, `label`, `file`)), `settings` (its settings, `wsm:`, merged down the spaces the same way: each value's layer `default` (wsm's), `machine` (`ANFS_WSM_ON_ENTER`), a space's id, or `override` (`ANFS_WSM_ON_ENTER_OVERRIDE`)), `recorded` (an installed space's coordinator policy as `wsm install` recorded it, against that policy: `what` (`coordinator`, `anfs`), `recorded` (null: nothing), `wanted` (what the policy asks now; differing: `coordinator outdated`)) and `space_yml` (its space.yml as written); anfs-ui's space page reads it |
| `wsm skill list` | `skill` (`<space id>/<name>`; `<space id>/*` for a whole remote repo), `status` (`ok`, `partial`, `missing`, `waiting`: no agent yet, `*`; a linked one `replaced`, `missing src`; null: the space is not installed), `repo` (as the CLI is given it: a path resolved; a linked skill's address), `space`, `name` (the last three `--json` only) |
| `wsm skill show <space>/<name>` | One declared skill: `skill`, `status` (`wsm skill list`'s), `how` (`link`: a source's skill; `npx`: the skills CLI's copy), `space`, `repo`, `name`, `path` (its directory: the source's skill, npx's copy in the space, else a local path's own; null: none yet), `links` (a list of objects: `path`, each place in the space it is linked or copied to, and `state`; none while the space is not installed), `skill_md` (its SKILL.md as written; null: none) |
| `wsm repo list` | `repository` (`<space id>/<path>`), `status` (a clone's state, below; `missing`, `not a repo`, `not installed`, `no path`, `invalid`), `url`, `ahead`, `space`, `path`, `dir` (the clone's path; null while its space is not installed), `name` (how the other tools name it: `name:`, default the URL's last part), `source`, `source_dir` (a `source:` entry's) (the last seven `--json` only; `role` is gone, anfs-98gdy) |
| `stm list` | `stack` (`<org>/<name>`), `status` (`installed`; `partial`: a record whose resources are not all there; null: not installed), `version` (the source's stack.yml) |
| `stm show <stack>` | `kind` (`stacks`, then the resource kinds in install order), `resource`, `declared` (the manifest's `status:`, null when none), `actual` (the tool's word: `installed`, `running`, `stopped`, `partial`; null: not there), `from` (the stack that brought it in) |
| `anfs catalog list [kind...]` | `kind` (a resource kind of the register), `id` (`<org>/<name>`; a nested kind's its path, the root space `<org>`), `status` (`ok`; `refused`: two of its organisation's sources define it, or its manifest cannot be read), `source`, `description`, `organization`, `name`, `categories`, `provider`, `path`, `error`, `spec` (the manifest as JSON: a Markdown one's front matter, an entries kind's entry), `implementations` (`{<folder>: [<file>...]}`) |
| `anfs kind list` | `kind` (its name: a source's folder, or a document store's word), `type` (its class: `resource`, `record`; `class` is a word the SDKs keep), `noun`, `tool`, `manifest` (null for a record type), `package` (`core` for core's, else the declaring package), `flags` (`installed`, `nested`, `entries`) |
| `anfs source list` | `source` (its id, `<org>/<label>`), `status` (a clone's state, below; `local`: not a git repo; `missing`), `branch` (null: detached, or not a clone), `ahead`, `behind` (commits HEAD lacks that its upstream has; both as of the last fetch, numbers, as `source show`'s, null: no upstream or not a clone), `fetched_ago` (`3h ago`; null: never known), `resolve`, `priority` (its organisation's), then `--json` only (and `--columns`): `url` (the clone's `origin`; a linked source's target; the list's URL when it is not cloned), `layer` (`default`, `org`, `machine`), `organization`, `origin`, `clone` (a boolean), `ui` (a boolean, its organisation's), `provides` (a list), `upstream` (`origin/main`), `fetched` (ISO 8601 UTC: git's FETCH_HEAD, or `source pull`'s last clone or pull, the later), `path` (the source's directory), `ref` (null: none). The terminal's columns are where each stands, in 80 columns; the long values are `anfs source show`'s. `--fetch` fetches every clone first (linked ones too; with patterns, those they match), all at once, and pulls nothing: a fetch that fails is a warning (`<source>: fetch failed: <git's line>`) and exit 1, the list still printed. It is a flag of the read commands, not a verb: `source pull` pulls (moves the branch, skips a dirty clone, never drops a commit: "Syncing a source"), a fetch moves only the remote-tracking refs, so it is safe on a working copy |
| `anfs source push`, `wsm repo push` | `source` / `repository` (as the tool's list names it), `status` (`pushed N`, `pushed N (uncommitted changes left)`, `up to date`, `no upstream`, `detached`, `rejected`, `not cloned`; `-n`: `would push N`), `branch`, `upstream` (null: none), `commits` (ahead of the upstream), `error` (git's first error line when rejected) (the last two `--json` only). Exit 1 when one was not pushed (`up to date` is not a failure). `lib/anfs/repo.sh`'s `anfs_repo_push_cli` is both commands: names (resolved before anything is pushed) or `--all` (every one ahead), neither is a usage error that lists the ones ahead. A push a pre-push hook refused is `rejected`, never pushed again |
| `iso list [pattern...] [--status=…]` (the store; the same columns as `iso catalog list`) | `iso` (`<source>/<id>`, as `ppm list`'s `package`: the id whose entry names the file, its source the catalog whose entry counts, `local` for yours; one row for each that does; else the one it was fetched for, from `<file>.id`, or one whose `file:` template it fits; null: none), `architecture` (the entry's, else what the file name says; null: neither), `version` (null: an entry with none), `status` (`verified`: its sum recorded; `unverified`; `outdated`: a release its entry has moved on from; `unlisted`: no entry names it; `unknown`: a catalog cannot be read; `partial`: a download not finished), `file`, `size` (bytes in JSON) |
| `iso catalog list [--status S] [--missing]` (the catalog) | `iso` (`<source>/<id>`: the entry's id, one namespace across catalogs, and the source whose catalog defines it; `local`: yours), `status` (`present`, `missing`, `unverified`: there, with no recorded sum; `invalid`: the entry's file name is missing or has a `/`; `unresolved`: a product no `iso catalog pull` has found a release of), `architecture` (one row per entry and architecture; a product's pinned releases a row each too), `version` (the release: a product's newest found, a pinned one, a fixed entry's `version:`), `file`, `size` (bytes in JSON), `name`, `catalog` (the `isos.yml` that defines the entry) |
| `iso source ls` | `source` (`local`: yours, `~/.config/anfs/isos.yml`, first; then each source's id, in priority order), `catalog` (the file), `entries` (how many), `status` (`ok`, `unreadable`: not a list of entries with ids, so they count for nothing; `none yet`: yours before `iso catalog create`) |
| `iso catalog pull` | `iso`, `status` (`new`, `updated`, `same`, `failed`: the last release found is kept), `architecture`, `version`, `was` (the version before; null: unchanged or new), `file` |
| `anfs callback list` | `tool`, `listener`, `status`, `handler`, `on` (the callbacks it hears, comma-separated; null: every one) |
| `<tool> config list` | `name`, `value` (the effective value; null: empty), `from` (`env`, `local`, `shipped`, `default`), `file` (the file it is from; the shipped one for `default`; null for `env`); with `anfs config list --all` a leading `tool` |
| `wsm id create` | `space`, `status` (`new`, `kept`, `invalid id`, `not written`), `id` |
| `wsm event ls`, `anfs event ls` | `--json` is not this table's array: the event lines as stored, one per line; the rows' keys are `event`, `subject`, `space`, `by`, and for the filters and `--columns` `host`, `type`, `actor`, `domain`, `severity`, `source` |
| `<tool> validate ...`, `anfs validate`, `anfs tool validate` | `thing`, `rule` (anfs tool validate's: `package.yml`, `description`, `tests`, `libraries`, `settings`, `completion`, `errors`, `stack-blind`, `calls`, `claims`, `commit`, `dry-run`, `help-levels`, `help-time`, `command-help`, `help-width`, `unknown-command`, `json`, `list-width`, `detail`, `detail-json`, `detail-text`, `validate`, `kinds`, `keeps`, `onboard`, `columns`, `anfs.min`, `color`; a script: `tool`), `status` (`ok`, `fail`, `warn`, `skip`), `detail`, `file`, `line`, `field`, `fix`, `tool` (the last five `--json` only; null: none) |
| `anfs bus status` | `service` (`nats`, `jetstream`, `anfsd`, `shipper`, `dispatch`, `harness <name>`, `linger`), `status` (`ok`, `fail`, `stopped`, `not installed`, `lag`, `off`), `detail` |
| `agm session ls --headless` | `run` (the run id's last 8), `status` (the state, and a failure's or rejection's reason: `failed (timeout)`), `rule`, `space` (the path), `harness`, `job` (null: `job: none`), `age` (since submitted), `id` (the whole run id), `state`, `reason` (the last three `--json` only) |
| `agm route ls` | `rule`, `status` (`ok`, `invalid`, `disabled`, `unenforced`, `partial`), `space`, `on` (`report.created package=anfs/* to=file`), `harness`, `reason` (why it is invalid), `job` (its name template), `space_id` (the last three `--json` only) |
| `pmm ps` (`-a` as `pmm list`'s) | `name` (a project's: `<project>/<name>`), `arch`, `backend`, `pid`, `ssh`, `from` (as `pmm list`'s) |
| `pmm snapshot list` | `name`, `build` (the build key it is on; null for a tart snapshot) |

A clone's state (`anfs_repo_status` in `lib/anfs/repo.sh`, for `anfs source list` and `wsm repo list`): `clean`, `dirty`
(uncommitted or untracked changes), `unpushed` (commits its upstream lacks, as of the last fetch;
nothing is fetched), `no upstream` (a branch that tracks none, or a detached HEAD), or `dirty, `
followed by either of the last two. `ahead` is the count of unpushed commits, `behind` of the
upstream's commits HEAD lacks (null: no upstream, or not a clone). A behind clone is not a state
of its own: the status says what you can act on here, `behind` what `source pull` would bring.
`anfs_repo_state` reads all of it with one `git --no-optional-locks status --porcelain=v2
--branch` (nothing written, not even the index).

On a terminal (not piped, not `--json`, colour on: log.sh's `anfs_color_on`) `anfs_table` colors a `STATUS` cell
that needs attention, by its first word, from the one map (units/cli/06-ux-review's C2): red what
failed (`failed`, `invalid`, `missing`, `rejected`, `dirty`), yellow what needs attention
(`outdated`, `stale`, `partial`, `unpushed`, `pending`, `blocked`, `no upstream`, `detached`,
`gone`, `orphan`); what is fine is not coloured. The map is `_anfs_tone` in `table.sh`; a state
added there is colored in every list. Also only on a terminal:

- **A list fits the terminal**: when the rows are wider, the flexible column (the last, unless it
  is the first or `STATUS`; `_ANFS_TABLE_FLEX=<HEADER>` names another) is cut with `…`. Piped and
  `--json` are whole.
- **An empty declared list says so**, on stderr: `ppm: no packages` (`... match` with a pattern
  or filter); a list sets `_ANFS_TABLE_EMPTY` (the words) and `_ANFS_TABLE_EMPTY_NEXT` (a `next:`
  line) for its own (`ppm list`: `no packages installed`, `next: ppm list --all`).
- A list of a person's things shows what they have, and `--all` what they could have (`ppm
  list`; units/cli/06's L5); `--json` stays every row, for its readers.
- **A list follows the directory** with `ANFS_SCOPE=directory` (anfs.env; default `all`;
  anfs-xt1ee): inside an organisation's folder (`<spaces>/lgat` or below, or a source checkout of
  it) `psm ls`, `pcm ls` and `ppm list` list only that organisation's, `--json` too, and say so
  in one line on stderr (`lgat (from the current directory); --all for every organisation`; not
  under `--json` or `-q`). `--all`, or an organisation named on the line, wins: where a list
  takes one, the directory only fills its default. wsm follows the **active space** (anfs-pdmzq;
  the consumers' glossary), not the organisation: its lists and its actions on several spaces'
  things given no SPEC take the current directory's space and the spaces below it (`cnfs/technical and
  below (from the current directory); --space all for every space`), `--space SPACES` replacing
  it (a comma list of spaces as wsm names them, `all` every space: a reserved name, core's
  `reserved-names` `name` lines; on a list it is the filter flag of its `space` key, taken as the
  active space; `--all` is `repo push`'s every-one-ahead); one function, wsm's `_active_space`
  (packages/wsm/README.md, "The active space"). **Only the command typed follows it**:
  `cli_dispatch` exports `ANFS_SCOPE_RUN` (the run's first tool's pid), and a tool another tool
  runs lists everything; a program that is not a tool passes `--all` (wsm: `--space all`).
  `lib/anfs/scope.sh`: `anfs_scope_at [dir]` (the organisation and space a directory is in, from
  events.sh's lookup, the one wsm uses) and `anfs_scope_org <all>` (what a list scopes to, and its
  line, kept at default verbosity: without it a list gives no sign it is part of one). What a bare
  name was taken as (`anfs/marketing (from the current directory)`) is `anfs_scope_note`'s, said
  only with `-v` (`ANFS_VERBOSE`) or `-n` (cli.sh's `_ANFS_DRY_RUN`, set where a command declares
  `-n`): a command that changes things is silent when it succeeds (anfs-u4xd4). pcm scopes by the
  organisation of a container's source until containers are scoped themselves (anfs-4s9vo).

### A tool's records in git: the git group (lib/anfs/git.sh)

Every tool has a `git` group, from cli.sh as it has `--json` (`cli_standard` declares it;
`lib/anfs/git.sh` is sourced on first use; anfs-0iq1y), on its own records only:

```
<tool> git history list [NAME] [--rev REV] [--trailer KEY[=VALUE]]... [--since T] [--until T]
<tool> git history show <commit>
<tool> git diff [BASE..HEAD]
<tool> git status
<tool> git check <hook> [arg...]
```

- **The scope is the files its kinds declare** (the kinds register, `ANFS_KIND_FILES`: a kind's
  `files:`, the ownership check's declarations, anfs-860hm), else a resource kind's folder
  (`packages/<name>/...`; a nested kind's directories; an entries kind's one file). A tool that
  keeps no kind prints nothing (`--json`: `[]`) and exits 0. A record is a resource's name, a
  record kind's file name without its extensions, or what `CLI_GIT_RECORD_MATCH[<kind>]` (an ERE)
  matches in it (dsm's item id).
- **One git call a command** (`log`, `show`, `diff`, `status`), never one a record or a commit;
  the paths are mapped to records in awk. ppm's and stm's versions are two `git cat-file`s for
  every commit's manifests (`anfs_git_blob_versions`: the blobs' names, then each blob once).
- `--repo DIR` (default the current directory's repository); a tool's `cli_git_repo` resolves it
  instead (ppm's: a source's name too). `diff`'s range is git's merge-base diff, `BASE..HEAD` or
  `BASE...HEAD` alike; none: the default branch`...HEAD`.
- Lists through table.sh (every filter, `--json`, `--sort`), `show` through detail.sh; every
  command is `--grant read` in the toolkit API (`<tool>.git.history.list`, ...). A group may hold
  a group (`git history`): cli.sh's `_cli_find` walks down to the command.
- **The tool's hooks** (functions, each optional; `lib/anfs/git.sh`'s header has their contracts):
  `cli_git_history_cells` (history's own columns, declared in `CLI_GIT_COLUMNS` before
  `cli_standard`: ppm's and stm's `VERSION`, `anfs_git_version_cells`), `cli_git_show_summary`
  (a record's summary: the version's change, `anfs_git_version_summary`), `cli_git_diff_needs`
  (what each changed record needs, its table `CLI_GIT_DIFF_TABLE`: ppm's install, by hand, gone,
  which was `ppm changed`; pcm's down and up of a running container), `cli_git_diff_end`,
  `cli_git_repo` (given the command and its arguments), `cli_git_show_records` (records besides
  its files': the items a commit's trailers name), `cli_git_history_list` (the whole history list,
  the tool's own, its table `CLI_GIT_HISTORY_TABLE` and help `CLI_GIT_HISTORY_HELP`: dsm's, the
  commits of a store's repos and the items each names, which was `dsm commits`), and
  `cli_git_check_<hook>` (its check at a git hook but pre-commit, which is core's: its kinds'
  `validate --staged`; rows through `anfs_finding`; listed in its package.yml, `meta: {git:
  {checks: [commit-msg]}}`, which the hook runner reads: "Git hooks"). `dsm item log create` is no git
  command: it writes a line in an item's log.
- `--at <rev>` (the records as at a commit) is each read's own, where a tool has it (`dsm item list
  --at`, `dsm document list --kind unit --at`).

### Is it right: the validate group (lib/anfs/validate.sh)

Every tool has the validate family, from cli.sh as it has `git` (`cli_standard` declares it;
`lib/anfs/validate.sh` is sourced on first use; anfs-g2buy; the order anfs-gptfs Q23 b: the noun
first, as every command), read-only:

```
<tool> <noun> validate [name...] [--staged|--at REV] [--repo DIR]   # per kind it keeps; the first's: <tool> validate
<tool> config validate                                     # its settings: core's rules, no code of its
<tool> installation validate [name...]                        # what it put on this machine, where it does
anfs validate                                              # every installed tool's config and installation
```

- **One output.** `THING RULE STATUS DETAIL`, STATUS `ok`, `warn`, `fail` or `skip`; `--json`
  every row with `file`, `line`, `field`, `fix` and `tool` too (null when none). On a terminal the
  rows not ok (`-a`: every one), then the counts (`anfs_summary`) and the first fix (`next:`);
  piped, every row and nothing else. Exit 0, 1 on a `fail` (`--strict`: a `warn` too); 0 through the
  toolkit API (`ANFS_RPC`), the rows say it. Never writes; `<noun> validate` is static (no network,
  no secret, no running service).
- **A tool supplies rules as functions**, as for the git group: `cli_validate_<noun> [name...]`
  (none: every one), `cli_validate_installed [name...]`, `cli_validate_config` (rows after core's),
  each a row per finding through `anfs_finding <thing> <rule> <status> <detail> [file=] [line=]
  [field=] [fix=]`. A subject with no function is a `skip` row ("no rules for a <noun> yet"). The
  nouns are the kinds the tool keeps (the kinds register; a kind's noun, its name when it has none)
  and `CLI_VALIDATE_KINDS`'s (anfs tool's `tool`); `installed` where the tool has its function or a
  kind it installs (`installed: true`). `CLI_VALIDATE_HELP`, `CLI_VALIDATE_ARG`,
  `CLI_VALIDATE_EXAMPLES` (by noun) say more. The first kind's noun is the tool's `CLI_NOUN`, so its
  `validate` is typed without it (`ppm validate pcm` is `ppm package validate pcm`, the method
  `ppm.package.validate`); a tool whose `validate` is its whole domain's (`dsm validate`, `wim
  validate`, `anfs validate`, `anfs tool validate`: anfs-gptfs Q27, no noun) has its first kind's
  declared in full (`dsm item validate`), and a tool that declares a kind's `validate` itself (wsm's
  `space validate`) keeps its own.
- **`config validate`** is core's, for every tool with a shipped `<tool>.env`: a name in
  `<tool>.local.env` the file does not declare (a typo, a setting gone; fix `<tool> config remove`)
  and one of the tool's prefix set in the environment (over its files; fix `unset`) warn. Never a
  value.
- **`--staged`** (the hook runner's, at pre-commit: `<tool> git check pre-commit` runs it for each
  kind): the records git's index changes, checked out of the index into a temp tree and validated
  there (`anfs_git_tree`, `lib/anfs/git.sh`); a row's path is the repository's. Names and
  `--staged`: one or the other.
- **`--at REV`** (the release gate's): the records as a commit holds them (`git archive` into a
  temp tree), every one or those named; a commit the repository has not fails.
- **`anfs validate`** runs anfs's own `config validate` and `installation validate` (in-process),
  then `config validate` and `installation validate --json` of ppm, stm and every
  installed tool on cli.sh (in parallel, through their commands, never their files), each row its
  `tool`; a tool without the family's `config validate` is a `skip`.
  anfs's other subjects (`CLI_VALIDATE_KINDS`): `anfs event validate [spec-or-file...]` (the log
  against the event spec, `anfsd validate` the engine: "Events"), `anfs source validate [dir...]`
  (core's repository rules on a checkout: layering, ownership, calls, where the repo declares
  them: "Git hooks"); `anfs installation validate [source|dir...]`, each source's git hooks path.
- `ppm validate` (a package's manifest, layer and no cycle in depends; given a directory,
  its manifest's rows alone), `ppm installation validate` (every installed package's links: was `ppm
  check`) and `anfs tool validate` (the standard: was `anfs tool check`) are its first.

### Detail views and --json (lib/anfs/detail.sh)

A command that prints one thing (`show`, `info`, a `status` of one object) goes through
`detail.sh`, as a list goes through `anfs_table`: it declares its keys once, adds fields and
lists, and the library prints the text, or with `--json` the object, from the same calls. No tool
prints a detail view another way, and no tool writes a JSON branch for one.

```bash
cli_cmd show "A package" --arg package --detail-json array \
  --detail "package:Name status description categories[] brew[name,by_ppm?] upgraded[name,version] by[]:Requested_by"
cmd_show() {
  anfs_field package "$repo/$name"                 # Name: anfs/pcm          "package": "anfs/pcm"
  anfs_field status "$word" "v$have"               # Status: outdated (v0.4.3)  "status": "outdated"
  anfs_items --header categories "${cats[@]}"      # in the header: Categories: / - ai
  anfs_entry brew jq "not installed by ppm: kept on remove" by_ppm=false
  anfs_entry upgraded jq "" version=1.7.1
  anfs_items by "${by[@]}"                         # a section: blank line, Requested by: / - manual
  anfs_detail                                      # print it (several: once each, then anfs_detail_end)
}
```

- **The declaration** (`--detail`, `detail.sh` has the detail): `<key><shape>[:<Label>]` each.
  Shapes: none, one value; `?` a boolean; `#` a number (`ahead#`: `2` in the JSON, not `"2"`);
  `[]` a list of strings; `[name,fact,flag?]` a list of
  objects (the item under the first key, then its facts); `{}` an object, its members declared
  as `<key>.<member>` after it, or none (a map: whatever the command adds). The label is the
  key in sentence case unless given (`_` a space); `-` is `--json` only. A key added that is not
  declared is exit 70. A library whose tests run `cmd_show` directly declares with
  `anfs_detail_declare <command> "<keys>" [array]` (ppm's `PPM_SHOW_DETAIL`).
- `--detail-json array`: the command can show several things (a glob, a name in two sources):
  `--json` is always an array. `--detail-json records`: the text goes through the library, the
  JSON is the records as written (the command's own). `--detail text`: exempt, a document as
  written, a check whose answer is its exit code.
- **The field functions**: `anfs_field [--text T] <key> <value> [<note>]`, `anfs_items [--header]
  [--none REASON] <key> <item>...`, `anfs_entry [--text T] <key> <value> [<note> [fact=v]...]`,
  `anfs_group <key>` … `anfs_group_end`, `anfs_block <key> <text> [--yaml|--json]`, each with
  `--label L`; then `anfs_detail` (and `anfs_detail_end` after several).
- `registry.bats` checks that every core `show`, `info` and non-table `status` declares
  `--detail`; `anfs tool validate` holds every tool to it (`detail`, `detail-json`, `detail-text`).

**The text** (the rules `ppm show` set):

1. **The header** first: one value per line, `Label: value`, no padding to a column, no blank
   line. The first is the thing, `Name:` everywhere (its JSON key the kind, as a list's first
   column: `package`, `container`, `machine`). `Status:` holds the word the list gives (06's L8).
2. **Whatever can hold several values is a list**, however many it holds: `Label:` alone, then
   `  - <item>` each. Never a repeated label, a continuation line, or values on one line.
3. **Sections**: after the header each list, group, block, or a field added after one, follows
   a blank line. An empty one is not printed. A group's members are indented two.
4. **An exception is marked on its item**: `  - jq  (not installed by ppm: kept on remove)`. What
   is normal has no note. A note is made from facts, which are the JSON's (`by_ppm`), never the
   note's words.
5. **Values** as in lists: at or under `$HOME` with `~`; an empty field left out (not `-`);
   `Status:`'s word coloured by `_anfs_tone` on a terminal, never piped.
6. **A raw block** (a record's YAML, commands to run by hand): `Label:`, its lines indented two.
   The exception, for what the tool does not own the shape of.
7. **Several things**: one after the other, a blank line between.

**The JSON**: one object per thing (an array with `--detail-json array`); every declared key in
it, in the declared order; a value a string (a `?` key `true`/`false`), `null` when not given, a
list an array (`[]`), an object `{}`; paths whole; a block a string, or with `--yaml` the value.
**A show's keys are its list's keys, plus more**, so a ui that has the row reads the same keys
in the detail. Nothing but the JSON on stdout (06's A5); `-q` changes nothing.

| Command | Keys |
| --- | --- |
| `ppm show` (an array: a name in several sources is each; a directory, a checkout's package) | `ppm list`'s `package`, `status` (null: not installed), `version` (the installed one, else the source's), `description`, `categories`, `by`, `title` (package.yml's, null when none); then `source_version` (package.yml's: the text's Version), `installed_version`, `config_only` (boolean), `dependencies`, `platforms`, `scripts` (meta.scripts), `kinds` (`[{name, type, noun, tool, manifest}]`: meta.kinds, the defaults filled in; `type` its class, a word the SDKs keep), `questions` (--json only: onboard's, as written), `brew` and `cask` (`[{name, by_ppm, declared}]`: `by_ppm` false is `(not installed by ppm: kept on remove)`, `declared` false `(no longer declared)`; `by_ppm` null when not installed), `system`, `placed` (`[{path, kind: link\|copy, platforms, state, target}]`), `manifest_errors`, `upgraded` (`[{name, version, manager, at}]`), `stowed`, `files` (`--files`: the package's own, `home/...`) |
| `pcm show` | `pcm list`'s `container`, `status` (the list's word: `running`, `stopped`, `, shadowed`; null: none of this resource's containers; the text says the name's state, `not created`, or `unknown` when podman is unreachable), `version`, `from`, `description`, `upstream`, `license`, `url`, `memory`, `toolkit`; then `path`, `running_from` (the resource the name's containers came from, when not this one), `data` (the volumes directory), `data_size`, `settings` (`local.env`), `state_env`, `shadowed_by`, `also_in`, `images` (`[{image, service}]`), `depends_on` and `used_by` (`[{container, state}]`), `packages` (`container.yml` `depends:`, as written), `env`, `secrets` (names only), `provides`, `ingress` (`{hosts, service, port, proxy}`), `privileges` (`[{name, reason}]`), `mounts` (`[{set, target, read_only, service}]`), `snapshots` (`[{name, active}]`), `oneoffs`, `containers` (`[{name, status, ports}]`), `container_mounts` (`[{container, source, destination, read_only}]`), `declared` (nothing created: `[{service, kind: port\|mount, value}]`) |
| `pmm show` | `pmm list`'s `machine` (as the list names it: `<org>/<name>`, a project's `<project>/<name>`, a run one's plain name), `status`, `image`, `address`, `from`; then `resource` (the directory or pmm.yml; null: none or gone), `size` (`profile` before pmm 0.7), `cpus`, `memory` (null: the default, which the text names), `disk_size`, `gui`, `screen`, `build` (the build key it is on), `arch`, `backend`, `newer_build` (boolean: its image has a newer build), `provisioned`, `vm` (tart), `disk` (qemu), `created`, `volumes` (`host:guest[:ro]`, as written), `ports`, `media`, `provision` (`[{provisioner, path}]`), `networks` (not made yet: the resource's), `interfaces` (`[{network, address, mac}]`: the made ones), `snapshots` |
| `pmm network show` | `pmm network list`'s `network`, `status`, `kind`, `subnet`, `machines` (comma-separated, as the list's); then `resource`, `bridge`, `interface` (bridged), `host`, `dhcp`, `dhcp_from`, `dhcp_to`, `machines_from`, `domain`, `members` (`[{machine, mac, address}]`: the text's Machines) |
| `pmm image show` | `--detail-json records`: `_image_show_json`'s keys, unchanged: `id`, `resource`, `from`, `backend`, `distro`, `arch`, `user`, `answer`, `vars`, `iso` (arch -> `{id, file, state}`), `base`, `provision` (`[{step, image, file, provisioner}]`), `test`, `logs`, `builds` |
| `iso catalog show` | always an array: `iso`, `status`, `architecture`, `version`, `file`, `size`, `name`, `catalog` (catalog list's), `checksum`, `url`, `checksum_url` (lists), `same_file`, `sha256`, `product`, `architectures` (`[{architecture, publisher}]`), `find` (`[{from, match}]`), `releases` (`[{architecture, version, found, file, state, size, sha256}]`); a product none of whose releases is found yet is `unresolved` |
| `anfs source show` | `anfs source list`'s keys (`ahead` and `behind` numbers, as there), then `linked` (boolean: the source's directory is a link to a checkout elsewhere, `install.sh --sources`), `link` (its target; the text's Links to), `changed`, `untracked` (numbers: files), `commit` (`{sha, subject, date}`: the last commit, short sha, the committer's ISO date), `counts` (numbers per kind, null for one it does not provide: one key per kind of `GITSRC_DIRS`, the kinds register's resource kinds (`anfs_gitsrc_env`), declared from that list (`gitsrc_show_detail`) so a new kind cannot go undeclared; each by its manifest (`_gitsrc_count_kind`: a nested kind's at any depth, spaces; an entries kind's entries, isos); the text's Resources). Status's note is `N changed, N untracked` when dirty. `--fetch` fetches it first (as `source list --fetch`); 69 for no such source |
| `agm session show`, `agm message show` | `--detail-json records`: the run's (and an approval's, unhandled work's, a note's) records as written; the text through the library |

### The Command Line (lib/anfs/cli.sh)

Every tool's commands are declared, once, and everything a person meets comes from the
declaration: the usage line, help, the check of what was typed, and tab completion. Nothing about
a command is written twice.

```bash
cli_cmd remove "Down, then delete everything pcm created for it" \
  --opt "-y --yes: Do not ask" \
  --opt "-f --force: Also remove what depends on it" \
  --arg "service..."
cli_group repo "The repositories"
cli_cmd "repo remove" "Remove a repository" --arg "dir"
cli_standard                 # completion and help, last
cli_dispatch "$@"
```

- **A summary's first line stands alone**, under 72 characters: it is all a command list
  (`<tool>`, `<tool> <group>`) and completion show. The lines after it are the command's own
  help (`<tool> <command> -h`): the details, the examples, the statuses. `registry.bats` holds
  every tool to the length.
- A two-word name is a sub-command; its function is `cmd_skills_remove`. A group on its own
  prints its sub-commands. No tool writes its own second-level `case`.
- `cli_group <name> "<summary>" --default <sub>`: an option where the sub-command would be (not
  `-h`/`--help`) goes to `<name> <sub>`, so `<tool> git history -n 5` is `<tool> git history
  list -n 5`; the group alone still prints its sub-commands, and its help says where options go.
- `--opt "-y --yes: help"` is a flag; a word after the names (`--to SPEC`) means it takes a value,
  and the word is its **kind**. `--arg "service..."`, `--arg "[snapshot]"`: `[..]` is optional,
  `...` is one or more, the word is its kind and its param's name in the toolkit API: a word,
  `[a-z][a-z0-9_-]*`, or the declaration is refused at load (64; never `[session|space]` or
  `[-- cmd...]`: say the rest in the argument's help).
- `--passthrough`: options the command does not declare are left for it, in place (`pcm up`,
  `pcm exec`, `pmm shell`: they go on to podman compose, the command or ssh). `-y` and `-i` are never passed on: they are the tool's.
- **The grant and the short form are the verb's**, never the declaration's (below, "The verbs"):
  a `list` is a read and typed `ls` too, a `remove` a write typed `rm`. `--grant-write-if <long>`
  makes a read a write when that option is given (`logs --grant-write-if follow`). `--grant
  terminal`: the command needs a person at a terminal whatever its verb (it signs in), and the
  toolkit API never runs it (77). `--grant read` and `--alias` are left only on commands their
  tool's grammar job has not renamed (`anfs tool validate`'s grammar row fails them). `--stable`: its method in the toolkit API is stable
  (the compatibility policy, "The toolkit API"); without it the method is experimental.
  `--cache store`: a read whose result depends only on the stores it names (its `--store`,
  `--space`, the stores above for `--up`), which a resident server may keep while each store is
  at the version it was read at: its method says `"x-anfs-cache": "store"` (anfsd's cache,
  anfs-klmu0). Declared on `dsm count`, `graph show` and `type show`, and `dsm count`, `question list`, `record list`, `record show` and `record resolve`.
- **Every tool's schema** (lib/anfs/methods.sh, read only when asked): `<tool> __schema` is its
  commands as JSON-RPC methods (OpenRPC's, with each command's grant), `<tool> __argv <words>`
  maps a method's params (JSON on stdin) to the argv, and `<tool> __grant <argv>` answers read,
  write, terminal, unknown or plumbing, with the command. Plumbing: help skips pre-dispatch work for them
  (`cli_wants_help`), and the toolkit API refuses them.
- **The function gets positional arguments as `"$@"` and options in `CLI_OPT`**, keyed by the long
  name without dashes: `${CLI_OPT[yes]:-false}`, `${CLI_OPT[to]:-}`. A repeating value option (`--opt "--link
  REF..."`) holds each value given, one per line; any other takes one, and given twice is a
  usage error (64, `<tool>: --to takes one value, and was given more than once`), as the toolkit
  API refuses an array for it. A command whose code reads several values declares the option
  `...` (registry.bats fails one whose help says it repeats and is not). No command writes a loop
  over its own options.
- Options may come anywhere after the command, up to a `--`. Short flags run together (`-cfr`).
- Before the function runs the line is checked. An unknown option, a missing value, a one-value
  option given twice, too few or too many arguments are refused the same way by every tool, with exit 64:

  ```
  pmm: unknown option '--bogus'
  pmm: usage: pmm image build [-f] [-v] [--arch ARCH] [--console] [--test] <image>...
  ```
- `cli_usage_err "message"` is for what a declaration cannot say (`--to` is required). An unknown
  command exits 64 too.
- One command runs another with `cli_run <command> <args...>`, which gives it its own options and
  makes it the running command (its usage line is what `cli_usage_err` prints), and
  puts the caller's back. Tests run a command the same way.
- `cli_before_command`, if the tool defines it, runs between the line being read and the command.
  ppm uses it (below).
- **Help has four levels** (units/cli/06-ux-review, H), sectioned and coloured in every tool
  (there is no other style): `<tool>` alone is a
  short overview (≤ 15 lines: `CLI_DESCRIPTION`, else package.yml's `description:`; the
  `CLI_COMMON="list install ..."` commands with their summaries, else every name packed);
  `-h` every command in a line and the global flags in one (≤ 40); `--help` and `help` add the
  global flags in full, the topics and `cli_help_epilogue` (≤ 80); `<cmd> -h` its summary,
  usage, arguments and flags (≤ 25); `<cmd> --help` the details, list flags, examples and
  global flags too (≤ 60). Help wraps at the terminal's width, 80 when unknown, at most 100.
  A concept longer than that is a topic: `cli_topic <name> "<summary>"` and a function
  `topic_<name>`, shown by `<tool> help <name>`, listed by `help topics` (pcm's and pmm's are
  `lib/<tool>/topics.sh`: their manuals; `cli_help_epilogue` is a line or two that points
  there). **Help never reads
  the network or changes anything**: a tool that works before `cli_dispatch` (pcm's and pmm's
  pulls, ppm's source check) skips that when `cli_wants_help "$@"`.
- **Errors are short**: an unknown command is one line, the nearest command (`did you mean
  install?`) and `next: <tool> -h`, never the help; a usage error is what is wrong, `usage:
  ...`, and `next: <tool> <cmd> -h` (an unknown list key no longer lists the keys: they are on
  that help).
- `-v, --verbose`, before or after any command, as `-y`: `ANFS_VERBOSE` (exported). A child's
  output (log.sh's `anfs_run`) is shown, indented, not only logged. A command's own `-v` wins
  (`pmm image build -v`); `ppm path -v` became `--all`.
- `-q, --quiet`, the same way: `ANFS_QUIET` (exported). An action's own lines (`anfs_info`,
  `anfs_item` but a failed one, `anfs_summary`, `anfs_next`, ppm's notes) are not printed;
  errors and warnings still go to stderr, and data (a list, `show`, `--json`) still prints.
  `-q` answers no question: only `-y` does.
- `--color=auto|always|never`, before the command (`--color WHEN` too) or anywhere as
  `--color=WHEN`: it beats the environment, and a tool this one runs follows it (cli.sh sets
  `NO_COLOR`/`CLICOLOR_FORCE` for it).
- Every tool also takes `-d`/`--debug`, `--trace` and `--time` (each step's and the command's
  time in ms, on stderr; `ANFS_TIME=1` keeps it on: log.sh) before the command, `--json` anywhere,
  `--version` (the package's `package.yml` version unless the tool sets `CLI_VERSION`), `-h`/
  `--help`, `<command> --help` and `help <command>`.
- **`--commit`, for a command that writes into a source** (anfs-cgaui; `lib/anfs/commit.sh`,
  loaded with cli.sh). The command declares it, `cli_cmd ... --writes-source`, and cli.sh gives it
  `--commit` and `--no-commit` (no short form: `-C` is "change directory" to git, make and tar).
  It records each path it writes, changes or removes in a source, as it does, with `anfs_wrote
  <path>...` (a link is followed to where it leads: a space's `space.yml`), and may name the
  commit, `anfs_commit_message "hrm create acme/jdoe"` (default: the command and its positional
  arguments). Once its function returns 0, cli_dispatch (or `cli_run` as the line's own command,
  a test's) runs `anfs_commit_end`: with `--commit`, or `ANFS_COMMIT=auto` and no `--no-commit`,
  each repository the paths are in gets one commit of those paths only (`git add -A` then `git
  commit --only`: whatever else is staged stays staged), on its current branch, its hooks run,
  `ANFS_COMMIT_TRAILERS`' trailers on it, never pushed, and says `committed <sha> in <repo>`;
  else it says `next: commit it in <repo> (--commit does it)`. Refused, the writes left as they
  are: a repository mid-merge, -rebase, -cherry-pick or -revert, on a detached HEAD, or with one
  of the paths staged already (someone else's change); a warning under `ANFS_COMMIT=auto`, exit 1
  under `--commit`. A failed command commits nothing; a command run by another (`cli_run`) leaves
  its paths to the caller's end, so the caller declares `--writes-source` too. A path in no git
  repository (pmm's local images) is not recorded. `__commits` lists the declared commands;
  `anfs tool validate`'s `commit` row holds a tool to it (below). Adopted by `anfs tool new`, `pmm
  image new`, `hrm create`, `seat` and `unseat`, `ppm file adopt`, `claim` and `release`, `wsm create`,
  `file adopt`, `id create`, `migrate` and `repo move` (not `wsm repo show --new`: it writes into clones);
  `packages/core/tests/commit.bats` is the library's.
- A `cmd_` function nothing declared still runs, with its arguments untouched: plumbing such as
  `psm path`; in a group, only a sub-command named `__<name>` does (`anfs organization __own` is
  `cmd_organization___own`). *Only* `cmd_` functions run, so a tool's internals are never reachable from its
  command line, and a command can never shadow a system binary in package hooks (`install`, `file`).
- A tool whose tests source its libraries directly keeps its declarations in a library file
  (`lib/anfs/tools/pmm/commands.sh`, `lib/anfs/tools/pcm/commands.sh`), so the tests have them too.
- `cli_section "<title>"`: the top-level commands declared after it are listed under that heading
  in help, after the others (anfs's "Tools" and "From packages").
- **A tool with settings calls `anfs_config_declare`** (`lib/anfs/config.sh`) among its
  declarations, before `cli_standard`: that is its `config` group (Configuration). A tool ships
  `<tool>.env` if and only if it declares the group (`registry.bats`); psm has neither.

**The tools as `anfs <kind>`.** anfs declares one command per tool, named for what it manages,
with the tool's name as an alias, and execs the tool with the rest of the line (output, exit status
and all). The list is the kinds register's (anfs-x11ls: `anfs_kind_tools`, `lib/anfs/kinds.sh`):
each tool that owns a resource kind, under its first kind's noun, the kind's summary (`-- <text>`
in core's `kinds`, `summary:` in a package's `meta: kinds`; none: the name, capitalised) its line
in "Tools", core's kinds first, then the installed packages' (`anfs person` is hrm only where
anfs/hrm is installed); a noun or tool name anfs declares itself keeps anfs's command. So a
package that declares a kind is under `anfs <noun>` with no kernel edit. Core's:

| Command | Alias | Runs |
| --- | --- | --- |
| `anfs package` | `anfs ppm` | `ppm` |
| `anfs container` | `anfs pcm` | `pcm` |
| `anfs machine` | `anfs pmm` | `pmm` |
| `anfs skill` | `anfs psm` | `psm` |
| `anfs space` | `anfs wsm` | `wsm` |
| `anfs stack` | `anfs stm` | `stm` |
| `anfs iso` | | `iso` |

- `anfs machine image build debian-13` is `pmm image build debian-13`; `anfs help machine` is
  `pmm help`; `anfs __complete machine ...` is `pmm __complete ...`. They are listed under "Tools"
  in `anfs help`.
- The tool is `~/.local/bin/<tool>` (`ppm`: the installed anfs's own, beside `anfs`), as `stm install` and `anfs source install` run it. One that is not there is
  `pmm is not installed (ppm install anfs/pmm)`, exit 69.
- `sh/10-lib/anfs.sh`'s `anfs` function sends each of the five through the tool's own shell function when
  it has one, so `anfs package cd` and the reload after an install work as `ppm`'s do, and `anfs
  space cd`, `anfs machine cd` as `wsm`'s and `pmm`'s. A global option first (`anfs -d package
  ...`) skips the function and goes to anfs, which still runs the tool.

**Commands from packages: `anfs <name>` runs `anfs-<name>`.** For a name anfs does not declare,
anfs execs the executable `~/.local/bin/anfs-<name>` with the rest of the line. That is the only
seam by which a package adds a command, and it is anfs's alone:

- Nothing is sourced into anfs, so a package cannot redefine anything of anfs's. A declared
  command or alias always wins: no package can ship `anfs-src` or `anfs-package`.
- The executable is a `cli.sh` tool like any other and sets `CLI_TOOL="anfs <name>"`, so its
  messages and usage lines read `anfs bus: ...`. It sources `bash.sh` first like every entry
  point (`bash.bats` checks every `anfs-*` in core's packages; anfs/core checks its own).
- `anfs help` lists them by name under "From packages", read from the file names (no process);
  `anfs help <name>` and `anfs <name> --help` are the executable's own. `anfs __complete <name>
  ...` asks `anfs-<name> __complete ...`; the name itself completes in anfs.
- `-d`, `--trace` and `--json` given to anfs are passed on, to a package's command and a tool alike.
- `anfs <name> cd ...` goes through the shell function: it `cd`s to `anfs <name> path ...`.
- The other tools get no such seam. ppm keeps what is about packages: hook helpers a package links
  into `lib/ppm.d/<package>/` (`anfs/ruby`'s `install_gem`), and no package adds commands there
  (anfs/dev's `ppm container`, `ppm vm` and `ppm user` were the last, deleted in anfs-fzo46).
- anfs/anfsd's `anfs bus`, and anfs/tool's `anfs tool` and `anfs callback` use it (jobs, `anfs work`
  until anfs-x11ls, are agm's `agm job`).

**The verbs** (anfs-gptfs, the command grammar). A command is `<tool> [<noun> [<sub-noun>]] <verb>
[<id>...] [<field>=<value>...]`, and its last word is a verb of core's verbs file,
`lib/anfs/verbs`: one line a verb, its kind (a standard method, `list` `show` `create` `update`
`remove`, or an action), its grant, whether it takes `-n` (it changes the machine: `--changes`),
its inverse, its event's past tense (`<noun>.<past>`), its short form and its scope (standard,
or the one tool whose verb it is), and its meaning. cli.sh reads it at load: a command's grant
is its verb's, and its short form (`ls` list, `rm` remove, `new` create, `set` update, `mv` move,
`cp` copy) is typed beside it in every scope where no command has that name; no tool declares
one. A new verb is added to the file, in core, before a command uses it; first look for one that
means the same (a verb that would mean what one there means is that one). The tool's first kind's
noun is implicit on the command line: dsm sets `CLI_NOUN=record` before its declarations, declares
`cli_cmd "record list"`, and the command is typed `dsm list` (or `dsm record list`), runs `cmd_list`,
and is the method `dsm.record.list`, the noun in full. Another kind's noun is typed: `cli_cmd "item
list"` is `dsm item list`, the method `dsm.item.list`. A resource inside another is a noun of its
own, one deep, its parent the first argument: `cli_cmd "item log create"` is `dsm item log create
<item>`, the method `dsm.item.log.create`.
`anfs tool validate`'s `grammar` row holds a tool to it: the last word a verb (not its short form),
every noun one its package's kinds name, one noun deep (Q28; the git family outside), no
`--alias`, no `--grant read`, a `-n` verb `--changes`, `CLI_NOUN` its first kind's noun, and
every event type its package emits (a literal `anfs_event_log <noun>.<verb>`) a verb's past tense
in `lib/anfs/verbs`.

**The verbs are the same everywhere.** `list` (typed `ls`), `remove` (typed `rm`), `install`,
`show`, `path`, `cd`, `validate`, `implode`, at the top level and in groups (`psm agent list`,
`wsm repo install`, `anfs source remove`, `pcm snapshot remove`, `pmm image list`). `image` is the group for what a
tool's main object runs from, and `pmm image` is the reference for it: besides the shared verbs,
`build`, `test` (boot it and run its test; `validate` only reads the resource), `export` and
`prune`. pcm and pmm keep `up`/`down`/`ps`, the names of what
they wrap, with `stop` as `down`'s alias in both and `ssh` as `pmm shell`'s (pmm's `run` is its own
command: a machine from an image). **pcm and pmm share a command name only where the meaning is the
same** (units/machines/03-cli-parity), with the same syntax, flags and list semantics: `list` is
the resources and their state (`FROM` a default column in pmm's, `--columns` in pcm's); `ps` is what is running, ending in `FROM`;
`exec <thing> [--] <cmd>...` runs a command, `shell <thing> [-- <cmd>...]` logs in (with a command
it is `exec`), `-u USER` in both; `snapshot list|create|remove` and `reset [-y] <thing>
[snapshot]`; a name that is not there is exit 1 (`service 'x' not found (see: pcm list)`, as
pmm's `machine 'x' not found`). What shows what is underneath stays its own tool's: pcm's
`machine` group and `-s` (a compose service), pmm's `image` and `network` groups, `pmm down` has no
`-f` (a machine has no dependents to stop). `logs`, `run`, `provision`, `init` and `network` are
still open (units/machines/04-cli-open).
Options: `-y, --yes` does not ask, `-f, --force` replaces what is in the way, `-n, --dry-run`
says what would happen. **Every command takes `-y`** (cli.sh adds it to each), so a script or the
toolkit API's `yes` never has to know which commands ask; one with nothing to ask ignores it. A
command that asks still declares it, so its help says what `-y` skips. A command asks
(`anfs_confirm`) when it destroys or replaces something, or acts on more than was named (a whole
source, a group, dependents); starting, installing and cloning what was named do not ask. So every
`remove`, `reset`, `prune` and `implode` asks, and so do `install source/` (and ppm's `repo/` and
`@category`), `anfs source install`, a snapshot or an `-o` file that would be replaced, `ppm file release`
`anfs organization remove`, `anfs source remove` and `stm install <stack>` (a stack is a group: it prints the plan, then asks). A tool calling another after it asked, or
unattended (stacks.sh, `anfs source install`, implode), passes `-y`.

**Every command takes `-i, --interactive`** too (cli.sh, as `-y`; `CLI_OPT[interactive]`): after
the options are read and before the argument count is checked, it asks for each positional argument
not given, in order, then each declared value option not given (flags are not asked). The question
is the option's help and its kind (`Where (SPEC):`), or the argument as the usage line writes it
(`<thing>:`, `[snapshot]:`); a kind's `complete_<kind>` candidates are listed first (up to 20), and
a lone one is the default. Enter leaves an optional one out; a required argument is asked again; a
`...` argument is asked once and split on spaces. The answers go into `CLI_POS` and `CLI_OPT` as if
typed. `-i` with no terminal exits 77; `-i -y` is a usage error (64). `cli_run` does not pass it
on: a command that runs another passes `-i` itself, and only when it was given one. Without `-i`
nothing asks for a missing value: it is a usage error, as before. Tests pipe the answers in with
`_ANFS_TEST_TERMINAL=1`, which makes stdin count as a terminal for `-i`.

A tool's main kind is at its top level (`psm list`, `pcm list`, `pmm list`; anfs's is the
stack, `stm list`), never in a group
of its own name; a group is for another kind of thing the tool manages, a singular noun (`psm agent`,
`wsm repo`, `pmm image`, `pmm network`). The same kind takes the same group name in every tool:
`repo` is where a tool's repositories are listed and installed.

**ppm's options are its commands' own**, like every tool's: `ppm install -f pkg` or
`ppm install pkg -f`, and `ppm list -f` is refused. Its helpers still read `$force`, `$config`,
`$reinstall`, `$skip_deps` and `$yes` by name through dynamic scoping, because four of those files
were once sourced by `install.sh` under bash 3.2, which set the same variables itself: `main()`
declares them, and `cli_before_command` fills them from `CLI_OPT` once the line is read.

**Exit codes:** 0 done; 1 what was asked for could not be done; 2 ambiguous;
64 used wrongly; 66 what was asked for is not there (a record, an item, a unit named:
`$ANFS_EX_NOTFOUND`, log.sh's); 68 the store it is looked for in is not there (no document store
here, none of that name: `$ANFS_EX_NOSTORE`); 69 something this needs is missing; 73 already
exists; 75 locked (busy);
77 needs a person at a terminal (`anfs_confirm` with no terminal and no `-y`, `-i` with no terminal, sudo with no
terminal and no `SUDO_ASKPASS`: ppm's `_system_sudo`, anfs's `implode --all`; any question under `--json`
without `-y`, units/cli/09).

**Completion asks the tool.** `<tool> __complete <words...>` answers from the declarations: the
last word is the one being typed, and the answer is candidates, one per line,
`value<TAB>description`, or `:files` / `:dirs`. `<tool> completion zsh` prints a 30-line script
that only calls that, so the copy `anfs_complete` caches holds nothing about the tool's commands and
cannot go stale.

- A command is offered once, its aliases in its description; an alias is offered itself only when
  what is typed can be nothing else (`rm<TAB>`).
- Options are offered only once a `-` is typed.
- An argument or an option's value completes by its kind: the tool's `complete_<kind>` function
  (one candidate per line), a path for `dir` and `file`, nothing otherwise. The arguments
  already on the line are in `CLI_COMPLETE_ARGS`, for one that depends on them: pmm's
  `complete_snapshot` lists the snapshots of the machine before it.
- **`complete_<kind>` functions must be fast: file names only, no yq, no git, no list command.**
  A tab press starts the tool (25 to 40 ms) and runs one of these; the whole is under 100 ms, and
  `registry.bats` holds the library to that. `wsm ls` checks every link of every space, which
  is why completion does not call it: wsm's completion is one `find` over the sources' `spaces/`
  for `space.yml` (ids and prefixes), and a `-L` per space for the installed ones.
- A catalog kind's resources complete through the resolver's own walk, never a glob over
  `sources/`: `complete_<kind>() { anfs_complete_kind <dir> [marker [local name, local dir]]; }`
  (resolve.sh) prints `<name>` for each a bare name reaches and `<org>/<name>` for each, so the
  checkout layout and the explicit organisations live in one place; `anfs_complete_origins`
  (install's `<org>/`) and `anfs_complete_sources` (source ids) beside it. Its view of the source
  lists is kept in `$ANFS_CACHE_HOME/sources-view`, keyed by their text, so a tab press runs no yq.
  wsm's spaces and child spaces are the exception (above).
- One tool may complete another's things by asking it: stack's ovm's `--to` runs
  `wsm __complete install ""`.

**Shared helpers, used by every tool** (a tool's own `tilde`, `_display`, `confirm` are one-line
aliases of these; don't write another):

- `anfs_confirm "<what this does>" "<the question>"` (cli.sh) asks before something that cannot
  be undone: true at once with `-y`; without a terminal it says to pass `-y` and exits 77; anything
  but a y exits 1 with "nothing done".
- `anfs_prompt <input|confirm|select|multi> "<question>" "<default>" [choice...]` (cli.sh) asks
  one question of a person and leaves the answer in `REPLY` (`confirm`: `yes`/`no`; `multi`: one
  per line); a choice is `value`, `value<TAB>description` or `value: description` (the value
  shown), or `value<TAB>label<TAB>help` (a named choice: the label shown, the help after it, the
  value the answer). A question's second line (after a newline) is its help, shown under it. The caller
  makes sure someone is there (`_cli_terminal`); end of input is "nothing done", exit 1. A
  `select` takes a number or a value typed in its place, which the caller checks; `secret` is an
  input not shown. onboarding's questions use it.
- **gum** (Charm's, `brew: [gum]` in anfs/core) is how a question is asked when it is on `PATH`
  and a person is at a terminal (stdin and stderr; `_cli_gum`): `anfs_prompt`'s `select` is `gum
  choose` (`gum filter`, which narrows as you type, past `CLI_GUM_CHOOSE_MAX`, 5), `multi` the same with `--no-limit`, the
  default `--selected`; `input` is `gum input --value <default>`, `secret` `--password`, `confirm`
  `gum confirm`. A choice is shown `value  description` (commas made `;`, gum's `--selected` being
  a comma list) and its value is the answer; Escape or Ctrl-C is "nothing done", 1. `-i`
  (`_cli_ask_line`) uses it too: a kind's candidates are a picker, with `(none)` for an optional
  argument or an option and `(other)` for a value they do not have; a `...` argument picks any.
  `anfs_ask`, `anfs_choose` and `anfs_confirm` go through it as well. Without gum, or without a
  terminal, the plain prompts as before; `-i` with no terminal is still 77. Tests stub gum and set
  `_ANFS_TEST_GUM=1` beside `_ANFS_TEST_TERMINAL=1` (`tests/gum.bats`); without it a gum on the
  machine is never used by a test's piped answers.
- `anfs_display <path>` shows a path with `~` for home, whether it is spelled as `$HOME` or as what
  `$HOME` resolves to; `anfs_canon <dir>` resolves one (paths.sh).
- `anfs_require <command> [hint]` (log.sh) stops with 69 when something is missing.
- **`lib/anfs/resolve.sh`** is the one lookup library ("Source Precedence" has the rule): every
  tool finds its resources through it. `anfs_sources <dir>` (ppm, wsm, stacks, psm) or
  `anfs_catalog <dir> <marker> <local alias> <local dir> [<old dir>]` (a tool with a local origin: pcm's
  `containers`, `compose.yml`; pmm's `machines`, `machine.yml` and `images`, `image.yml`, old dir
  `machines/images`),
  then `anfs_id <spec> [min]`, `anfs_dir`, `anfs_ids`, `anfs_effective_ids`,
  `anfs_source_index`, `anfs_source_kdir`, `anfs_find`, `anfs_resolve`. A new tool with
  resources in sources uses it too. One kind loaded per process: a tool with two loads one,
  uses it, then loads the other.

### Messages, Debugging and the Log (lib/anfs/log.sh)

**An action's output** (units/cli/06-ux-review, A; ppm install is the reference): a line of what
is about to happen when it is more than was named, `anfs_item <thing> <verb> [fact]` per thing
(`anfs_item_width` first, so they align), `anfs_summary "<what>"` (time added past a second)
when more than one thing was acted on or one failed, then `anfs_next <command>` when a next step
is obvious. **A child's output (brew, mise, npm, git, podman compose, a hook) never reaches the
terminal at default verbosity**: `anfs_run <label> -- <cmd>...` writes it to the run's log
(`~/.local/state/anfs/runs/<tool>-<id>.log`, the newest `ANFS_RUNS_KEEP` kept); with `-v` it is
shown indented; on failure its last 10 lines and the log's path are printed (with
`_ANFS_RUN_DEFER=true`, under the next `anfs_item`'s line). `ppm install`'s package messages are
`note <pkg>: ...` lines after the summary. **An error that a command helps with** is
`anfs_die_next <cmd> <msg>` / `anfs_fail_next <code> <cmd> <msg>`: `<tool>: <msg>`, then `next:
<cmd>`. Colour, one map for every tool, as other tools decide it (units/cli.md, "Colour and
quiet"; `anfs_color_on [fd]`): only on a terminal; `NO_COLOR` (any value) or `CLICOLOR=0` off;
`CLICOLOR_FORCE` or `FORCE_COLOR` (non-empty, not `0`) on, through a pipe too (tests use
`CLICOLOR_FORCE=1`); `--color` beats them all. There is no `ANFS_COLOR`. Only the 16 basic ANSI
colours (SGR 30-37, bold, dim), so the terminal's theme decides the shades. `anfs_paint <fd>
<tone> <text>`: red errors (anfs_die's tool
name), yellow warnings (anfs_warn's `warning:`), cyan a command (`next:`), dim what is secondary; the word
is always there.

**The plan shape** (anfs-gptfs Q11-Q17; log.sh, "The plan shape"): every action's plan and run
is rows of THING CHANGE STATUS DETAIL, the same rows in both, so a plan and its run diff by
their statuses only. `anfs_change <thing> <change> <status> [detail] [tool= kind= parent=
undo=]`: CHANGE `create`, `update`, `remove`, `keep`, `skip` or `run` (a step), STATUS `plan`,
`done`, `failed` or `refused` (`-` is plan under `-n`, done otherwise); one header a table, failed
and refused red; `-q` leaves out all but those; `--json` a JSON Lines `item` with every field (a
plan row is left out of a run's). `anfs_changes_plan <summary> [<what> <question>]` after the
plan: under `-n` the end and exit (`-n` never asks; 1 when a row would be refused), else
`anfs_confirm` (with `-y` the plan is printed all the same). `anfs_changes_end <summary> [next]`:
the summary (`; nothing is changed (-n)` under `-n`, `Nothing to do` for none), one `next:` (the
run's undo, or the line without `-n`), 1 when a row failed or was refused. A composed action
(`anfs implode`, stm remove, pcm remove's ppm) runs each child through `anfs_changes_from <tool>
<parent> -- <cmd>...` (`--json`, `-n` or `-y`), its rows nested under `<parent>`. `anfs_item` is
the older one-line form; each tool's grammar job moves its actions to the rows.

Every tool says things through `anfs_info` (stdout), `anfs_warn`, `anfs_note`, `anfs_die`,
`anfs_fail <code>` and `anfs_debug` (stderr, as `<tool>: <msg>`; the name is `$CLI_TOOL`).
`anfs_warn` says `<tool>: warning: <msg>`: something is wrong but the command goes on.
`anfs_note` is what the tool is doing that is not its output (`pcm: starting the podman machine`):
no `warning:`, and `-q` leaves it out. A tool's own `warn`/`die` are one-line aliases of these.
Don't `echo "tool: ..." >&2` in new code.

**A secret stays out of what a tool relays** (anfs-atrus; `lib/anfs/mask.sh`, sourced by cli.sh):
a command given a secret (an argument, the environment, a file descriptor) runs as
`anfs_run_masked [--base64] [--stderr-copy FILE] VAR... -- <cmd>...`, its stdout and stderr each
masked (the value of each VAR as `<VAR>`; also URL-encoded, and base64 with `--base64`), its exit
status the command's; text already held goes through the filter `anfs_mask VAR...`. Pure bash: the
secret is never in another process's argv; a literal match; a value under 8 characters is not
masked. `anfs_run <label> -- anfs_run_masked VAR... -- <cmd>` masks the run's log and its record of
the command line. anfs/tsm's tsm (`ts_relay`) is the first user; `skills/anfs-tool` has the
MUST.

**An action's `--json` is JSON Lines, from the same calls** (units/cli/09), so every tool on the
helpers has it with no code of its own: one object per line on stdout, as it happens (a ui shows
progress), when `--json` was given and the running command is not a list (`--table`) or a detail
view (`--detail`), which print their own (`anfs_json_lines` says which). A command declared a
list that acts in some runs calls `anfs_json_action` first in those: `anfs setup -n`, whose list
is the state, prints its plan as `info` lines, each step an `item` (`would run`, `done`,
`skipped`) and the summary:

```
{"note":"starting the podman machine"}                                   anfs_note (not on stderr)
{"info":"..."}                                                           anfs_info
{"item":"anfs/git","status":"installed","detail":"0.3.0"}               anfs_item (detail null: none)
{"warning":"..."}                                                        anfs_warn (not on stderr)
{"result":{"id":"r-1","noted":true}}                                     anfs_result (table.sh)
{"summary":"Installed 2 packages","counts":{"installed":1,"kept":1},"exit":0}   anfs_summary
{"next":"ppm show anfs/git"}                                            anfs_next
```

- The summary waits for the end of the run (log.sh's EXIT trap), so its `exit` is the run's; a
  `next` given after it follows it. `counts` are the `anfs_item` statuses so far, in the order
  first seen. Outside a tool's own process (a library sourced, a subshell) it prints at once, its
  `exit` 1 when an item failed.
- stderr stays text: errors (`anfs_die`, `anfs_fail`, an error's `next:`), a failed child's lines,
  `-v`'s children's output. `-q` changes nothing in the JSON (it is data). The run logs stay text.
- **`--json` asks nothing**: a command that would ask (`anfs_confirm`, `anfs_ask`, `anfs_choose`,
  `anfs_prompt`, `-i`) exits 77 without `-y`, at a terminal too (`_cli_json_asks`), as it does
  with no terminal.
- A tool that prints an action's lines itself (`echo`) is not on the helpers: under `--json` it
  prints text. ppm's notes are `{"note":"<package>: ..."}`, its own lines `ppm_say` (anfs_info, or
  echo in install.sh's bootstrap). `anfs tool validate`'s `json` row runs every command that
  previews (`-n --json`) and fails one that prints anything but JSON.
- The bus is not this: an event says "something changed" to every listener; `--json` answers the
  one caller.

- **`-d`/`--debug` and `--trace` come before the command** on every tool (`--json`, above, goes
  anywhere) (`cli.sh` strips them in
  `cli_dispatch`; a tool that looks at its arguments first calls `cli_globals`). `ppm` also takes
  them after the command, with its other flags. Debugging is `ANFS_DEBUG` (every tool) or
  `ANFS_<TOOL>_DEBUG` (one); `-d` exports `ANFS_DEBUG`, so a tool run by a callback debugs too.
- **The log is always written**: `~/.local/state/anfs/anfs.log`, one file for every tool, every
  warn/error/debug line plus a `start: <id> <args>` and an `end: <id> <exit>` line per invocation
  (id `<pid>-<epoch>`; the end line is an EXIT trap chained with the tool's own, so a tool that
  sets `trap ... EXIT` inside a command loses it), whether or not `-d` is on. `anfs logs
  [-f] [tool]` prints or follows it. Past 1 MB it becomes `anfs.log.1`.
- `ANFS_LOG=off` writes no file, and `ANFS_EVENT_LOG=off` no event (lib/anfs/events.sh). Test
  helpers set both; a test that sources a tool's libraries
  directly must source `log.sh` first (pmm's and ppm's do), since the tool's `warn`/`die` call it.

### Writing a tool: anfs tool (lib/anfs/tool.sh)

`anfs tool` is anfs/tool's (the developer package, `packages/tool/`: `anfs-tool`, with `anfs
callback` and bats; anfs-x11ls, anfs-fzo46), on a developer's machine (`stm install anfs/tool`, the
package and the anfs-tool skill), not a consumer's; the work is this library's. A new tool starts from the generator, and any tool can be held to the standard's mechanical
rules (units/cli/07; the rules are units/cli/06-ux-review's and the sections above). The
`skills/anfs-tool` skill is the rest: the rules that need judgement, as MUST, SHOULD, MAY and MUST
NOT, each pointing here.

| Command | Does |
| --- | --- |
| `anfs tool new <name> [--source S] [--description TEXT] [--records]` | writes `<source>/packages/<name>/` from `lib/anfs/tool/template/`: `package.yml` (the description quoted), `home/.local/bin/<name>` on bash, paths, log, cli, table and config (a `list` through `anfs_table`, `show`, the config group; with `--records`, `install` and `remove` on `lib/anfs/record.sh`: `--by <claim>` stored and matched as given, default `manual`, an item removed once nobody asks for it, the template's `#{{if records}}` blocks), `home/.config/anfs/tools/<name>/<name>.env`, `home/.config/sh/20-tools/<name>.sh` (`anfs_complete`), `tests/<name>.bats` (a temp HOME, every XDG directory in it) and a README. The source: an alias or a directory; default the person's own (`gitsrc_own_repo`). A package that is there: 73. A name is `[a-z][a-z0-9-]*`, not `anfs-*`; the description one line under 80, no `"`, `\`, `$` or backquote (64). Written beside and moved into place; `--json`: its item, then `{"result":{"package","path"}}` |
| `anfs tool validate <package>...` | `THING RULE STATUS DETAIL`, the validate group's (its kind `tool`; THING the package, `<org>/<name>` or its directory, or one of its tools). Exit 1 on a `fail`. A package is a name (the highest-priority source's), `<org>/<name>` or its directory; the package's manifest rows are `ppm validate <dir> --json`'s |

- **What validate tests.** The package: `package.yml` parses and has a version; the description is
  one string under 80 (MUST), quoted (SHOULD: a `warn`); `tests/*.bats`. Each executable in
  `home/.local/bin` but those `package.yml`'s `meta.scripts: [<name>]` names (a script, not a
  tool: one `skip` row): it sources `bash`,
  `paths`, `log` and `cli` and uses `cli_cmd` and `cli_dispatch` (else it is not run: only a
  cli.sh tool's line is known to be harmless); its settings (the rule below); `anfs_complete
  <tool>` in the package's shell files (`anfs-<name>`: through anfs); no `echo "Error...` (E1).
  Claims (units/cli/07 4b; tools stay stack-blind): `stack-blind`, no code but anfs's
  `lib/anfs/stacks.sh` compares against a caller's claim prefix (`stack:`, and `space:` outside
  wsm); `calls`, each call to another tool's `install` or `remove` (`ppm`, `psm`, `anfs
  package|skill`; `lib/anfs/tool/calls.awk`: quoted text with a space, heredocs and comments left
  out) passes `--by`; `claims`, a tool that records who asked (its own code calls record.sh's `by:`
  functions or claim-word check, or reads or declares a `--by`) has `--by` in its `install` and
  `remove` `--help` flags (`skip`: it uses no claims; sourcing `record.sh` only for the run lock
  or atomic writes, as cim does, is not recording). `commit` (anfs-cgaui): every command declared `--writes-source`
  has `--commit` and `--no-commit` among its `--help` flags; a tool whose code calls `anfs_wrote`
  declares one, and one that declares calls it (`fail` otherwise); a tool that says "commit it
  in" and records nothing is a `warn` (a source written undeclared); `skip`: it writes into none. `onboard` (a package with `onboard:`
  questions): each has a prompt and a help, names no tool (core's, or a command the package
  ships) in either, has no `<org>/<name>` id in its prompt, and no listed choice is labelled by an
  id. A tool's name counts as written (case-sensitive: "Bitwarden", the product, is not the
  command `bitwarden`) or in backticks (any case); a word that is a package's `title:` (its
  source's packages) is a product's name.
  Then, run: bare ≤ 15, `-h` ≤ 40, `--help` ≤ 80 lines, all three different (H1); every command's
  `-h` ≤ 25 and `--help` ≤ 60, a group's ≤ 25 (H1); every help line ≤ 80 at `COLUMNS=80` (H2); the
  bare help's best of three under 200 ms (H3; over it is a `warn`: a loaded machine misses it); an
  unknown command exits 64 in ≤ 3 lines ending `next: <tool> -h` (H8); every `list` and `<group>
  list`'s `--json` parses, and every command that previews (`-n` in its `-h`), run `-n --json`
  with no arguments, prints nothing but JSON on stdout (`json`; one that needs an argument, 64,
  is not counted; units/cli/09: it runs on a PATH of the temp HOME's tools, bash, yq, `/usr/bin`
  and `/bin`, so no brew, podman, op or gh is in reach); on a terminal (`_ANFS_TABLE=aligned`,
  width 80) its rows fit 80 (L1; `skip` when it has none in an empty HOME); the detail views
  (`detail`, `detail-json`, `detail-text`: "Detail views and --json"); no escape code in any piped
  output (C1). A command
  whose `-h` exits 69 (what it runs is not there: anfs's tool aliases) is skipped and counted.
  Its `validate` row: the tool's validate family (cli.sh's): `config validate`, and a `<noun>
  validate` for each kind it keeps (the first kind's may be `validate`; `fail` without).
- **Where it runs**: a temp HOME (`$TMPDIR/anfs-tool-validate.*`, removed after each package), every
  XDG directory and `XDG_RUNTIME_DIR` inside it, the package's `home/` linked in file by file as
  ppm links it, anfs's libraries linked whole (the package's own when it is anfs/core), empty
  source lists, the caller's `~/.local/bin` off `PATH`, and `env -i`: none of the caller's
  settings, `ANFS_*` or colour reach the tool. Each run has 20 s (`timeout`, when there is one).
- **The settings rule** (`anfs_tool_read_settings`, shared with `settings.bats`; anfs-5q0ek): a
  `${ANFS_<TOOL>_X:-…}` (or `-`, `:=`, `=`) in the tool's command and `lib/anfs/tools/<tool>/` is a
  setting, except the names the paths register derives (`ANFS_<TOOL>_<BASE>_HOME`, its library's
  `ANFS_<TOOL>_LIB_HOME`; anfs's roots, `ANFS_<BASE>_<WORD>_HOME`), log.sh's `ANFS_<TOOL>_DEBUG`, and
  the names `<tool>.env` declares under its `# --- Context ---` heading (the context values: set for
  one run by whoever runs the tool, `anfs_tool_context_settings`) and its `# --- Internal ---`
  heading (`anfs_tool_internal_settings`: internal switches and test hooks, every one `_<OWNER>_`);
  one `# NAME: why` line each; `config list` shows the settings, `config list --all` the context
  values and paths too (CLASS). Each setting is in `<tool>.env`, each name there (Internal ones
  too) is read, a setting or a context value carries the prefix, and the file ships if and only if
  the tool calls `anfs_config_declare`. The `variables` row: every `ANFS_<TOOL>_` name the code
  reads is declared or derived, every internal `_`-named, an internal read with a default declared.
- **The template is kept honest by `packages/core/tests/tool.bats`**: a tool generated into a temp
  source, installed by the real ppm, its own bats file run against this clone's `lib/anfs`
  (`ANFS_TEST_LIB`), and `anfs tool validate` on it, all passing. A change to cli.sh, table.sh or
  log.sh that a generated tool would trip on fails there first.

## Interaction candidates: agm interaction

agm's `lib/anfs/tools/agm/interaction.sh` (core's `anfs interaction`, `lib/anfs/interaction.sh`, until
anfs-x11ls: agents create them). Agents create a candidate where a structured exchange between agents or layers would
have paid for its tokens (ROT, return on tokens): a relay through the person, a workaround for what
another layer should offer, a guess at another layer's intent. A contract between layers (agents/07)
is shaped later from these real cases. The skill that tells an agent to note one is
`skills/anfs-interactions`; creating one changes nothing in the current work and asks nobody.

| Command | Does |
| --- | --- |
| `agm interaction create --kind K --layers A,B --what T [--why T] [--cost T] [--rot R] [--link REF]...` | one line appended to `$XDG_STATE_HOME/anfs/tools/agm/interactions/<YYYY-MM>.jsonl` (UTC month); `noted <id> in <file>`, `--json` the record. `--kind` is `ask`, `dialogue`, `relay`, `workaround` or `other`; `--layers` comma-separated names (`a-z0-9._-`); `--rot` `high`, `medium` or `low`; text one line, UTF-8, no control character (64 otherwise) |
| `agm interaction list [--since WHEN] [--kind=K] [--layers=L]` (`ls`) | `INTERACTION SPACE KIND LAYERS ROT WHAT` (INTERACTION: when it was created), newest last (month files in order, each in append order), then `N candidates` on a terminal (the aligned form only). SPACE is the space path (else its id, else `host`), with ` as <role>`. `--since` as `events ls` takes it (`anfs_event_since`); `--layer` one of the layers. `--json`: the records as written, an array |

- **The line**: `{"at","id","space","spacepath","actor","session","kind","layers":[...],
  "what","why","cost","rot","links":[...]}`, optional members left out when empty. `id` is a
  UUIDv7 (`anfs_uuid7`), `at` UTC with milliseconds. The space is resolved as `anfs_event_log`'s:
  `ANFS_SPACE`, else the nearest `space.yml` at or above the current directory, else none (the
  machine scope); a space with no id has `spacepath` only. `actor` is `_anfs_ev_actor`'s,
  `session` `CLAUDE_CODE_SESSION_ID`.
- **Atomic, no locks**, as the event log: at most 4096 bytes (more is refused, 1), one `cat >>`.
  Never rewritten. No event type yet (anfs-io/events waits on its v1.1.0): the file is the record.
- **In a dispatched run** (`ANFS_RUN` set) STATE is outside the run's sandbox and no spool takes
  these: `note` prints the line it would append, warns, writes nothing, exits 0.

## Events (lib/anfs/events.sh)

The toolkit's event log: what happened, in which space, by whom. One CloudEvent (1.0, structured
JSON) per line, appended, never rewritten, so `cat`, `grep` and `jq` read it, and from agents/02 a
shipper sends each line as it is to NATS JetStream (the files are its spool). **The spec** (the
event, every layer's types and sources, subjects, both ways in, delivery; language-neutral, with
a JSON Schema and conformance examples) is **https://github.com/anfs-io/events** (`SPEC.md`,
`REGISTRY.md`: the namespaces, the extensions, anfs's type catalog); its examples are vendored in
`packages/core/tests/fixtures/events-spec/` (`VERSION` names the tag or commit; updating is
copying a newer one), and the bats run them.

```
{"specversion":"1.0","id":"<UUIDv7>","source":"/anfs/spaces/<space id>","type":"io.anfs.source.pulled",
 "subject":"anfs/kernel","time":"2026-10-23T17:03:17.480Z","datacontenttype":"application/json",
 "actor":"claude:2e9431a0","spacepath":"anfs",
 "anfsv":1,"data":{"from":"<sha>","to":"<sha>"}}
```

- **Where**: STATE, `$XDG_STATE_HOME/anfs/events/<space id>/<YYYY-MM>.jsonl` (the UTC month);
  `events/machine/` for the machine scope (the directory, `source` `/anfs/machine`, the subject `anfs.machine.*`; a line written before the spec's 0.51.0 has `/anfs/host`, read as the machine scope). Beside it,
  **`<YYYY-MM>.bus.jsonl`** is anfsd's recorder's (below): never written by a tool, never shipped.
- **Every organisation's events** (the spec): a type is `io.<namespace>.…` (`io.anfs.source.pulled`,
  `io.cnfs.partitia.report.filed`), a source `/<layer>/spaces/<space id>[/…]` or `/<layer>/machine[/…]`
  (the scope is the space id or `machine`, whatever the organisation; `/<layer>/host` is read as `machine`), `data` any JSON object for other
  organisations (anfs's own: flat strings). **The short type** drops `io.anfs.` from anfs's types and `io.`
  from another organisation's (`source.pulled`, `cnfs.partitia.report.filed`): what `--type` and rules'
  `on.type` take. **Two ways in**: append to the spool (any language, no NATS client; anfsd ships
  it), or publish to NATS directly as the organisation's publisher user ("The bus"), which anfsd's
  **recorder** writes into `<scope>/<YYYY-MM>.bus.jsonl`, so the files stay the complete record.
- **A space's id** is `id:` in its `space.yml`: 10 of `a-z0-9` (generated from `a-z2-7`), written
  once (`wsm create`, `wsm id create`), never changed, moved with the file (`wsm move`). The log is
  filed by it; `spacepath` is only what wsm called the space when the event was written.
- **`anfs_event_log [--at DIR|--machine] <type> <subject> [key=value...]`**, the one way to write an event:
  `<type>` is short (`source.pulled`; written as `io.anfs.source.pulled`), data values are strings.
  **The namespace is the calling package's organisation's** (anfs-lhj86 Q2): the file that called
  it (`BASH_SOURCE`) is in a source's checkout, through its links (`~/.local/bin/<tool>`,
  `~/.local/lib/anfs/tools/<tool>`), and that source's organisation is the namespace: a tool of
  cnfs's package writes `io.cnfs.<type>` and `/cnfs/spaces/<id>` (`/cnfs/machine`), never
  another's. Core's own libraries are anfs's; a file in no checkout, a job's worktree its job's
  organisation, else (a test's checkout, `bash -c`) anfs. **The namespaces are the
  organisations** (`anfs_event_namespaces`): the organisations list (`anfs organization list`; the
  view it last recorded, `$ANFS_STATE_HOME/sources.view`, read without running it), anfs always
  one; core keeps no list of them.
  The space: `--machine`; `--at DIR` (the nearest `space.yml` at or above it); else `ANFS_SPACE` (a
  space path); else the nearest `space.yml` at or above the current directory; else the machine
  scope. A space with no id: a warning, and the machine scope with its `spacepath`.
- **Who**: `actor` is `ANFS_ACTOR`; else detected: the first harness whose package declares
  `meta.actor` and whose variable is set (`lib/anfs/actors.sh`: `{env: <set in what it runs>,
  session: <its session id's variable>}`, optional `session_end: true` for the id's last 8 and
  `kind:`, default the package's name) is `<kind>:<8 of the session id>` (`<kind>` without one):
  core names no harness, and reads the declarations through ppm (`ppm list --all --meta actor`,
  cached in `$ANFS_STATE_HOME/actors/declared`, read again when ppm installs, upgrades or removes
  a package or a declaring `package.yml` changes; no hook, so the runs anfsd starts have it too);
  else a harness that sets `AI_AGENT` its part before the first `_`; else `shell:$USER`. Other
  harnesses set `ANFS_ACTOR` (dispatch does). There is no role (spec 0.52.0 retired `actorrole`,
  anfs-5biq8): who acted is the session, and the writer writes no `actorspace`. These are what the
  writer says: a claim. Only for a dispatched run does anyone attest them (next).
- **A dispatched run's events** (02d): anfsd sets `ANFS_EVENT_SPOOL_DIR` to the run's own spool
  (`~/.local/state/anfs/tools/anfsd/runs/<run id>/events/`), and `anfs_event_log` appends there instead of the log
  (same layout, `<scope>/<YYYY-MM>.jsonl`; a line may then be at most 4096 − 512 bytes, the room
  for the stamp). anfsd moves each line into the log with the run's identity **stamped**: `actor`
  `<harness>:<last 8 of the run id>`, `actorspace` the rule's space, and two
  extensions: **`actorrun`**, the full run id, and **`actorclaimed`**, set only when the line said
  another actor or space: what it said (`shell:roberto as tkj76y3nfx`). `actorclaimed` is a
  claim, never an identity; the actor is the stamp. Every other attribute keeps its bytes, `data`
  last. Refused (counted in the run's `run.json`, `events_refused`): `run.*` (anfsd's own), a line
  whose scope directory is not its `source`, more than `ANFS_ANFSD_RUN_EVENTS_MAX` (1000) lines, and a
  line over 4096 bytes once stamped. A run reads its own events in the log (`events ls`, `report
  wait` read the log, not the spool) a second or so after it wrote them. Cross-space events are open
  (until `accepts:`): the stamp says who. `agm job run`/`env` unset `ANFS_EVENT_SPOOL_DIR` (anfsd
  reads only `env`'s export lines), so the tests a run starts never log into its spool.
- **What is refused** (a warning, exit 0): `ANFS_ACTOR` that is not `<kind>[:<name>]` (no space or
  control character, at most 128 bytes) is warned about and the actor detected instead (a detected
  one that is not valid falls to the next way; `shell` at the end); a control character in an
  attribute (`subject`, `actor`, `spacepath`; data values keep theirs, escaped); DEL, a C1 control
  or bytes that are not UTF-8 anywhere; a type whose first segment is a namespace (an
  organisation's name, the caller's own too: `io.anfs.cnfs.*` would read as cnfs's short type);
  a caller whose organisation is no namespace (a checkout under `sources/<org>` the list does not have).
- **Atomic, no locks**: a line is at most 4096 bytes (more is refused with a warning) and goes out
  in one `write(2)` with `O_APPEND` (`cat >>`): bash's own `printf` writes through stdio, 1 KB at a
  time on macOS, and parallel writers would interleave.
- **Never fails the caller**: an error is a warning (`event <type> not recorded: ...`).
  `ANFS_EVENT_LOG=off` (anfs.env) writes nothing; **the test helpers set it**, and a test about events
  turns it on for one command.
- The envelope is built in one function (`_anfs_ev_envelope`) and read through one accessor
  (`_anfs_ev_parse`: any organisation's event in the spec's canonical form, attributes before
  `,"data":`): a change to the profile is one place.
- **What a tool logs** (the rule, every tool's, anfs's and every organisation's; anfs-lhj86 Q2):
  **one event per completed change someone else may act on**, to what the tool keeps or makes (a
  package installed, a record filed, a release made), once per thing (ppm: per package layer,
  never per file), its type past tense; **never a read, a `-n`, a poll, or what anfsd already
  logs** (containers' and pods' lifecycle, runs, approvals: below). A change that failed is
  `<noun>.failed` when someone reacts to it. Declare nothing for it: `anfs tool validate`'s
  `grammar` row checks each literal type's verb, as below.
- **Who logs** (02a): `anfs source pull`, and every source pull through
  `gitsrc_update` in a tool that sourced events.sh: `source.pulled` into the machine scope for each
  source whose HEAD moved (subject the source's id, `<org>/<label>`; `from`, `to` the commits; a clone's `from` empty).
  `organization.created|removed|updated` (subject the name; `origin resolve priority ui layer
  rank`) and `source.created|removed|updated` (subject the id; `origin url ref clone layer rank`)
  into the machine scope, for each difference of the merged view from the last one recorded
  (`$ANFS_STATE_HOME/sources.view`, `gitsrc_view_sync`); `changed` carries `changed=k1,k2` and
  `<k>`, `<k>_was`.
  (02b) anfsd: `run.submitted`, `run.working`, `run.completed`, `run.failed`, `run.canceled`,
  `run.rejected` into the rule's space, subject the run id, actor `anfsd` ("Dispatch"), written by
  its Go writer of the same profile into the same files; (02d) `run.submitted`'s data has `held`
  (`rate` or `queue`) and `detail` for a held run, `redispatch` (who asked) for a redispatched one;
  `run.rejected`'s has `detail`. (04) anfsd, landing ("Dispatch"): `run.auth-required` (data
  `approval`, `step`), `run.working` again with `step` (verify, merge, install, push),
  `run.completed`'s `landed` and `skipped`, `run.failed`'s reasons `verify`, `merge`, `install`,
  `push`, `expired`, `run.canceled`'s `reason: refused`; (outcomes) `run.completed`'s `verdict`, `verdict_reason`, `outcome`, and `run.resolved` (data `rule`, `outcome`: `redispatched`, `closed` or `inbox` (left to the person), `verdict`, `reason`, `report`, `next`, `detail`) when anfsd resolved a run by itself; `approval.requested`, `approval.given`,
  `approval.refused`, `approval.expired`, `approval.done`, `approval.failed` into the space (a
  request with no run: the machine scope), subject the approval id, data flat strings (`step`, `run`,
  `rule`, `job`; `to`, `policy`, `trigger`, `report`, `repos`, `bases`, `heads`, `commits`,
  `files`, `packages`, `remote`, `was`, `now`; `via`, `through`; `reason`, `detail`; `result`),
  actor `anfsd`, or the answerer for `.given` and `.refused`; `inbox.dismissed` (unhandled work dismissed with `agm message answer <id> dismiss`: subject the run,
  data `run`, `rule`, `trigger`, `reason`, `via`, actor the answerer); (agm) `message.sent` (a note or a report, `agm message send`: into the recipient space, subject the message id, data `kind`, `from`, `summary` the first line; in the default wake set) and `message.answered` (subject the id, data `kind`, `verb` `done`, `reason`); `source.pulled` for each
  source a merge moved; (post-merge) `tests.passed` and `tests.failed` into the space whose
  `anfsd.post_merge` names the source, subject the source, data `commit`, `summary` (the runner's
  summary line verbatim), `log`, `trigger` (the `source.pulled`'s id), and for a failure
  `detail`, `report`, `first` (the first failing file), `files`, `tests`, `noted` ("Dispatch").
  Every one written by anfsd, never acted on when read. (02c) anfsd,
  following `podman events`:
  into the machine scope, actor `podman`, subject the container's (or pod's) name:
  `container.created|started|stopped|died|removed|paused|unpaused`, `container.health` (only
  when a container's health changes), `pod.created|started|stopped|removed`; data `id` (12),
  `image`, `pod` (the pod's id, 12), `exit` (died), `health`, `pcm` (the `io.pcm.name` label pcm
  sets). exec, attach, init, sync, cleanup and the rest are not events. The same container,
  status and second are one event; at most 20 a second (the rest counted in anfsd's log).
  `podman.connected` when podman is reached (a subscriber lists once to reconcile; nothing polls
  `podman ps`) and `podman.disconnected` (data `error`) when it goes: on macOS when the podman
  machine stops. `pcm down` of a service is `container.died` then `container.removed` (podman
  reports no `stop` for it); `pcm up` is `container.created`, `container.started`.
  ppm (`lib/ppm/installer.sh`; bin/ppm sources events.sh, install.sh does not): into the machine
  scope, one per package layer (a tracker), never per file, subject `<source>/<package>`, data
  `package` and `source` and: `package.installed` (`version` as the tracker records it, `from` the
  one before, empty when new; `install -r` is one) after the tracker is written;
  `package.removed` (`version`) when an installed layer's tracker goes (`remove`, `implode`, a gone
  package's tracker undone by `implode`); `package.failed` (`step` `manifest`, `link` or
  `pre_remove`; `error`). Nothing for `-n` or a layer that was not installed; a failing hook stops
  the run with no event. `ppm move` and `ppm file` log nothing.
  `anfs upgrade` ("Updates"): into the machine scope, subject the host's short name:
  `upgrade.available` (`ready`, `anfs`, `to`) for a set not said before, `upgrade.started`
  (`run`, `by`: person or window, `ready`, `from`, `to`), `upgrade.completed` (`run`, `from`,
  `to`, `seconds`), `upgrade.failed` (`run`, `step`, `error`, `seconds`), `upgrade.rolled-back`
  (`run`, `rolled`, `kept`: comma-separated).

**`events ls`**, one helper (`anfs_event_cli`, `anfs_event_ls`), two commands, as `repo push`:

| Command | Reads |
| --- | --- |
| `wsm event ls [SPEC...]` | the space around `.` when no SPEC; a SPEC as wsm resolves it (an id is that space, `x/` the subtree). A space with no id is a warning |
| `anfs event ls [SPEC...] [--all]` | every scope, the host's included, when no SPEC (or `--all`); SPECs through `wsm __event_spaces` (plumbing) |
| `anfs event validate [SPEC\|FILE...]` | the same files (both of each month), or FILEs (`-` stdin), checked against the spec by **`anfsd validate`** (the one validator; bash has none): its `FILE:LINE RULE message` lines the validate group's rows (THING the file, RULE anfsd's, `fail`, `noncanonical` a `warn`, `file`, `line`), a file with none an `ok` row; exit 1 on an invalid line; no anfsd: a `fail` row, fix `ppm install anfs/anfsd` |

- `--type GLOB` (short or full: `run.*`, `io.anfs.run.*`), `--subject S` (exact), `--since
  30s|10m|2h|7d|YYYY-MM-DD[THH:MM[:SS]]` (UTC), `--by GLOB` (the actor), `--limit N` and `--after CURSOR`
  (the standard page, **by id, not log position**: a run's own events and the recorder's lines
  arrive late with older ids, so a later page can skip one; `-f` takes `--after`, not `--limit`),
  `--json` (the lines as stored, one per line: not an array; paged, `{"rows": [...],
  "next_cursor": "..."}`).
- **`--cursor FILE`** (06a): read from the positions FILE holds and save the ones reached, so a
  reader resumes exactly. A cursor is a byte offset per month file (`{"v":1,"files":{"<scope>/
  2026-10.jsonl":418233,...},"last":"<id, for display>","at":"<UTC>"}`, the shipper's shape; keys
  `<scope>/<file>` for one scope or many), written atomically (`anfs_write_atomic`). A missing FILE
  starts at the ends of the current files; a file not in the map is read from its start when its
  month is the newest the map has (or newer), and is done when older; an offset past a file's end
  is warned about once and that file is read from 0 (a duplicate, never a gap). Output is in log
  order, file by file (not merged by id). With `-f` the cursor is saved after each printed line,
  so `-f --once --cursor F` in a loop takes one event at a time. Library: `anfs_event_from`,
  `anfs_event_follow_from <cursor> <fn> [deadline] [tick fn]`, `anfs_event_cursor_init`,
  `anfs_event_cursor_save <file> [claim]`; `anfs_event_follow` takes a tick fn (non-zero: it
  returns 2).
- A month's two files (`<YYYY-MM>.jsonl`, `<YYYY-MM>.bus.jsonl`) are read together, merged in id
  order; `-f` follows both of the newest month's, one that appears later from its start.
- `EVENT SUBJECT SPACE BY` rows, oldest first: EVENT is `<UTC time>Z <short type>`, SPACE the path
  (or id; `host`), BY the actor and ` as <role>`.
- **`-f`** keeps printing (tab-separated, or JSON lines), the backlog first; **`--once`** (with `-f`)
  prints the first match and exits 0, an existing one included: **how an agent waits**, e.g. on a
  run: `wsm event ls -f --once --type run.completed --subject <run id>`. It keeps one descriptor per scope on its newest
  file and reads what each gained, once a second (`anfs_event_follow <fn> [deadline]`, which a
  caller hands each new line; `anfs_event_follow_init` starts it at the files' ends); a new month's file, a new scope and a file that did not exist yet are
  read from their start. The tick is `read -t 1` on a private FIFO: no process per tick, and a tick
  that returns early falls back to `sleep 1`, so it cannot spin (the 2026-10-23 loop).
- The toolkit API's `watch` is gone (agents/03): a program follows the bus ("The bus").
- **The files are the record; the bus is for programs.** `events ls` reads the files, `-f`
  included, whether NATS is up or not (logging never waits on the bus, so on this machine they are
  never behind it); anfsd ships every line to NATS ("The bus").

## agm: harnesses, sessions, the coordinator

agm (anfs/agm, a base tool; anfs-io/docs anfs-1msga) manages agents: an agent is an AI model in a
harness, an agent session one run of it. agm keeps the harnesses, what each gets, the sessions on
the session host, each space's coordinator and the runs dispatch starts (Dispatch, below). It
never names a harness or a session host: each is a package with an adapter, found by its `meta:`
key (Layering).

- **The coordinator** (lib/anfs/tools/agm/coordinator.sh, `agm help coordinators`; anfs-wro23, anfs-5biq8): a
  space's one standing position, a field of a session, not a noun. One session holds it at a time
  through the space's lease ("Leases", below); every other session is the person's (interactive)
  or headless work a coordinator or a rule started with a brief. A second standing duty is a
  child space with its own coordinator; what a coordinator knows comes from its space (skills,
  instructions, docs). agm ships its instructions, `~/.local/share/anfs/tools/agm/coordinator.md`; a space
  adds its own. `agm coordinator claim` (the space at `.`, for the session it runs in: `--pid`,
  `--session`, `--kind`, `--ttl`, `--work-ttl`; prints the claim id; 75 while another live session
  holds it, naming the holder; 77 in a dispatched run), `agm coordinator release` (`--claim`,
  `--session`, `--reason explicit|session-end|clear`; never ends the session; 0 also when nothing
  holds it), `agm coordinator show [space]` (its lease, 0 live, 1 not). The handover
  from a headless holder is a follow-up of anfs-5biq8. Plumbing, a harness adapter's: `agm
  __listen --claim ID [--type G]... [--window D] [--max D] [--hook]` ("Leases").
- **A space's `agm:` block** (anfs-98gdy): `agm.coordinator` (`{harness: claude|none, wake,
  window, arm}`, and what its headless runs get: `model`, `concurrency`, `queue`, `budget_usd`,
  `tools`, `disallowed_tools`), `agm.hooks` and `agm.mcp`. The MCP servers: `agm mcp list [SPEC]
  [--all] --json` (moved from `wsm mcp list`: `server` `<space>/<name>`, `space`, `kind`
  stdio|http, `name`, `dir`, `entry`; an invalid entry warned about and left out), which `wsm
  install` and `wsm mcp apply` ask before handing them to the harnesses' adapters. agm's `section`
  asks for the MCP servers (wsm create) and keeps the default's `coordinator` and `hooks`.
- **Retired** (anfs-5biq8): agent definitions (`agents/<name>/agent.yml`, the `agents` catalog
  kind, `agent.schema.yml`, `agm ls|show|validate agent`), `agm.agents` and its roles,
  long-running agents (`run: always`, `agm up|down|status`, `agm __exec`, anfsd's supervisor,
  `ANFSD_AGENTS`; the coordinator started for a message is anfs-t1eky), `agm attach`, `agm send`,
  `agm host`, `wsm lease`, `wsm wait`.
- **Harnesses** are packages with `meta.harness: {name, title, command, instructions: {user,
  project}, mcp: {project}, hooks: {user}}` and `~/.local/lib/agm.d/<package>/adapter`: `mcp list
  <dir>`, `hooks check|sync`, `guard check`; exit 69 for what it does not do. `agm harness
  ls|show` is a view of ppm's packages (ok, no-adapter, missing, available), not a second catalog.
- **Session hosts** are packages with `meta.session_host: {name, title, priority}` and
  `~/.local/lib/agm.d/<package>/session-host`, keyed by a name agm gives (the space's id and a
  random suffix, `hw276xomqt-k3f9`: for machines) with labels that carry the meaning (`org`,
  `space`, `harness`, `model`; lib/anfs/tools/agm/sessions.sh): `start <name> [--cwd DIR]
  [--env-file FILE] [--label K=V]... [--keep] -- argv...` (the file is the whole environment, never
  the login shell's; none: the host's, an ad-hoc session), `list [--label K=V]...` (the host's own
  filter: agm keeps no index), `status <name>` (`running`, `idle`, `blocked`, `exited`, `unknown`;
  exit 1 when gone), `deliver <name>` (stdin; 0 taken, 75 not taken now: agm tries again, 1
  failed), `attach <name>`, `logs <name> [--follow]`, `stop <name>`, optionally `events <name>`
  (else polled; after a reconnect agm lists again). People use friendly names, `<space>/<n>` (its
  number in the space by start order among the live ones), resolved through the labels; a space's
  path names the session holding its coordinator (the lease's, never a label). `agm session ls`
  (SESSION SPACE HARNESS HOST COORDINATOR STATUS AGE; `--coordinator=yes`), `agm session attach
  <session|space>` (`--grant terminal`); `agm session create` starts one only inside an
  organisation's spaces (labelled; not the coordinator unless it takes it). herdr-core runs
  everything of agm's on one core, `HC_SESSION=anfs`. agm wraps the host's own capabilities (`agm
  session read|wait`, optional host commands `wait` and `watch [--label]`), `agm session send <to>
  <text>` (a space's path: its coordinator; recorded as `session.input` in the recipient's space;
  delivered only while it is idle, else queued in `$ANFS_AGM_STATE_HOME/outbox/` and delivered at its
  next idle by `agm session watch`, which also runs the idle, waiting and stop hooks from the
  host's events: agm's own user service, `io.anfs.agm-watch` or `anfs-agm-watch.service`, written
  and loaded by anfs/agm's install, running `agm __watch`, anfs-1e99h Q8); every program gets
  `ANFS_AGM_SESSION_NAME`, its sender's identity.
  `ANFS_AGM_SESSION_HOST` chooses one; empty, the highest `priority` installed; `agm validate
  installed` has its row.
- **`agm apply`** gives every harness what the spaces declare, through the tools that own each
  part: the person's instructions (`ANFS_AGM_INSTRUCTIONS`, linked to each harness's
  `instructions.user` when missing; a file of the person's own there is left and reported
  `replaced`, ok when it imports the file), `psm apply`, `wsm skill install`, `wsm mcp apply`, each
  adapter's `hooks sync`. **`agm installation validate [harness...]`** is the drift, the validate
  group's rows: THING `<harness>/<scope>` (`*` every harness), RULE the part (instructions, hooks,
  skills, mcp, guard, host); missing, partial and invalid fail (fix `agm apply`, or the command the
  row names), replaced and unsupported warn, skipped skip; the state starts the detail.
- **Jobs** (lib/anfs/tools/agm/job.sh, `agm help jobs`; anfs/anfs's `anfs work` until anfs-x11ls: jobs
  are agents' work): `agm job create|ls|show|update|path|cd|env|run|merge|rm` (create typed
  `new`), methods `agm.job.*`; its repos `agm worktree create|list|remove <repo...> [--job <job>]`
  (`agm.worktree.*`, the job the current directory's by default; was `agm job add`, anfs-gptfs
  Q24); a job is for an item (`create --item <id> [--name <word>]`: `<alias>-<word>`, its `Dsm-Item:` on
  the job's commits through agm's commit-msg check; `update <job> name=<new>` renames it,
  anfs-6koq4); `merge`
  fast-forwards a job into its repos' main after anfsd's lander's checks, with `source.pulled`
  (anfs-591ku; never pushes). A job is
  `organizations/<org>/jobs/<job>/` in its space's organisation (`$XDG_DATA_HOME/anfs/organizations`,
  the paths register's; job.sh's `anfs_job_dir`, which finds the organisation that has it: a job's
  name and number are host-wide; anfs-384f5): a worktree of each repo on the branch `<job>` and
  `.job.yml`; its number gives its isolation variables ("Jobs testing at once"). anfsd's dispatch
  runs `agm job new|path|env` for a rule's `job:` (anfs/anfsd depends on anfs/agm); `agm job
  cd` is core's cd (declared; `_anfs_cd`), from agm's own function (`20-tools/agm.sh`). `ANFS_JOB=<job> <tool>`
  stays core's (`lib/anfs/job.sh`, "Running a job's code: ANFS_JOB").
- **Interaction candidates** (lib/anfs/tools/agm/interaction.sh; core's `anfs interaction` until
  anfs-x11ls): `agm interaction create|ls`, methods `agm.interaction.*` ("Interaction candidates: agm
  interaction").
- **Lifecycle hooks** (anfs-1msga, lib/anfs/tools/agm/hooks.sh, `agm help hooks`): space.yml's
  `agm.hooks` (beside `agm.coordinator`; mounted at `.agm.hooks` in
  `lib/anfs/policies`), by event (`start`, `idle`, `waiting`,
  `before-edit`, `stop`), each a map of actions (`read`, `run`, `deliver`, `notify`, `guard`) and
  a `limit`, or `off`. Five layers, through lib/anfs/layers.sh: the machine's defaults (agm's
  shipped `~/.config/anfs/tools/agm/hooks.yml`, the package root's when the home has none, `anfs_conf_file`: start reads `agm guard show`, CONTEXT.md and `dsm context show --json`; then
  `hooks.local.yml`), the organisation, each ancestor, the space, the machine's overrides
  (`hooks.override.yml`; `ANFS_AGM_HOOKS=off`, `ANFS_AGM_HOOKS_OFF`, `ANFS_AGM_GUARD_LEVEL`). One runner, `agm
  hook run <event> [--space S | --dir D] [--json] [-- path]` (read grant): `run` and `read`'s
  `{run:}` only for an anfs tool's command whose `__grant` is read, the event's time
  (`ANFS_AGM_HOOK_TIMEOUT`) and size (`limit`, `ANFS_AGM_HOOK_LIMIT`); `--json` is `{event, space, dir,
  decision (deny|note|none), reason, text, actions: [{action, from, status, detail}]}`. `deliver`
  and `notify` are recorded, not run (the adapters', the session host's). `agm hook ls|show`
  (`show` names each value's layer). A harness says the events its adapter runs in
  `meta.harness.hooks.events`; `agm installation validate` warns of a declared event one cannot run.
- **The guard** (anfs-1cmao): the before-edit hook's `guard` action
  (`agm.hooks.before-edit.guard`: a level, or `{level, except}`), in the hooks' cascade
  (`except` a union, each space naming only its own repositories: another space's id is left out
  and said, anfs-r43pk), then `ANFS_AGM_GUARD_LEVEL` (this machine's). The level is a policy
  (`lib/anfs/policies`, layers.sh's `tighten`): a child space inherits it and only tightens it; a
  looser one is not applied and said (`agm guard show`'s Loosened, `wsm validate`); the
  machine's overrides are the person's escape. A space no layer states a level for
  is not governed. It covers each installed space's repositories (`wsm repo
  ls`), but its `dsm.stores` and `except`, matched by git common directory (every worktree, a source
  from its link and its own path). `agm guard check <path>` (read grant) says `not governed`,
  `allowed`, `warn` or `block` (exit 1); it and `agm hook run before-edit <path>` are the hot path
  (bin/agm runs them before the command line library: about 30 ms, from
  `$ANFS_AGM_CACHE_HOME/guard.tsv`). `agm guard ls|show`; `agm skip
  [new] <reason> [--space S] [--for D]`, `skip ls`, `skip end`: `--grant terminal`, refused
  without a terminal and under `ANFS_ACTOR` or `ANFS_ACTOR` (77), recorded in
  `$ANFS_AGM_STATE_HOME/skips.jsonl` with a `skip.created` event. Enforcement is the harnesses'
  adapters' (`adapter guard check`, `agm help harnesses`): their before-edit hook runs `agm hook
  run before-edit --json`; `agm installation validate` has a `guard` row per governed space and per
  harness.

## Leases (lib/anfs/lease.sh, `agm coordinator claim|release|show`, `agm __listen`)

A space's coordinator, held by one process at a time (agents/06a: the mechanism; Claude Code's
hooks are 06b, anfs/claude's), keyed by the space alone: a space has one standing position
(anfs-5biq8; `wsm lease` and `wsm wait` before it). Any tool can hold it: a shell, Claude Code,
herdr, Firstmate. The commands are agm's ("agm: harnesses, sessions, the coordinator").

- **Files**, by space id (a lease survives `wsm move`), directories 0700, files 0600:
  `$ANFS_STATE_HOME/leases/<space id>/coordinator.json` (the lease), `coordinator.cursor` (where
  its holder resumes: an events cursor), `coordinator.cursor.pending` (a delivered batch's end) and
  the lock `coordinator.lock/` (`files.sh`'s `anfs_lock`: mkdir, the pid inside, a dead pid's broken under
  `<lock>.break`). Every write is under the lock and atomic
  (`anfs_write_atomic`: temp, fsync, rename; `sync -- FILE` on Linux, one perl on macOS).
- **The lease** (one JSON line, `v: 1`): `claim` (a UUIDv7 per claim: the fencing token every
  renew, release and listener write checks), `holder` (`actor` as events.sh detects it, `kind`,
  `session`, `pid`, `pstart`: `ps -o lstart=` squeezed, so a reused pid is not the holder),
  `state` (`working`: claimed or woken, `work_ttl`, default 2 h; `listening`: a listener renews it,
  `ttl`, default 90 s), `claimed`, `renewed`, `listener` (`pid`, `pstart`; newest wins). Released:
  `state: free`, `released`, `previous` (the cursor stays).
- **Live** when it parses, the pid runs with its `pstart`, and `renewed` is within the state's
  TTL; otherwise anyone may take it: free, dead (`dead` or `reused`), expired (`ttl`, even with
  the pid alive).
- `agm coordinator show [space]` (the holder, its status, the session holding it when agm started
  that one, since and renewed; 0 live, 1 not; writes and logs nothing), `agm coordinator claim
  [--session ID] [--pid PID] [--kind K] [--ttl D] [--work-ttl D]` (prints the claim; 75 when live
  and held by another, naming the holder; the same session and pid again renews, same id, no
  event; **77 when `ANFS_RUN` is set**: a dispatched run never holds a lease), `agm session
  release [--claim ID] [--session ID] [--reason explicit|session-end|clear]` (0 also when the
  claim had lost it; never ends the session). The space is the one at `.`. `agm session ls
  --coordinator=yes` lists the sessions holding one, `wsm ls` its HARNESS and LEASE.
- **Events** (scope the space, subject `coordinator`, actor the caller's): `lease.claimed` (`claim
  kind session pid from previous`; `from` free, released, expired, dead), `lease.released`
  (`claim reason`), `lease.expired` (`claim holder why
  renewed`, written by the taker just before its `lease.claimed`). No event for a renewal.
- **`agm __listen [--type GLOB]... [--window 5s] [--max D] [--hook] --claim ID`** (plumbing, a
  harness adapter's): registers
  itself as the lease's listener (state `listening`), commits the pending cursor when it is this
  claim's (the woken session had its turn) or discards it (a new holder: the batch comes again:
  at-least-once), reads from the cursor (`anfs_event_follow_from`), and wakes on the types (default
  `ANFS_LEASE_WAKE`: `run.completed|failed|canceled|rejected|auth-required|resolved`,
  `approval.requested|done|failed|expired|refused` (not `.given`: its done or failed follows),
  `message.sent`; else the space's `agm.coordinator.wake`, and its `window`), never on the holder's own
  events. After the first, it gathers for WINDOW, then writes the pending cursor, sets the lease
  `working`, prints the batch (`<space>: N events since <time> (coordinator)`, a row per event with
  the title, rule or WHAT, at most 50 and then `... N more: wsm event ls --after <cursor>`, the page's) and exits
  0 (`--hook`: on stderr, exit 2, Claude Code's `asyncRewake`). Each tick (one a second, the FIFO
  tick): the holder's pid (`kill -0`), the lease line (still this claim and this listener), the
  window, `--max` (exit 3), and every third of the TTL a renewal (with the holder's `pstart`). A
  failed renewal is retried after 30 s, 60 s, 120 s, then every 5 min; the first failure and the
  recovery are logged once each (`anfs logs`; with `--hook` only there); the lease expires if it
  lasts past the TTL. Exit 1, nothing printed, when the holder ends, the claim is no longer the
  lease's, or another listener took over. Idle: about 0.1 s of CPU in 10 s with renewals.
- **Time** is `_anfs_lease_now`: with `_ANFS_TEST=1`, `_ANFS_LEASE_NOW` (a number or `@FILE`) is the
  clock (the tests' TTLs and back-off).
- **A harness's adapter** takes the coordinator for its session (`agm coordinator claim`) and runs `agm __listen --hook` for it; it is the harness's package, not core's. Claude Code's is anfs/claude's `~/.local/lib/wsm.d/claude/hook` (agents/06b, 06b2; its README: the entries, the spaces gate (an organisation's spaces/), the verified Claude Code process, candidates only at a space's root, the status line, the messages line). It sources core's libraries (`lease.sh`, `events.sh`: the layering rule) and reads what core records: the lease, the space's `coordinator.policy`, `agm message count --json`. First, in every entry, `anfs_space_enabled <space id>` (the space's `anfs:`, else wsm's `ANFS_WSM_ANFS`): `none` and it does nothing at all. Its events' actor is `claude:<session 8>` (events.sh's detection, its package's `meta.actor`); its per-session files are `$ANFS_STATE_HOME/claude/<session id>.{messages,lease}`.
- **The summary of what waits on the person**: anfsd's `summary.<host>` key in its KV bucket (runtime's `internal/land`: per space id the pending approvals and unhandled items, the oldest, the first two items as STEP WHAT; one compact line; anfs-1e99h Q7), kept in agm's state by agm's watch (`agm __mirror`: `~/.local/state/anfs/tools/agm/anfsd/summary`) and read there by `agm message count --json` (agm's hot path, one file read before its libraries load), what an adapter prints a session's messages line from.
- Tests: `packages/agm/tests/coordinator.bats`, `listen.bats` (holders are `sleep`s; a 0.05 s tick and
  waits for the listener's rounds), `listen-idle.bats` (the CPU bound is the difference of a 7 s and
  a 2 s run, children included); `events.bats` (`--cursor`); `files.bats`
  (the lock, the atomic write). The wsm helper redirects every `XDG_*`, the anfs and wsm homes
  and `XDG_RUNTIME_DIR`, unsets `ANFS_RUN`, `ANFS_EVENT_SPOOL_DIR`, `ANFS_ACTOR`,
  `CLAUDE*`, sets `ANFS_ANFSD_STATE_HOME`, and `wsm_guard`
  fails a test whose STATE would resolve outside its temp directory. `wsm/tests/coordinator.bats`:
  `sh/20-tools/wsm.sh` in bash and zsh, the recorded coordinator policy (`agm.coordinator`: invalid forms, no id, dry run), and that wsm writes and reports no Claude Code settings. The adapter's and the
  settings writer's tests are anfs/claude's (`packages/claude/tests/`, run against the core
  checkout beside stack).

## The bus (anfs/nats, anfs/anfsd)

**Not in the base** (`anfs/system`): the `bus` stack installs it (the `ui` stack, the
dashboard running on it). `lib/anfs.d/nats/bus.sh` (anfs/nats's, one link) holds the bus's definitions,
shared by anfs/nats's and anfs/anfsd's hooks, `anfs bus`, agm's run and message commands and `anfs event validate`
(which finds anfsd through it, a fail row without it, fix `ppm install anfs/anfsd`: core's code names
no stack of another source; `system.bats` holds it to that): the service specs, NATS's users and server.conf
(`anfs_bus_nats_*`), anfsd's binary (`anfs_bus_anfsd_bin`: ANFS_ANFSD_BIN or the release).

**Several hosts, one bus** (anfs-io/docs `units/remote-agents/03-one-bus/`, the event spec 0.50.0;
anfs/dvm's joins, anfs-u8krt). Every event carries `host` (events.sh's `anfs_event_host`:
`ANFS_HOST`, anfs.env's, else the short host name, lower-cased; the spec's `host.form`). A host is
alone (the default), a hub (`ANFS_NATS_HUB=true`: a leaf listener on `ANFS_NATS_LEAF_LISTEN`, one
address, never a wildcard) or a leaf of the hubs it joined, in nats.env. **A host reaches a hub
only through an approved join, on its own key**: no shared password, no other leaf user (the
old `ANFS_NATS_LEAVES`, `ANFS_NATS_LEAF_URL`, `ANFS_NATS_HUB_NAME` and `ANFS_NATS_JOINS` are read
no more, a warning each). Each host's NATS is its own JetStream domain, named after the host. **A
star**: each host keeps its own `ANFS`; the hub stages each leaf's (anfsd's `ANFS_SRC_<device>`,
from link.env's `ANFS_NATS_SOURCES` and `ANFS_NATS_SOURCE_SPACES`) and its `ANFS` takes the
leaf's spaces from there, on the hub (a leaf may name any subject for a delivery: the second,
local filter is the one that counts); a leaf's anfsd records each hub it joined by space
(durable `anfsd-recorder-<device>-<space id>` on the hub, inbox prefix `_INBOX.<device>`) into
its own `.bus.jsonl`, its own events skipped by id. No stream sources one that sources it, so
nothing loops; the leaf's remote denies `anfs.>` both ways.
**On the hub each leaf is its own NATS account** (anfs-u8krt, proposal 12; config-file
accounts, nothing new to run): the hub's users and streams are in its account `HOST`, a leaf
with an active join in `DEVICE_<device>` (its record's `identities.bus` as its nkey, leaf
connections only; the local users STANDARD only, so a hub without leaves takes no leaf connection), and
nothing crosses between them but what they export and import (`anfs_bus_device_names`), all
named after the leaf's spaces or itself: `HOST` gives the leaf its recorder's consumers on
`ANFS` (create filtered to the space, fetch, info) and their acks; the leaf gives `HOST` its
stream's API (`$JS.<device>.API.>`), its source's deliveries (`$JS.S.<device>.>`, anfsd's
deliver prefix) and their flow control (`$JS.FC.<device>.>`: the leaf renders NATS's
`js_ack_fc_v2`, which names them by its domain); `NONE` gives it a `$JS.API.INFO` that nothing
answers (else NATS adds JetStream's default import, whose "not enabled" races `HOST`'s answers).
So a leaf reaches no other consumer's acks (NATS checks no permission on a leaf's `$JS.ACK.>`:
why accounts), no other leaf's deliveries, no inbox or subject of the hub's. Not its spaces'
subjects either: a leaf may name another subject than the one sent (a `$JS.ACK` reply's
`@<subject>`), so its events reach the hub only by the sourcing, and the staging stream's local
filter still counts. A hub with no leaves renders only `HOST`; a host that is no hub has no
accounts (NATS's `$G`): its store moves between `jetstream/$G` and `jetstream/HOST`, NATS
stopped, when it becomes a hub or stops being one (`anfs_bus_nats_load`: the install, `anfs bus
start|restart|reload nats`). `packages/dvm/tests/bus.bats` proves it against a leaf that obeys
no rules of its own (`rawleaf.py`): ack, nak, term and `+NXT` of the hub's recorder and of
another leaf's consumer reach nothing. A leaf's NATS has a remote per hub it
joined, signed with its key (`ANFS_NATS_HUBS`). Rendered from `dvm __bus` (`anfs_bus_joins`). A
host may be a leaf in one join and the hub of another. `anfs bus reload nats`: render, then
SIGHUP; a restart when the leaf listener, the feature flags or the accounts changed (NATS's
reload keeps a leaf on the account it was bound to, even a revoked one).
`link.env` (0600, beside server.conf) is what anfsd and `anfs bus` read: `ANFS_NATS_ROLE`,
`ANFS_NATS_HOST`, `ANFS_NATS_DOMAIN`, `ANFS_NATS_SOURCES`, `ANFS_NATS_SOURCE_SPACES` and
`ANFS_NATS_LEAF_ADDR` (hub), `ANFS_NATS_HUB_DOMAIN` and `ANFS_NATS_HUB_URL` (a leaf: its first
hub), `ANFS_NATS_HUBS`. `anfs bus status` has link rows: a hub's per leaf (up or down, its
staging stream's source lag, last seen from /jsz's `active`), one per hub joined (up or down,
last seen up). Dispatch acts only on this host's events.
**Severity** (the event spec 0.50.0, the `severity` extension): `debug`, `info`, `warn` or `error`.
`anfs_event_log --severity LEVEL` writes it; without, the verb says (`failed`, `refused`, `denied`:
`error`; any other `info`), and the reader gives an event that has none the same (`EV_SEVERITY`),
so every event has one. `lease.expired` is `warn`. `events ls --severity=warn+` is warn and above,
`--domain` the type without its verb (`package`), `--source` the source.

`anfs event ls` adds a HOST column when more than one host's events are listed.

The event log on NATS JetStream, for programs (anfsd's consumers, the ui in its container): every line of every month file is published, as it is, exactly once per event id. NATS is the
broker; anfsd (anfs-io/runtime, Go) ships, dispatches and supervises ("Dispatch"), and renders the
report file; it is not a broker. The plan is anfs-io/docs `units/agents/02-daemon/` (02a, 02b, 02c).

| | |
| --- | --- |
| Subjects | `anfs.<scope>.<type without io.>`, one shape for every organisation (the spec, "Subjects on NATS"): `anfs.tkj76y3nfx.anfs.run.completed`, `anfs.machine.anfs.source.pulled`, `anfs.m2vq7cfr4k.cnfs.partitia.report.filed`. Filters: a space `anfs.<id>.>`, an organisation `anfs.*.cnfs.>` (anfs's own `anfs.*.anfs.>`), a kind `anfs.*.anfs.report.>`. Structured mode only: the body is the event, `Content-Type: application/cloudevents+json`, `Nats-Msg-Id: <id>` |
| Stream | `ANFS`, subjects `anfs.>` (every organisation's), file storage, limits retention, discard old, `max_age` 90 days, `max_bytes` 1 GiB, duplicate window 24 h (anfsd.env), a max message size that refuses a body over 4095 bytes with the two standard headers (anfsd sets it: NATS counts headers in it; the recorder checks the body itself). A bounded window: the files keep everything |
| NATS | `127.0.0.1:47222` (not 4222, which apps in containers publish), monitoring `47223` (nats.env). Users `anfsd` (publishes, manages the stream), `admin` (the person, through `anfs bus nats`), `reader` (subscribes `anfs.>`, its own consumers on `ANFS`; never publishes `anfs.>`; the ui's, consumer `ui`), and **a publisher per organisation** in `ANFS_NATS_ORGANIZATIONS` (nats.env; none by default: `cnfs`, `lgat`), named after its namespace: publishes `anfs.*.<organisation>.>` only (never `anfs.*.anfs.>` or another organisation's), reads as `reader` does, never manages a stream |
| STATE | `~/.local/state/anfs/tools/nats/` (0700): `server.conf` (0600, rendered: never edit), `users/<user>` (a password each, 64 hex, made once; an organisation's too), `port`, `jetstream/`, `nats-server.log` (macOS). `~/.local/state/anfs/tools/anfsd/`: `cursors.json` (`{"<scope>/<YYYY-MM>.jsonl": <byte offset>}`), `anfsd.pid`, `anfsd.log` (macOS), `runs/<run id>/` ("Dispatch"), `podman.json` (podman's state), `post-merge/<source>/` (the suite after a merge: `status.json`, `reports.json`, `<commit>/output.log`, `<commit>/result.json`) |
| DATA | `~/.local/share/anfs/tools/nats/<version>/{nats-server,nats}`, `~/.local/share/anfs/tools/anfsd/<version>/anfsd`, linked from `~/.local/bin`; the downloads in `~/.cache/anfs/tools/{nats,anfsd}/<version>/` |
| Services | `lib/anfs/service.sh`: launchd `io.anfs.nats`, `io.anfs.anfsd` (`KeepAlive`, `ThrottleInterval` 10); systemd user `anfs-nats.service`, `anfsd.service` (`Requires=`/`After=` NATS, `KillMode=process`: a stop leaves its runs alone; `Restart=on-failure`, `RestartSec=5`). Normal priority on both (no `ProcessType`, `Nice=` or IO class): anfsd's runs inherit it. Written by the packages' `post_install` (absolute paths, the install's PATH and HOME), removed by `post_remove`. On Linux, running without a login needs systemd's linger: the package anfs/linger (anfs-fdl9a; nats, anfsd and herdr depend on it, so it is in their plans, with a `hook` line when it would turn linger on, and in `ppm list`) turns it on in its install, and loading a unit still does when it is off (a no-op once the package has; `anfs_service_linger`, anfs-bfq9): `loginctl --no-ask-password enable-linger $USER` (polkit's `set-self-linger`, allowed to an active session's user), then `sudo -n` the same, else the one-line `sudo loginctl enable-linger $USER`; either outcome (`linger enabled: the bus runs without a login`, or that line) said through ppm's `user_notice`, so `stm install`'s `-q` run says it too; never a prompt, never a failed install. `ANFS_LINGER=false` (anfs.env) leaves it alone. What was tried is `~/.local/state/anfs/linger` (`<enabled|refused|optout> TAB <epoch> TAB <how, or what refused>`; a refusal in the last minute is not tried again, so the second hook of an install is quiet), and `anfs bus status`'s `linger` row says it. With no user manager at all (`su -l`), the load turns linger on first and waits up to 10s for the manager it starts, then goes on: an install from `su -l` works when `sudo -n` does (polkit refuses a session that is not active). The reverse is `anfs_service_linger_off` (anfs/linger's `post_remove`, so `ppm remove` and `ppm implode`, and `anfs implode` after ppm's for a record no package undid): only when the record says `enabled`, the same tries with `disable-linger`, else the one line `sudo loginctl disable-linger $USER`; linger on before anfs stays on, `ANFS_LINGER=false` leaves it, a reinstall changes nothing, and the record goes once it is off (a refusal keeps it for the next try). With no user manager yet and linger on already (the package's install, just before), the load waits for the manager the same way. A unit systemd could not enable and start (no user manager: an install from `su -l`) fails the package's install (anfs-2y2l): its tracker says `failed:`, `ppm list` says `failed`, and the next install (a dependency, `--if-missing`, a stack's) does it again; `anfs bus up`/`restart` say `failed`, exit 1. macOS with no GUI session is a warning (launchd loads it at the next login). A loaded agent (a service's or a timer's) is booted out, then bootstrapped again: bootout returns before its job has exited, so a refused bootstrap is tried again while `launchctl print` still finds the old job, for `_ANFS_SVC_UNLOAD_WAIT` seconds (30), then 3 tries a second apart; one that was loaded and could not be loaded again is a failure (exit 1, launchctl's reason and the `launchctl bootstrap gui/<uid> <plist>` that loads it), never the "no GUI session" warning (anfs-68da4: `anfs ui restart` gave up after 2s and left the ui unloaded). Without the gui domain nothing is unloaded (`print` of the label fails first). The toolkit API's agent (`rpc.sh`) waits the same way. In a job's sandbox (`ANFS_AGM_SANDBOX`, agm's dowel, anfs-1v8a2: its own XDG homes, HOME the user's own) nothing is written, loaded, stopped, removed, restarted or signalled, here or in `rpc.sh` (paths.sh's `anfs_host_ok`, one message naming the job, 1; anfs-xdfw1), and every command declared `cli_cmd ... --host` is refused by cli.sh before it runs (anfs-dvzsb: ppm's, pcm's and tsm's changes, `anfs ui`, `anfs bus`, `anfs service up|down|restart`, `anfs migrate`, `anfs implode`, pmm's networks and implode, `agm apply`, psm's skill changes; `anfs tool validate`'s host row lists a tool's), tart's changes in tart.sh; the reads and `-n` go on, and a HOME of its own (a test's) is no sandbox's. No override: a job's own instances are tailor's (anfs-f0rz0). The same for what the host's anfsd must see (anfs-1e99h Q11): an event it acts on goes to the sandbox's own event log, never shipped, and a key needs the host's NATS, so paths.sh's `anfs_bus_ok` refuses those acts in one line: the commands declared `--bus` (agm's `message answer`, `message send`, `dispatch pause|resume`, `route apply`; wsm's `projection apply`), and through cli.sh's `cli_guard bus` where the arguments alone say so (`session create --event`, a headless `session remove`). The sandbox isolates anfs's tools, not the commands a person types (anfs-dvzsb Q4 a) |

- **Pinned binaries** (`lib/anfs/pins.sh`, `packages/<pkg>/pins.yml`: repo, version, the asset's
  name, the program's path in it (`bin:`), or a directory in it kept whole (`dir:`; anfs/ventoy's
  release), a sha256 per platform, optionally `platforms:`): `anfs_pin_fetch` downloads once,
  checks the sum (a mismatch fails naming both and deletes the file), unpacks into DATA. A
  package's hook may call it at install (nats, anfsd), or its tool when first needed (ventoy,
  from `~/.local/lib/anfs/tools/ventoy/pins.yml`).
  `packages/<pkg>/tests/pins [--print]` fetches the real assets and checks or prints their sums:
  by hand when bumping, never in bats. anfsd's sums come after its release (anfs-io/runtime's
  `release.yml`, a `v*` tag); until then `ANFS_ANFSD_BIN` (anfsd.local.env: a build from source) is
  what anfs/anfsd runs, and `anfs bus status` says `from source`.
- **The shipper** (anfsd): fsnotify on `events/` and each scope plus a 30 s reconcile; complete
  lines only; a cursor per month file, written (temp, fsync, rename) only over the prefix NATS
  acknowledged; `Nats-Msg-Id` the event id, so a resend after a crash is dropped; at most 256
  awaiting acks, 100 events/s per scope (burst 1000). A line that is not an event is logged once
  and stepped past. NATS down: backoff 1, 2, 5, 10, 30 s, one log line per change, logging
  unaffected. It reads only `<YYYY-MM>.jsonl`, never the recorder's `.bus.jsonl`.
- **Publishing directly** (another organisation, the spec's "The publish contract"): as its organisation's user,
  on `anfs.<scope>.<type without io.>` agreeing with the event's source and type, the event as the
  body (at most 4095 bytes, the canonical form), `Content-Type: application/cloudevents+json` and
  `Nats-Msg-Id: <id>`, a JetStream publish that waits for its ack.
- **The recorder** (anfsd): its durable consumer `anfsd-recorder` on `ANFS` (`anfs.>`, deliver all
  when first made, explicit ack). An event whose id is already in its month's files (the spool's
  or the `.bus.jsonl`) is acked and not written: so everything the shipper published is skipped.
  Otherwise its canonical form is appended to `<scope>/<YYYY-MM>.bus.jsonl` in one `O_APPEND`
  write, then acked. An invalid event, or one on a subject its source and type do not give, is
  logged once and terminated. Complete within the stream's retention (90 days).
- **Podman** (anfsd, 02c): one child, `podman events --format json --filter type=container
  --filter type=pod`, from now; the events above ("Events"). Podman away (not installed; on macOS
  the machine stopped): the child ends and is started again after 5, 10, 30, then every 60 s, one
  log line per change, never a loop; up 2 s (or a line read) is connected, up a minute resets the
  backoff. `ANFS_ANFSD_PODMAN=off` (anfsd.local.env) never runs it. Tests use a fake podman printing
  recorded lines (anfs-io/runtime's `internal/testfake`), never the real one.
- **Notifications** (anfs-hgiui): one notifier, `anfs notification send "<title>" "<message>"` (anfs/core's
  `lib/anfs/notify.sh`): `ANFS_NOTIFY_CMD` (anfs.env; run by `sh`, the text in `ANFS_NOTIFY_TITLE`
  and `ANFS_NOTIFY_MESSAGE`, never on its command line), else terminal-notifier (preferred:
  osascript exits 0 when macOS hides its notification) or osascript on macOS, notify-send with the
  session bus on Linux; `ANFS_NOTIFY=off` drops them. One line says `sent`, `dropped` or `failed`
  (exit 0, 0, 69 for no notifier, 1 for a notifier that failed; `--json` an item line), `-n` which
  notifier, and each one sent, dropped or failed is a `notify:` line of anfs's log with the reason.
  Which of the bus's events are told is **off until a space turns it on**: `anfsd.routes`' `- {on:
  <type>, notify: person}` (anfsd v0.10.0: `on:` as a `wake:` rule's). anfsd's consumer
  `anfsd-notify` (the rules' subjects, `bus.tested`, `approval.>` while a rule names
  `approval.requested`) gathers a space's events for 10 s into one notification (an approval
  answered meanwhile is dropped, logged), at most one a minute per space, and runs `anfs notification send
  --json --from anfsd --group anfs-<scope> -- <title> <message>`; its state is
  `~/.local/state/anfs/tools/anfsd/notify.json` (`state`, `via`, `error`, `sent` today, `rules`, `test`). With
  several hosts, the hub (or a host alone) tells of every host's events, the host named; a leaf
  of none. `anfs bus test` sends a `bus.tested` through the whole path and says what came
  of it. Tests use a fake notifier or `ANFS_NOTIFY_CMD`, never a real one.
  **Web Push** (anfs-k8nhl), its second channel: `anfs notification send` (the group's default, `send`) also
  pushes to each of this host's subscriptions (`anfs subscription list|create|remove`,
  `$ANFS_STATE_HOME/notify/subscriptions/<id>.json`, the id the endpoint's SHA-256's first 12
  hex digits; created by the ui's Notify me here through RPC), the payload `{"title","link"}`
  only (`--link`, a path of the ui, default `/`), and `"app_badge"` with `--badge N` (what
  waits on the person: the ui's service worker puts it on the installed app's icon; anfs-mhofg), RFC 8291 aes128gcm with a VAPID ES256 token
  (`lib/anfs/webpush.sh`: openssl's CLI, LibreSSL's too, and curl), Topic the group. The key
  pair by name (`ANFS_NOTIFY_VAPID_PUBLIC_KEY`, `ANFS_NOTIFY_VAPID_PRIVATE_KEY`): the
  environment, else `$ANFS_SECRETS_CMD get <name>`; the private one only when there is someone
  to push to, never printed or logged. An endpoint must be https at a host
  `ANFS_NOTIFY_PUSH_HOSTS` names (the push services); a 404 or 410 removes its subscription.
  One item line still: `sent` when either channel delivered, the detail naming both
  (`terminal-notifier; web-push 2 of 2`); 69 only when neither has anywhere to send.
  `anfs notification show` is the channels and the public key (the ui's read). Tests use a fake curl
  and a fake secrets command, never a push service or a real key (`packages/core/tests/webpush.bats`,
  RFC 8291's worked example).
- **`anfs bus`** (anfs/anfsd's `anfs-bus`, the package seam):

| Command | Does |
| --- | --- |
| `anfs bus status` | `SERVICE STATUS DETAIL`: `nats` (healthz, the version, the ports, the organisations' publisher users), `jetstream` (the stream ANFS: messages, size, first and last; another stream on `anfs.>` is a fail), `anfsd` (the service, its pid, its version, `release` or `from source`), `shipper` (a `lag` row per scope with lines past the cursor), `recorder` (the consumer `anfsd-recorder`: pending and awaiting ack; missing while anfsd runs is a fail: an anfsd before v0.4.0), `dispatch` (the rules loaded, disabled, `off` (`dispatcher: none`, said only when there are some) and invalid, from `anfsd routes --json`; the runs working, queued and held, from their records; an invalid rule is a fail), `harness <name>` (one per harness a rule uses: found on PATH, its `--version`; agy's is never asked: it hangs), `podman` (from `~/.local/state/anfs/tools/anfsd/podman.json`, while anfsd runs: `ok` connected, `away` with podman's error and the next try, `off` for `ANFS_ANFSD_PODMAN=off`; neither `away` nor `off` fails the exit: on macOS a stopped podman machine is normal), `notify` (from `notify.json`, while anfsd runs: `ok` with the notifier, how many were sent today and the notify rules loaded (`no space turns any on` for none), `off` with why (`ANFS_NOTIFY=off`, a leaf: the hub notifies), `unavailable` with why (no notify-send), neither failing the exit; `failing` with the notifier's error is a fail), `linger` (Linux: `ok`, or `off` with `sudo loginctl enable-linger <user>` and what the install tried: `install tried <when>: loginctl: <why>; sudo -n: <why>`, `install turned it on <when> through <how>; it is off now`, or `install has not tried`; `off` and soft when `ANFS_LINGER=false`), `inbox` (what waits on the person, counted through anfsd's library: `N waiting (A approvals, U unhandled), oldest ...`, a policy change named, `(agm message ls --to person)`; waiting is not a failure), and `post-merge <source>` (one per `~/.local/state/anfs/tools/anfsd/post-merge/<source>/status.json`: `ok` with the last pass's commit and summary line, `failed` with the summary or the detail and the report, `running` with the commit, the last and what is queued; `failed` and `running` do not fail the exit, an unreadable file does); no `session watch` row: the watch is agm's own service (anfs-1e99h Q8: `agm installation validate` has its row). Exit 1 when one is not `ok`. `--json` |
| `anfs bus up\|stop\|restart [nats\|anfsd]` | load, unload (it starts again at the next login), or write again and load; both when none is named, NATS first up and last down. `restart nats` renders `server.conf` from nats.env first; `restart anfsd` writes `ANFS_ANFSD_BIN` or the release into the unit |
| `anfs bus reload` | SIGHUP to anfsd: it reads the dispatch rules again (a `source.pulled` does too) |
| `anfs bus test [--wait S]` | a `bus.tested` in the machine scope, through the shipper, the stream and anfsd's notify sink to `anfs notification send`, whatever the rules; waits (30 s) for `notify.json`'s `test`: `sent` exit 0, `dropped` or `failed` with why exit 1, no answer a fail naming the likely cause; on a leaf published, not waited for (the hub tells you); anfsd down 69 |
| `anfs bus logs [nats\|anfsd] [-f]` | the log files (macOS) or `journalctl --user` (Linux) |
| `anfs bus nats -- <args>` | the nats CLI with `NATS_URL` and the admin user in its environment, never on its command line: `anfs bus nats -- stream info ANFS`, `-- sub 'anfs.>'` |

- Under the toolkit API (`bus` is a group), `status` and `logs` without `-f` are reads.
- Tests: core's bats stub `curl`, `launchctl`, `systemctl` (`_ANFS_SERVICE_OS`, `_ANFS_PIN_PLATFORM`
  pick the platforms) and never start a service or reach the network; anfs-io/runtime's Go tests
  run an embedded nats-server, and its `go/test/e2e.bats` the pinned one in a temp HOME.

## Dispatch (anfsd, `agm`)

A space's `space.yml` says which events wake its coordinator; anfsd (anfs-io/runtime) starts a
headless run of it with the rule's prompt, in a job of its own, and watches it, and lands what it committed once the person approves. The plans
are anfs-io/docs `units/agents/02-daemon/02b-dispatch.md`, `02d-safe.md` (a run's spool and
stamp, the environment, what a harness loads, backpressure, `anfsd.dispatcher`) and
`units/agents/04-inbox/plan.md` (landing, approvals; answered with `agm message`, anfs-iwpr3).

```yaml
# agm: the space's coordinator, the routes that wake it, what its agents' sessions get, the hooks around them
agm:
  coordinator:                     # what its headless runs get (concurrency and queue: per space)
    {harness: claude, model: opus, concurrency: 1, queue: 10, budget_usd: 10}
  routes:                          # which events wake it (agm publishes them on the bus: agm route apply)
    - name: fix-core-report        # [a-z0-9-], unique in the space
      enabled: false               # optional (default true): valid, shown, never run
      on: {type: report.created, subject: "r-*", data: {to: file, package: "anfs/*"}, space: anfs}
      wake: coordinator            # the only wake: a headless run of the space's coordinator
      model: opus                  # optional, as budget_usd: over agm.coordinator's
      harness: claude              # optional: agm.coordinator's
      job: {name: "fix-{{subject}}", repos: [core]}   # agm job new; or none (the default)
      prompt_file: prompts/report-created.md            # or prompt: (exactly one)
      args: [--effort, high]       # optional: more of the harness's options
      timeout: 2h                  # default 1h, at most 12h
      rate: 20/h                   # starts per rule (N/s, N/m, N/h, N/d)
      stale: 24h                   # an older event is not acted on
      retries: 0                   # 0 to 2, after a failed exit only (30 s, then 2 min apart)
      overflow: delay              # delay (default) | reject: what a full queue or a spent rate does
      hold: 20                     # most runs of this rule held at once (default 20, 0 to 200)
      land: [merge, install]       # optional: the steps after a run with commits (merge first; install, push)
      verify: [anfs, work, run, "{{job}}", core, --, packages/core/tests/all, --changed, main, --rerun]   # required with land:

# anfsd: what the person is told of, who approves landing a run, what a dispatched run may reach
anfsd:
  approvals:                       # who answers each land: step: person (the default) or auto (anfsd)
    merge: person                  # in force only once the person accepts it (below)
    install: person
    push: person
  access:                          # beyond the job, what this space's dispatched agents may reach
    - {path: ~/.local/share/anfs/sources, mode: read}   # ~ and $VAR expanded; relative: from the space
  routes:                          # which events you are told of (anfsd's own: anfs bus route list)
    - {on: approval.requested, notify: person}
  post_merge:                      # optional: a source's suite, run on its main each time main moves
    core: [packages/core/tests/all, --slow, --rerun, --no-timing]   # a path in the checkout, or a program on anfsd's PATH
  dispatcher: anfsd                # optional: anfsd (default) | none (another tool dispatches this space)
```

- **One parser, anfsd's**: `anfsd routes [--json] [--notify] [space.yml...]`, read by `agm route
  list` (the routes that wake the coordinator, `agm.routes`) and `anfs bus route list` (`--notify`:
  the notify routes, `anfsd.routes`; anfs-gptfs Q25 with Q33 b). The routes come from every
  installed space with an id (wsm's projection on the bus: `wsm projection apply`), `agm.routes`
  from agm's (`agm route apply`), at anfsd's start, on `anfs bus reload` (the projections published again,
  then SIGHUP), when a projection changes and on a `source.pulled`; a wake route in
  `anfsd.routes`, or a notify route in `agm.routes`, is invalid (the reason says where it goes). A rule that fails is `invalid` (the reason in
  `--json`) and not loaded; the space's others load. Refused: an unknown key, an unknown template
  name, `on.type` matching `run.*` (a run would start runs), `anfsd.access` at `/` or `$HOME` itself, and in `args:` anything
  that skips permissions or overrides what anfsd hands the harness (`--dangerously-skip-permissions`,
  `--auto`, `--permission-mode`, `--settings`, `--add-dir`, `--sandbox`, `--tools`, `--mcp-config`,
  `--plugin-dir`, `--bare`, ...), `land:` with a step that is not merge, install or push, out of
  order, not starting with merge, or with `job: none`, `land:` without `verify:` (and `verify:`
  without `land:`), a `verify:` program not on anfsd's PATH. An `anfsd.approvals` with another step or
  value is invalid, said in `--json` (`approvals_error`), and read as all `person`; a
  `anfsd.post_merge` that is not a map of a source to a non-empty argv (no templates; the program a
  clean relative path or on anfsd's PATH) is none, said in `--json` (`post_merge_error`). Statuses: `ok`, `invalid`, `disabled`, `unavailable` (valid,
  but this machine lacks a program it needs: its harness on anfsd's PATH, or `agm`
  (`agm job`, agm's since anfs-x11ls) for a `job:`; not loaded, the reason says what to install; `anfs bus status`'s
  dispatch row says `unavailable`, exit 1; a disabled rule stays `disabled`, with the same as a
  warning), `unenforced` (pi: no permission system), `partial` (opencode, antigravity: no
  read/write split), `off` (valid, but the space says `anfsd.dispatcher: none`).
- **Spend, and the kill switches** (anfs-f03d; anfs-3cvx decision 7: in anfsd, no proxy), checked
  before every start, so they hold runs back and drop none: **the pause**, the bus's
  (anfs-1e99h): `dispatch.pause` in an owner's KV bucket (`{"paused","since","by","reason"}`; the
  newest by since holds, a pause winning a tie): `agm dispatch pause [--reason T]` and `agm dispatch resume` write
  agm's, `agm dispatch show` says it as anfsd reads it; while it says paused no run starts, queued ones
  wait, working ones go on (`agm session remove`). anfsd fails closed: the bus unread, a bucket not
  yet read, or no `dispatch.pause` anywhere, and no run starts. No file: `anfsd migrate` moved an
  older anfsd's flag (`~/.local/state/anfs/tools/anfsd/paused`) into anfsd's bucket. **The breaker**:
  `ANFS_ANFSD_BREAKER` (3) runs failing in a row on this machine (exit, timeout, spawn, job) write
  anfsd's own bucket's `dispatch.pause` (by anfsd); a completed run or a resume resets the count. **The budget per event**: a run's cost is its harness's figure (claude's
  `total_cost_usd`; a run with a budget whose harness said nothing is charged its whole allowance,
  `cost_estimated`), kept in `run.json` (`cost_usd`) and summed per trigger event across its runs
  (retries, redispatches); a run whose event has spent its `budget_usd` (the rule's, else `agm.coordinator`'s) is `run.rejected
  reason=budget`, and a run that starts gets what is left as `--max-budget-usd`. **The daily
  ceiling** `ANFS_ANFSD_DAILY_USD` (20; `off`): this machine's spend over 24 h, plus the working runs'
  allowances, plus the next run's, stays under it, else nothing starts until older spend leaves the
  window. `run.completed`/`run.failed` carry `spent_usd` (and `spent_estimated`). `anfs bus
  status` has a `pause` row while the flag is there (exit 1).
- **The trace** (anfs-3cvx decision 6): an event with a `traceparent` (and `tracestate`) gives its
  run `TRACEPARENT` (and `TRACESTATE`), which `claude -p` and its children read; anfsd's own never
  passes.
- **Runs as systemd units** (Linux, `ANFS_ANFSD_RUN_UNITS=systemd`; anfs-3cvx decision 4): a run is
  `systemd-run --user --wait --unit=anfs-run-<run id>.service --collect` with
  `KillMode=control-group`, `RuntimeMaxSec` (timeout plus 30 s), its environment by `--setenv`
  and its output appended to `out.log`; a timeout and `agm session remove` are `systemctl --user kill
  --kill-whom=all` on the unit (`unit` in `run.json`). The default, and macOS, is a process group.
- **Templates** in `job.name` and the prompt: `{{id}}`, `{{type}}`, `{{subject}}`, `{{time}}`,
  `{{space}}`, `{{actor}}`, `{{data.<key>}}`, `{{run}}`, `{{job}}` (the last two not in
  `job.name`); in `job.name` a value is lowered and anything outside `[a-z0-9-]` becomes `-`.
- **Another organisation's events** (`on.type: cnfs.*`, the short type): `on.data` and `{{data.<key>}}`
  read top-level string values only; a key whose value is not a string (another layer's data is
  any JSON object) never matches and renders empty.
- **A run**: the durable consumer `anfsd-dispatch` (filters: each rule's `anfs.<space id>.` plus
  the layer (`anfs.` for an anfs short type; none for another layer's, whose short type starts
  with it) and the type's literal tokens (`run.*`: `anfs.<id>.anfs.run.>`; `cnfs.*`:
  `anfs.<id>.cnfs.>`; a glob starting with a wildcard: `anfs.<id>.>`), and
  `anfs.machine.anfs.source.pulled`) gets the event; one run per rule and
  event id (a redelivery finds the record, a rejection included, and is acked). The guards, in
  order: `stale` and `loop` (the event's `actorrun`, else its actor, is a run of this rule), each
  a final `run.rejected`; then `rate` and `queue` (no free slot and `queue:` runs waiting), which
  **hold** the run under `overflow: delay` (below) and reject it under `overflow: reject`. Then the
  record `~/.local/state/anfs/tools/anfsd/runs/<run id>/run.json` (UUIDv7), the
  event's line `event.json` and the prompt are written, `run.submitted`, and the message acked.
  It starts when its space has a free slot (`agm.coordinator.concurrency`) and this machine has one (`ANFS_ANFSD_MAX_RUNS`, anfsd.env,
  default 2): `agm job new <job> <repos>` (a job this run made on an earlier try is reused; any
  other existing job is `run.failed reason=job`), then the harness in its own session (setsid),
  cwd the job (`job: none`: the space's directory, read-only, a TMPDIR in the run's directory),
  stdin `/dev/null`, output `out.log`, with the environment below: `run.working` (job, branch). The prompt is the rule's, then anfsd's footer (who it
  is, the rule, the event, the job, what it may not do, "end with a summary").
- **Ends**: `run.completed` (exit 0; `commits` per repo ahead of main, `summary`: the final
  answer's last 1500 bytes; with `land:`, after its steps: `landed`, `skipped`), `run.failed`
  (`reason`: `exit`, `timeout`, `job`, `spawn`, `orphaned`, and with `land:` `verify`, `merge`,
  `install`, `push`, `expired`; `exit`), `run.canceled` (`by`; `reason: refused` when a step was).
  Without `land:` the job stays for the person to review, merge and remove. A run is a task: never restarted (`retries:` aside). Timeout: SIGTERM to the group,
  SIGKILL 30 s later. anfsd stopped or restarted leaves runs running (their own sessions;
  `KillMode=process`): at start it adopts every `working` run whose pid is alive with the start
  time it recorded (checked every 10 s while there are any), and ends the rest from the exit status
  their wrapper left, else `orphaned`.
- **The environment is an allow-list** (02d): from anfsd's own only `PATH`, `HOME`, `USER`,
  `LOGNAME`, `SHELL`, `LANG`, `LANGUAGE`, `LC_*`, `TZ`, `TERM`, `__CF_USER_TEXT_ENCODING`, the
  `XDG_*` paths, `ANFS_*` (not `ANFS_JOB`, `_ANFS_JOB_SAID` or the per-run names; `ANFS_ANFSD_*` are
  the daemon's) and, for claude only, its credential (`ANTHROPIC_API_KEY`,
  `CLAUDE_CODE_OAUTH_TOKEN`). anfsd sets `TMPDIR`, `agm job env <job>`'s variables,
  `ANFS_ACTOR=<harness>:<the run id's last 8>`, `ANFS_RUN`,
  `ANFS_EVENT_FILE` (event.json), `ANFS_EVENT_SPOOL_DIR` (the run's spool, "Events"),
  `GIT_TERMINAL_PROMPT=0` and an empty `credential.helper` through `GIT_CONFIG_COUNT`/`KEY`/`VALUE`
  (after any the job sets: every helper of the system and global config is reset, macOS's
  `osxkeychain` included), claude's `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1`, and the harness's own.
  So `SSH_AUTH_SOCK`, `GH_TOKEN`, `GITHUB_TOKEN`, `GIT_ASKPASS`, `AWS_*` and the rest never reach a
  run. anfsd's own `agm job new|path|env` get the same list.
- **The harnesses** (anfs-io/runtime `internal/harness`; access per plan 02's decision 5):

| Harness | Command | Access |
| --- | --- | --- |
| claude | `claude -p --output-format stream-json --verbose --permission-mode dontAsk --settings <run>/claude.json --setting-sources= --strict-mcp-config [--bare] --add-dir <path>... [--model M] [--max-budget-usd N] --name <rule>:<run> -- <prompt>` | `claude.json`: `permissions.allow` (`Read` of every path, `Edit`/`Write` of the write ones, `Bash`), `permissions.deny` (`Bash(<cmd>)` and `Bash(<cmd>:*)` for each denial), `sandbox` (`enabled`, `failIfUnavailable`, `allowUnsandboxedCommands: false`, `filesystem.allowWrite` the write paths and the run's spool, `filesystem.denyRead` the credential files, `credentials.envVars` its own key denied), `claudeMdExcludes` |
| opencode | `opencode run --format json --dir <cwd> [--model M] <prompt>` | `OPENCODE_CONFIG_CONTENT`: `permission.external_directory` (each path and the spool allow, `*` deny), `permission.bash` (the denials deny); `OPENCODE_DISABLE_PROJECT_CONFIG`, `OPENCODE_DISABLE_CLAUDE_CODE`, `OPENCODE_DISABLE_EXTERNAL_SKILLS`, `OPENCODE_PURE` |
| pi | `pi -p --mode json --no-extensions --no-mcp --no-skills --no-prompt-templates --no-approve [--model M] [--tools read,grep,find,ls,bash] -- <prompt>` | none (the read tools only when the rule writes nothing) |
| antigravity | `agy -p <prompt> --sandbox --add-dir <path>... --print-timeout <s>` | its sandbox (the spool one of its directories); no read/write split |

- **What is enforced, and what is only documented.** An environment variable is a convenience the
  agent could undo; the real stops are claude's:

| Path to a credential | claude (sandboxed Bash) | opencode, pi, antigravity |
| --- | --- | --- |
| `SSH_AUTH_SOCK`, tokens in the environment | **enforced**: not in the environment; its own key also unset in Bash (`sandbox.credentials.envVars`) | removed from the environment |
| key and token files: `~/.ssh`, `~/.config/gh`, `~/.git-credentials`, `~/.netrc`, `~/.claude/.credentials.json`, `~/.local/state/anfs/tools/nats` (the bus's passwords) | **enforced**: `sandbox.filesystem.denyRead` | readable: **documented** |
| macOS keychain (`osxkeychain`, `gh`, `security`) | the helper reset (a hint), and **no network** out of the sandbox (under `dontAsk` every host outside the empty `allowedDomains` is refused), so a token taken from it cannot be used | reachable: **documented** |
| `git push`, `gh` over the network | **enforced** by the sandbox's network (and denied by rule) | denied by rule (opencode), or not at all (pi, antigravity): **documented** |

  This is why the anfs space's rules use claude. A side effect: claude's sandboxed Bash has no network,
  so a fix that needs a module download fails (a per-space `network:` list is later work).
- **What a dispatched harness loads**: claude only `--settings` (and managed policy):
  `--setting-sources=` loads no user, project or local settings file (no hooks, `env`, plugins or
  permissions from them), `--strict-mcp-config` connects no MCP server, `claudeMdExcludes` leaves out
  `~/.claude/CLAUDE.md` and `~/.claude/rules/`; the repos' `CLAUDE.md` and `AGENTS.md` still load,
  and so do user skills (`~/.claude/skills`) and subagents (`~/.claude/agents`): resources the
  agent may use, not code that runs by itself. Hooks a run needs would come from its
  `--settings` only. `ANFS_ANFSD_CLAUDE_BARE=on` (anfsd.env) adds `--bare` (no skills, agents or auto
  memory either), which reads no OAuth login or keychain: only for a host whose claude
  authenticates with `ANTHROPIC_API_KEY` or an `apiKeyHelper`. pi loads no extensions, MCP, skills
  or prompt templates; opencode no project config, nothing of `~/.claude`, no external skills or
  plugins, but its global `~/.config/opencode` (its MCP servers) has no switch: documented;
  antigravity: none known, not isolated.
- **Backpressure delays, with bounds** (02d): under `overflow: delay` a full queue or a spent
  `rate:` **holds** the run: it is `submitted` with `held: rate|queue` and `held_since`, and
  `run.submitted` says `held` and `detail`; nothing is logged when it leaves hold (the next is
  `run.working`, or a final state). At most `hold:` runs per rule are held; one more is
  `run.rejected` with detail `hold: 20 full`. A rule that holds runs holds every new one too (first
  in, first out). They enter the queue, oldest first, when the space's queue (`agm.coordinator.queue`) has room and the
  rule's window frees a start (one timer per rule while it holds runs, no polling); `rate:` counts
  runs as they enter the queue (`queued`). Held runs are records: a restart holds them again, in
  order. **Stale is checked again when a run would start**: one that waited past `stale` ends
  `run.rejected reason=stale`. An event a rule rejected for `queue` or `rate` is **unhandled**
  (every other record handles it): `agm message ls --kind=unhandled` lists them and `agm
  redispatch` takes them.
- **`anfsd.dispatcher: none`**: the space's rules are parsed and shown (`off`), never loaded nor in the
  consumer's filters; at each reload its queued and held runs end `run.canceled by=dispatcher:none`
  (working runs go on: `agm session remove`); `redispatch` refuses it. The shipper is unaffected: the
  space's events are still shipped.

- **What a dispatched agent may not do** (denied to each harness that can deny, and said in every
  footer): `git push`, `gh`, `sudo`, `launchctl`, `systemctl` and `anfs rpc` always (runtime's
  `harness.Never`); every toolkit command whose grant is not read (the method table, `anfs
  __rpctable`: `ppm install`, `stm remove`, `anfs source create`, each also as `anfs <noun> ...`)
  unless the rule's `tools:` name it (`Bash(dsm new:*)`; anfs-x11ls); writing outside the job, its
  TMPDIR and `anfsd.access`' write paths; reading the bus's passwords and the toolkit API's tokens
  (`~/.local/state/anfs/rpc`). Merge, install
  and push are the person's, or anfsd's on the person's approval (landing, below).

**Landing** (04): what follows a run of a rule with `land:` that ends with commits.

- The harness exits 0 with commits and the verdict `fixed` (below): anfsd runs `verify:` in the job (`run.working`, data `step:
  verify`; the run's environment, stdin `/dev/null`, its own session, the rule's timeout, output in
  the run's `verify.log`). A failure is `run.failed reason=verify`, nothing requested, then its outcome (below).
- **Outcomes** (agents/04 outcomes): only what needs the person becomes a message (`agm message ls --to person`); everything else resolves itself and leaves a notice. The footer of a `land:` rule's prompt (and the anfs space's prompts) asks the agent to end with `VERDICT: fixed | already-fixed | not-a-bug | needs-decision: <one-line reason>`; anfsd reads the last such line of the final answer into the record (`verdict`, `verdict_reason`; none: `fixed` with commits, `needs-decision` without).

| Outcome | What anfsd does | A message for the person? |
| --- | --- | --- |
| fixed, with commits, verify passed | the approvals (merge, install) | yes, as approvals |
| verify failed, the first time | `run.failed reason=verify`, then one redispatch by anfsd itself (`redispatch_by: anfsd`, through the dispatcher, `again`): the check's last 40 lines in the new run's prompt, the job and its commits reused | no: `run.resolved outcome=redispatched` (`next` the new run) |
| verify failed again | the rule had its one automatic redispatch for the event: never a second, so no loop | yes: KIND `unhandled`, status `failed` |
| already-fixed, not-a-bug, needs-decision; a verdict the commits contradict (commits and not fixed, fixed and none); no verdict and no commits | the run completes, `outcome: inbox` with the why | yes: KIND `unhandled`, status `decide` |

- The record's `outcome` (`redispatched`, `inbox`) and `outcome_detail`; `run.resolved` is in the default wake set (`ANFS_LEASE_WAKE`); a space is told of it when its `anfsd.routes` say `- {on: run.resolved, notify: person}`. A run redispatched after one of the rule's runs of the event made the job continues in that job (the record's `job_made` inherited).
- **The full suite after a merge** (anfs-io/docs `notes/dev-speed/post-merge.md`): a space's `anfsd.post_merge: {<source>: [argv...]}` is run by anfsd on that source's main each time main moves, on a `source.pulled` (the merge anfsd landed; a pull by `anfs source pull`) whose `to` is on the source's `refs/heads/main` and has no result yet: outside the land lock, at most one running and one queued per source (a newer commit replaces the queued one), normal priority, under 1 h. anfsd makes its own checkout (`git clone --shared --no-checkout` of the live source into `/tmp/anfsd-pm-*`, a detached checkout of the commit; removed after), never the live working tree nor a worktree of it. The run gets a temp HOME and every `XDG_*` and `TMPDIR` in that directory, of anfsd's environment only PATH, USER, LOGNAME, SHELL and the locale (no `ANFS_*`, `ANFS_WSM_*`, `ANFS_ANFSD_*`, credentials), git asking nobody, stdin `/dev/null`; its `$XDG_CACHE_HOME/anfs` is a link to this machine's (`tests/all`'s one-full-run lock and file times), and its history lines are appended to this machine's `$XDG_STATE_HOME/anfs/tests/<YYYY-MM>.jsonl`. Kept: `~/.local/state/anfs/tools/anfsd/post-merge/<source>/<commit>/` (`output.log`, `result.json`) and `<source>/status.json` (`anfs bus status`'s `post-merge <source>` row). Pass: `tests.passed`; fail: `tests.failed` (with failing files: `first`, `files`, `tests`). A run anfsd's stop interrupted is queued again at its next start. Two spaces naming one source: the first by id is in force.
- Then an **approval** for the merge: `~/.local/state/anfs/tools/anfsd/approvals/<id>/` (UUIDv7, named by its
  last 8): `approval.json` (the step, who answers, the run, rule, job and trigger, per repo
  origin, main, base (main now) and head (the job branch's tip), commits and files, the
  `space.yml` files the merge changes with their top-level keys (the blocks), **the exact commands approve
  runs**, what is by hand, what the next steps would run),
  `commits.txt`, `diffstat.txt`, `verify.log`; later `step.log`, and the answer and its
  `outcome` in the record.
  `approval.requested`, and the run is `auth-required` (A2A's: an authorization out of band); it
  holds no slot.
- Given, **anfsd performs the step**, with those fixed argv and no shell, one landing at a time:
  **merge** (every repo checked first: the origin on its main with a clean tracked tree, the job
  branch at the approved head, a fast-forward; then `git -C <origin> merge --ff-only <head>` per
  repo; a later repo failing names what merged, nothing is rolled back; `source.pulled` for each
  source that moved), **install** (`ppm install <source>/<name> -y` for each installed package
  whose `packages/<name>/` the merge changed; `anfs/anfsd` and `anfs/nats` are by hand: they restart
  the bus under anfsd; a changed container and anfsd's own source too; no such package: skipped,
  not asked), **push** (main still the approved head; `git -C <origin> push origin main:main`;
  never `--force`, no tags). Each `approval.done` (or `approval.failed`), then the next step's
  request; the run completes when every step is done or skipped. A job's worktrees are of the
  live clones under `~/.local/share/anfs/sources/`, so a merge is live at once: merge is the gate
  that matters.
- **Refused**: `approval.refused`, the run `canceled` (reason `refused`, by the answerer); the job
  stays. **Expired**, never by time: `moved` (the job branch is not at the approved head),
  `diverged` (main moved past a fast-forward), `gone` (the job removed), `canceled` (`agm session
  remove`), `superseded` (a newer policy change); checked when anfsd would perform, at each rule load
  and each wake, never polled; the run `failed reason=expired` (canceled for a stop). anfsd
  restarted mid-step: a merge whose mains equal its heads is done, anything else `failed`
  (`interrupted`).
- **Who answers: the policy in force**, not the file: `~/.local/state/anfs/tools/anfsd/policy/<space
  id>.json`, the `anfsd.approvals` the person last accepted (a space first seen: all `person`). At each
  rule load a **tightening** (no step from `person` to `auto`: the space's own, or inherited when a
  space above it goes from `auto` to `person`; an invalid `anfsd.approvals` read as all `person`) is in
  force at once, by `anfsd`, without asking (a policy only tightened needs no consent, anfs-30w1u);
  a **loosening** keeps the old policy and requests a **`policy` approval** (`was`, `now`) once per
  distinct content (a newer change supersedes it, a refused content is not asked again). A policy
  change, and a push under `push: person`, are answered **only at a terminal**.
  `auto`: anfsd answers itself (`approval.given` actor `anfsd`, `via: auto`), never for a policy,
  a person's push, a merge that changes a `space.yml` (forced `person`: `anfsd.access`, `anfsd.routes` and
  `agm.coordinator` widen what agents may do), nor a request.
- **An answer arrives on the bus** (anfs-1e99h; `agm message answer`, the ui through its grant):
  agm refuses inside a run (`ANFS_RUN`), types the id back at `/dev/tty` where a terminal is
  needed (`-y` and the toolkit API get 77), and writes `message.answered` (`anfs_event_log
  --strict`: kind approval or unhandled, `verb`, `via`, `reason`, `through`, `terminal`); anfsd's
  consumer `anfsd-inbox` takes only its host's lines that no run wrote (no `actorrun`: a run's
  lines are stamped, 02d) and whose actor is no claim, checks the answer again, logs
  `approval.given`/`.refused` with that actor (`via: cli|ui`) and acts; `--wait` reads what it led
  to from the record (`outcome`, kept when anfsd settles it). An ask (`--ask`) is `message.sent` of
  kind approval, its subject the approval's id. **An `approval.*` line in any spool is a record,
  never an answer.**

**`agm message`** (anfs/agm's `lib/anfs/tools/agm/message.sh`, anfs-iwpr3):
the messages for a space's coordinator and for the person. One entry is a **message**: an
**approval** to give; **unhandled work**, an event a rule matched that no run took (its newest
record rejected for `stale`, `loop`, `queue` or `rate`, or still held: a delayed one that starts
leaves by itself), or a run anfsd ended with `outcome: inbox` (a `verify:` that failed again,
needs-decision: WHAT `report.created r-7 for fix-core-report (verify failed again: exit 3: ...)`,
status `failed` or `decide`); a **report** or a **note**, sent by one space's coordinator (or a
person) to another space's. What anfsd resolved by itself (redispatched) is not one: it is a notice
(`run.resolved`). The space is a message's address, the coordinator or the person its reader;
the bus only carries it. Approvals and unhandled work are anfsd's records, published as keys in
its KV bucket (`approval.<host>.<id>`, `run.<host>.<id>`, `unhandled.<host>`; anfs-1e99h Q7) and
read from agm's copy of them (agm's watch keeps it), so anfsd need not be up, and answered on the bus (`message.answered`; an ask `message.sent` of kind
approval: anfs-1e99h). A note is agm's own: `~/.local/state/anfs/tools/agm/messages/<id>.json`,
its answer `<id>.answer.json` (made exclusively), and `message.sent` / `message.answered` in the
recipient space's log. An id is the full one or its last 8 characters.

| Command | Does |
| --- | --- |
| `agm message [ls] [SPACE] [--to person] [--all]` (the list flags: `--kind=`, `--for=`, `--space=`, `--json`) | `ID KIND SPACE FOR WHAT AGE STATUS`: the messages of the space at `.` (or SPACE): the notes and reports for its coordinator (FOR `coordinator`) and what of the space waits on the person (FOR `person`); `--to person`: the person's, every space's (no notes). KIND `approval` (WHAT the step and what it lands: `merge core +3`), `unhandled`, `report`, `note` (WHAT the sender and the first line). `--all`: the last 30 days, answered and dismissed too; `requested (at a terminal)` where only a terminal answers. Outside a space, a SPACE or `--to person` (else 64). On a terminal (the table's aligned form) a count follows the rows, `3 waiting` (`0 waiting` when empty; `--all`: `N in the last 30 days`); piped and `--json` never. `agm message` alone is the group's help; with only flags it lists |
| `agm message show <id> [--diff] [--log]` | an approval: the step and why it is the person's, the trigger, the run and its summary, per repo base..head with the commits and the diffstat, a warning when a `space.yml` changes, `verify:` (the last 20 lines), the exact commands, what is by hand, what follows; `would expire: ...` when it no longer holds; `--diff` the diff, `--log` the run's log. Unhandled work: the state and why it is the person's, the run and its job, the verdict and its reason, the summary, `verify.log`'s last 20 lines for a failed check. A note: its sender, the space it came from, when, its text. Each ends with how to answer it. `--json`: `{kind, approval, run, verify_tail}`, `{kind, item, run, event}` or `{kind, message, answer}` |
| `agm message answer <id> approve [--through install\|push] [--wait S] [-y]` | an approval: asks unless `-y`; a policy, a person's push and `--through push`: anfsd types the id back at the terminal instead (never `-y`). `--through` gives the run's later steps now (each its own `approval.given`). Then waits (`--wait`, 60 s; 0 not) until anfsd settled it (the record's `settled`) and prints per step what happened (`merged core f98e452..6d5753b (fast-forward)`, `installed anfs/pcm`, `<step> failed: ...` and `log: .../step.log`), `by hand: ...`, skipped steps, what follows and the run's end; exit 1 when a step failed or expired; past the wait: `still running after 60s: ...` (exit 0); anfsd down: the answer acts at its start |
| `agm message answer <id> refuse [--reason T] [--wait S] [-y]` | an approval: the run ends canceled; its job stays; waits as approve does |
| `agm message answer <id> redispatch [--note T] [-y]` | unhandled work: `agm session create --event` of its event and rule (`--again` for stale, loop and an outcome left to the person; a run held for the rate leaves that hold); `--note` is appended to the run's prompt; an outcome's run continues in the same job |
| `agm message answer <id> dismiss [--reason T] [-y]` | unhandled work: nobody will; `inbox.dismissed` with the answerer, a held run canceled |
| `agm message answer <id> done [--reason T]` | a note or a report: handled, once (`message.answered`); asks nothing |
| `agm message send --to SPACE [--kind note\|report] <text...>\|-` | a note (or a report) for SPACE's coordinator, `-` the text from stdin (at most 64 KiB): kept by agm, `message.sent` in SPACE's log (in the default wake set: its coordinator wakes). From is the actor (the session); the space at `.` is recorded beside it |
| `agm message send --to person --ask merge\|install\|push --job J [--repo R]...` | an approval asked for a job worked in by hand (no run, no `verify:`, the person's), through `anfsd inbox ask`. Asked at or below a space's directory it is that space's (`--space <id>` to anfsd: its `approval.*` events in the space's log, where its coordinator wakes on them); elsewhere the host's |
| `agm message count [--json]` | what waits on the person, counted per space: anfsd's summary (`--json` its one line as written, a prompt hook's read on every prompt: agm's hot path) |

- `ANFS_RUN` set refuses approve, refuse, redispatch, dismiss and `--ask` (and `agm
  session create --event`); a run may send a note or a report, and answer one `done`. A session acting for
  the person may answer merge and install with `-y`: the event records its actor (`claude:…`).
  Push and policy stay at the person's terminal.
- Under the toolkit API (`message` is a group) `agm.message.list`, `agm.message.show` and
  `agm.message.count` are reads; `agm.message.answer` and `agm.message.send` writes, and what
  needs a terminal is error 77. `anfs bus status` has an `inbox` row; `agm session ls --headless` shows a
  landing run's step (`auth-required (merge)`, `working (verify)`); `agm session remove` on a waiting
  run writes the marker and wakes anfsd (its approval expires).

**agm's headless sessions** (anfs-wro23 Q14 b: what was a run, folded into session; anfs/agm's
`lib/anfs/tools/agm/headless.sh`) and **dispatch** (`lib/anfs/tools/agm/dispatch.sh`; the bus's library is loaded only
where a command needs it), from anfsd's records, so anfsd need not be up; a headless session is its
id or the id's last 8 characters (a host's session is a friendly name or `<space id>-<4>`):

| Command | Does |
| --- | --- |
| `agm session ls [--headless] [--all]` (`--space=`, a SESSION pattern, `--columns=`) | `SESSION SPACE HARNESS HOST COORDINATOR STATUS AGE`: the host's sessions, then the headless ones (HOST `headless`) not ended and the last day's (`--all`: all); `--headless` those alone; a held one's STATUS is `held:rate` or `held:queue`, a landing one's its step; `--json` adds `route`, `job`, `spent` and `spent_usd`, `state`, `reason`, `name` (the whole id) |
| `agm session show <id>` | the record, the trigger event and its route, the command line (the brief cut), the job, held since, redispatched by, its events (ingested, refused, the bytes of its spool not ingested), its landing; `--json` the declared fields |
| `agm session create --event <event> [--route R] [--again] [--note T] [-n] [-y]` | the event's line found in the log by its id (the UUIDv7's month, `grep -F` in each scope), `anfsd match` on it, then (asked without `-y`; `-n` stops there) a request in agm's KV bucket, `session.create.<host>.<uuid7>` (`event`, `route`, `by`, `again`, `note`: appended to the brief after `Redispatched by <by>, with a note:`; anfs-1e99h Q7); anfsd acts on each once, as its view of the bucket changes or at its start, answers with the same key in its bucket (what it said, the runs), and submits, per matching route (or the one named), a headless session that skips stale, rate and loop (it may wait for the queue: `redispatch_by` in the record, `redispatch` in `run.submitted`). Refused by anfsd, in its log: a disabled route, `dispatcher: none`, one of it not ended, an event it handled unless `--again`. With anfsd down the request waits on the bus for its start; agm's watch removes it once answered |
| `agm session logs <id> [-f]` | its output through anfsd's own command, `anfsd log <id> [--follow] [--raw]` (its harness's stream rendered as text; `--json` is `--raw`, as written); none yet while it has not started |
| `agm session remove <id>\|--all [-n] [-y]` | rows in the plan shape, then a request in agm's KV bucket, `session.remove.<host>.<id>` (`by`, `at`; anfs-1e99h Q7): anfsd writes the `cancel` marker (who), SIGTERM to its group or unit, SIGKILL 30 s later, and says `run.canceled`; one not started yet is canceled before it starts, one waiting on an approval lets it expire. anfsd answers with the same key in its bucket, which agm says (it waits `AGM_STOP_WAIT`, 10 s; anfsd down, it acts at its start). Asks after the plan |
| `agm route apply [-n]` | agm's projection of each installed space's coordinator and routes on the bus (`routes.<host>.<space id>` in agm's bucket): a row each, published, kept or removed; 69 without the bus. `agm installation validate` compares it with the files (a row each, `projection`: ok, fail when not on the bus or not as `space.yml` says, warn for a space no longer installed; anfs-1e99h Q13). Run by `anfs bus up|restart|reload` (`meta.projection`), wsm's `space.installed`/`space.removed` (`agm __routes`), `agm job merge` and anfsd's clock (every 5 min) |
| `agm route list` (`--space=`) | `ROUTE STATUS SPACE ON HARNESS TOOLS`, through `anfsd routes --json` (space.yml's `agm.routes`, from agm's projection; `missing`: the space's is not on the bus) |
| `agm route check [--event FILE\|-] [--type T --subject S --data K=V... --space SPACE] [space.yml...]` | the dry check: what each route would do with that event (no match and why; submit: the job, cwd, environment, the harness's command line; reject and why; `disabled`: what it would do), through `anfsd match`. Starts and writes nothing (a read): anfsd dispatches an event as it arrives, and a headless session for one of the log is `agm session create --event` |

- Under the toolkit API every grant is its verb's (lib/anfs/verbs): `session list`, `show`,
  `logs` without `-f`, `dispatch show`, `route list` and `route check` are reads; `session create`,
  `remove`, `dispatch pause` and `resume` writes.
- `agm dispatch pause [--reason T]`, `agm dispatch resume` and `agm dispatch show` are the bus's pause (below).
- Tests: anfs-io/runtime's Go tests run fake harnesses, a fake `anfs` and `ppm`
  (`internal/testfake`) against an embedded nats-server, and land in temp git repositories;
  core's bats (`packages/agm/tests/headless.bats`, `packages/anfsd/tests/bus.bats`, `packages/agm/tests/message.bats`) read fixture run and
  approval directories and a stub `anfsd`, with a PATH of stubs and the system's only: no test
  ever finds or starts a harness, merges a real repo or installs.

## Key Files

- `<lib>/machine.yml` (`distro/lib/anfs/`, the installed anfs's) — the tool's own list: the
  organisation `anfs` and its sources `kernel`, `extensions`; the lowest layer, read-only (Source
  Precedence; `_ANFS_MACHINE_DEFAULT` names another, empty none: tests)
- `~/.config/anfs/columns.yml` — the vocabulary of every list's columns, linked from anfs/core
  ("Lists and --json"; `anfs tool validate`'s `columns` row reads it)
- `~/.config/anfs/machine.yml` — this machine's organisations, the highest layer: written by
  `anfs organization` and `anfs source` only (add, remove, set, migrate), never linked from a repo
  (Source Precedence)
- `~/.config/anfs/organizations/<org>.yml` — an organisation's declaration: a link anfs makes to
  the `organization.yml` at the top of its default source (`sources/<org>/anfs`)
- `~/.local/share/anfs/sources/<org>/<label>/` — one clone per source (`<org>/anfs` the default
  source); a local-path source is a link here
- `~/.cache/anfs/updated/<org>/<label>` — each source's last successful clone/pull. `ppm install`,
  `pcm up`/`install` and `stm install` auto-update only the sources older than
  `ANFS_UPDATE_CACHE_DURATION` (default 24h); a source skipped for uncommitted changes stays stale
  on its own and is rechecked next time. Install prints one `Not updated (uncommitted changes):
  <repos>` line for them; `ANFS_QUIET_SKIPPED_REPOS=true` in `anfs.local.env` moves it to `--debug`
- `~/.config/anfs/core.env` — anfs's settings (`ANFS_*`, Homebrew's), linked from anfs/core (see
  Configuration); `~/.config/anfs/tools/<tool>/<tool>.env` each tool's, linked from its package
- `~/.config/anfs/tools/<tool>/<tool>.local.env` — this machine's values (yours, never shipped)
- `~/.local/state/anfs/tools/ppm/installed/<repo>/<pkg>.yml` — per-package install tracker (version, timestamp, `by` (who asked: Records), `config_only`, linked `files` — a directory link is one —, `links` out of the tree, `installed_deps`, `upgraded`); written atomically under `~/.local/state/anfs/tools/ppm/run.lock`
- `~/.local/state/anfs/callbacks/ppm.yml` — packages registered for post-run callbacks (`anfs_callback_register ppm ...`; lib/anfs/callbacks.sh)
- `~/.local/state/anfs/tools/ppm/installed/protected.yml` — files `ppm file protect` detached from ppm; seeded into the installer's skip list so they are never re-linked
- `~/.local/state/anfs/tools/wsm/backup/` — what `wsm install -f` moved aside; wsm's only state (what is installed is read off the links)
- `~/.local/bin/<tool>` — each stowed from its package (`anfs/pcm`, `anfs/dsm`, ...); `anfs` and
  `ppm` are the installed anfs's (Homebrew's `bin`), or on a developer's machine links to the core
  checkout's `distro/bin` (`anfs setup --dev`)
- `~/.config/sh/<band>/*.sh`, `~/.config/zsh/<band>/*.zsh`, `~/.config/bash/<band>/*.bash` — package-contributed shell snippets (see Shell Integration). `ppm.sh` comes from `anfs/ppm` (`mise.sh` from the common `anfs/mise`), `10-lib/anfs.sh`, `10-lib/anfs-hooks.sh` and `10-lib/anfs-shell.sh` from `anfs/anfs`
- `lib/anfs/` — what every tool sources (paths, sources, resolve, link, manifest, files,
  platform, the shell loader) and `lib/ppm/`, ppm's own libraries: the installed anfs's
  (`<prefix>/lib`, beside its `bin/`), never linked into `~/.local/lib` ("Where the library is").
  `~/.local/lib/{pcm,pmm}` are directory links (Linking: a tool's own library directory is always
  one link)
- `~/.local/lib/ppm.d/<package>/*.sh` — package-contributed ppm extensions, one directory link per package (`anfs/ruby`). Extensions add helpers for hooks (e.g. `anfs/ruby`'s `install_gem`), never commands: a package's command is `~/.local/bin/anfs-<name>`, run as `anfs <name>`
- `~/.local/lib/wsm.d/<package>/` — harness adapters, executables that wsm never sources: `anfs/claude`'s Claude Code adapter (`wsm.d/claude/hook`, run by the hooks that `wsm.d/claude/settings install`, from anfs/claude's install.sh, writes into `~/.claude/settings.json`)
- `~/.cache/anfs/tools/ppm/brew_last_update`
- `~/.local/state/anfs/tools/pcm/containers/<name>/state.env` — what pcm recorded for a container (the tunnel token)
- `~/.local/state/anfs/tools/pmm/ssh_config` — pmm's running machines for ssh, included by `~/.ssh/config.d/05-pmm.conf`
- Each tool keeps its own files in its own XDG dirs, each kind where "Where files go" says:
  `$XDG_{CONFIG,DATA,STATE,CACHE}_HOME/anfs/tools/<tool>` (the paths register's tool activity)

## Shell Integration

ppm supports multiple shells by convention, not by machinery. A package's shell code is one file,
`home/.config/sh/<band>/<pkg>.sh`, sourced by the bash and the zsh rc alike. There are three tiers
under `$XDG_CONFIG_HOME`, and a package ships a per-shell file only for code that won't *parse* in
the other shell:

| Path in the package | Sourced by | Holds |
| --- | --- | --- |
| `home/.config/sh/<band>/<name>.sh` | the bash **and** zsh rc | everything that parses in both: aliases, exports, PATH, functions, completions (`anfs_complete`), activation (`mise activate $ANFS_CLI_SHELL`) |
| `home/.config/zsh/<band>/<name>.zsh` | the zsh rc | only what bash can't parse: glob qualifiers (`*(N.)`), `${(f)…}` flags, `emulate`, `zstyle`, `bindkey`, the rc's own options (anfs/zsh), oh-my-zsh |
| `home/.config/bash/<band>/<name>.bash` | the bash rc | only what zsh can't parse |
| `home/.config/fish/conf.d/<name>.fish` | fish itself | fish autoloads `conf.d`, so no rc glue is needed |

Every snippet is in a band directory (ADR anfs-001), one level down, the same bands in each tier.
The band says *when* the file loads, never whose it is:

| Band | Holds |
| --- | --- |
| `00-env/` | exports, PATH (`ensure_path`), mise's activation; no `command -v` guards on what this band puts on PATH |
| `10-lib/` | functions other snippets call as they load (`anfs_complete`, `load_conf`, `os`, `zsrc`, the in-shell hooks, `_anfs_cd`); definitions |
| `20-tools/` | a tool's setup, guarded on `command -v`: wrappers, completions, its aliases (most files) |
| `30-ui/` | keybindings, the prompt, fzf, the shell's own interactive aliases |
| `80-user/` | redefines something a lower band did; runs after them |
| `90-local/` | machine-local, uncommitted |

Within a band, load order must not matter: a file never calls, as it loads, a function another
file of its band or a later one defines (`80-user/` and `90-local/` are exempt). A file that would
is in the wrong band. A package that adds to another's shell code ships a file of its own, named
for what it adds, in the band where that code runs. anfs/core's pre-commit piece refuses a
snippet outside a band ("Git hooks").

Rules:

- **Portable by default; a per-shell file only for what won't parse.** Everything goes in `sh/`.
  A `zsh/` or `bash/` file is allowed only for code the other shell cannot *parse*: zsh syntax
  (glob qualifiers like `*(N.)`, `${(f)…}` and other flags, `${files:#…}`, `f() { cmd }` without
  the `;`) fails bash even on a branch it never takes. Branching on the shell inside a `sh/` file
  is fine for a line or two (`[ "$ANFS_CLI_SHELL" = zsh ]`) around commands that parse in both and
  only exist in one (`vared`, `whence -p`, `type -P`, `noglob` in an alias's text). In `sh/`:
  `command -v` and `typeset -f`, not `$+commands` or `$+functions`; `printf`, not `print`; no
  array indexing (zsh counts from 1, bash from 0: `for x in "${a[@]}"` and `a+=(x)` are the same
  in both); `local` before use; an alias a function of the same file calls is defined above it
  (both shells expand aliases when the function is defined). stack's
  `packages/bash/tests/portable.bats` runs `bash -n` and `zsh -n` on every `sh/` file of core,
  stack, cnfs and rjayroach, and loads them all in both shells. What stays per-shell today:
  anfs/core's noglob aliases (`zsh/20-tools/anfs.zsh`), anfs/nvim's `viall`, anfs/zsh's own
  completion, history, options, keys and prompt, and anfs/oh-my-zsh.
- **`ANFS_CLI_SHELL`** is `zsh` or `bash`, set by each rc in its base-environment block before any
  snippet: a shell variable, not exported, so a child shell of the other kind sets its own and a
  script never sees a stale one. It takes the one-word differences in one line:
  `eval "$(mise activate "$ANFS_CLI_SHELL")"`, `eval "$(fzf --"$ANFS_CLI_SHELL")"`, `fnox activate`.
- **Completion is `anfs_complete <cmd> [args...]`** (anfs/core, `sh/10-lib/anfs-shell.sh`), in a
  `20-tools/` file, in both shells. It runs `<cmd> <args...> $ANFS_CLI_SHELL` (no args:
  `<cmd> completion $ANFS_CLI_SHELL`), so a tool whose subcommand differs passes it
  (`anfs_complete varlock complete`, `anfs_complete solana completion --shell`). The output is
  cached, regenerated when it is missing or older than the command, its
  `~/.local/lib/<cmd>/completion.sh`, or (an anfs tool, in `~/.local/bin`) `lib/anfs/cli.sh`. zsh:
  `$_PPM_FPATH/_<cmd>` (anfs/zsh puts it on fpath and runs compinit after every snippet; `zsrc -c
  <cmd>` regenerates it). bash: `$XDG_CACHE_HOME/bash/completions/<cmd>`, sourced, and skipped
  altogether when `complete -p <cmd>` already has one (a reload, or a script that declares
  readonly variables, varlock's). A command not on PATH as a file (absent, or only a function of
  that name) does nothing, silently, so a call needs no guard. `os` (macos, linux, unknown) and
  `load_conf` (the body of every `<x>conf` helper: `mconf`, `sconf`, `tconf`...) are in the same
  file.
- **`_ppm_shell_reload`** (anfs/ppm's `sh/20-tools/ppm.sh`) is the shell's reload, called by the
  `ppm()` and `anfs()` wrappers after a successful `install`/`remove`/`source pull`: anfs/zsh's
  `zsrc` in zsh (which re-sources every snippet and runs compinit), `~/.bashrc` again in bash.
- **Every `cd` is declared, and goes through `_anfs_cd`** (anfs-glxb9). A tool declares `cli_cmd
  "<noun> cd"` beside its `<noun> path` and writes no `cmd_` for it: cli.sh gives the binary its
  side (one line, the shell function is missing and `cd "$(<tool> <noun> path ...)"`, exit 69).
  Core's shell init reads a tool's cd commands from its `__schema` (`anfs_complete`, cached in
  `$XDG_CACHE_HOME/anfs/shell/cd/<tool>`, as stale as its completion) and, when the tool has no
  function of its own, defines one: a cd goes to `_anfs_cd [-p WORDS] TOOL ARG...`
  (`sh/10-lib/anfs.sh`), which runs the resolver (`TOOL <noun> path ARG...`; a noun with no path:
  its show, as `anfs path cd`'s `path show`), cds on exit 0 or 3 (stale, path still printed; a
  file's path to its directory), returns any other status without moving, and in bash runs
  `chpwd_functions` at once; anything else is `command TOOL`. The default is `path`'s with no
  argument, never the shell's. A tool whose function does more (agm's sandbox, wsm's exec, ppm's
  and stm's reload, remotefs's mount) calls `_anfs_cd_try TOOL "$@"` first; no `20-tools/` file
  runs `builtin cd` itself. A path that prints a file is declared `--file` and has no cd.
  `anfs tool validate`'s `cd` row holds a tool to it, and its `arg-kind` row holds every argument
  that names one of its kinds, an id or a ref to a completion (`complete_<word>`; `__schema`'s
  `x-anfs-kind`).
- **The rc file belongs to a shell package, never to `anfs/core`, and holds nothing but anfs's
  line** (anfs-6pqzc). `anfs/zsh` owns `.zshenv`, `.zprofile`, `.zshrc` (the early hook, then
  `.base.zsh`) and `.base.zsh` (anfs's line); `anfs/bash` owns `.bashrc` (anfs's line) and
  `.bash_profile`. Under a package root (a new machine's, anfs-u2r9o) those files are in the root,
  where no shell reads them, and the home's rc is the person's own with anfs's line in it
  (install.sh's block): so **everything a shell package needs at a shell's start reaches the shell
  through `anfs shell init <shell>` and the band snippets**, never through an rc file a package
  owns, and both layouts start alike. anfs/zsh's compinit is `zsh/30-ui/compinit.zsh`, its
  `extended_glob` its `zsh/00-env/zsh.zsh`, the early hook `zsh/00-env/early.zsh` where `.zshrc`
  did not run it; anfs/bash's bash-completion is `bash/00-env/bash-completion.bash`. A path to a
  package's other files is the snippet's own tree (`ANFS_SHELL_ROOT`, below: anfs/oh-my-bash's
  `OSH_CUSTOM`), never a layout's. With no shell package installed the person's rc and anfs's line
  are the shell: `ppm` still works.
- **The base environment comes before any snippet: anfs shell init's** (lib/anfs/shell.sh,
  `anfs_shell_start`) — XDG vars, `ANFS_CLI_SHELL`, Homebrew, PATH (Homebrew's, the package
  root's bin, `~/.local/bin` first), `ensure_path`. It must not live in a snippet: snippets guard on
  `command -v <tool>`, so a tool that isn't on PATH yet makes them silently no-op. Reloading must
  stay idempotent (`ensure_path` strips before prepending).
- **Re-assert Homebrew's PATH entries on every start, outside the `shellenv` guard.**
  `brew shellenv` forks, so it sits behind `if [ -z "$HOMEBREW_PREFIX" ]` — everything else it
  exports (`HOMEBREW_*`, `FPATH`, `INFOPATH`) survives being inherited, but PATH does not. macOS
  runs `/usr/libexec/path_helper` from `/etc/zprofile` and `/etc/profile` in *every* login shell,
  including nested ones (tmux starts one by default, as do `zsh -l`, ssh to self, and an editor's
  or agent's shell), and it rebuilds PATH with `/etc/paths` in front. A nested login shell
  inherits `$HOMEBREW_PREFIX`, the guard skips `shellenv`, and the demotion stands:
  `/opt/homebrew/bin` below `/bin`, so `bash` silently resolves to Apple's 3.2.57 again.
  `anfs_shell_start` therefore calls `ensure_path` on `$HOMEBREW_PREFIX/sbin`, then
  `$HOMEBREW_PREFIX/bin`, then the package root's bin, then `~/.local/bin`, unconditionally. Each
  call prepends, so that order leaves `~/.local/bin` first.
- **`ensure_path` is the loader's base API in both shells** (lib/anfs/shell.sh), defined before
  any snippet loads, so a portable `sh/` snippet of any band may call it (`anfs/ruby` and
  `anfs/go` do in `00-env`).
- **A shell whose rc path is fixed has to move the distro's file aside.** `~/.bashrc` exists on
  stock Debian and Fedora, so `anfs/bash`'s `pre_install` renames it to `.bashrc.pre-ppm` (and
  `post_remove` restores it); otherwise the install stops on it and `-f` would move it aside. Note
  that shipping `~/.bash_profile` also stops login bash from reading `~/.profile`, which is what
  puts `~/.local/bin` on PATH on Debian — another reason the rc owns the base environment.
- **`ANFS_PPM_LOGIN_SHELL` decides the login shell** (ppm.env: `zsh`, the default, or `bash`; `none`:
  no package changes it), so installing both shell packages never has them fight over it. Each
  shell package's `post_install` calls `ppm_login_shell <name> <path>` (lib/ppm/platform.sh),
  which does nothing unless `<name>` is the setting: `anfs/zsh` with `$(command -v zsh)`, the
  distro's (package.yml's `system:`); `anfs/bash` with `$(brew_prefix)/bin/bash`, **on macOS
  only**. The helper registers the path in `/etc/shells` first (chpass rejects anything unlisted,
  and on macOS it lists just `/bin/*`: `grep -qxF`, then `_system_sudo` and `sudo -n tee -a`),
  compares resolved paths with the account's shell (dscl on macOS, getent on Linux) and only then
  chsh's with stdin closed, falling back to `sudo -n chsh -s <shell> <user>` because an
  unprivileged `chsh` cannot authenticate without a TTY. A macOS update rewrites `/etc/shells`, so
  re-running the install is what puts the entry back; every step is a no-op once settled.
  Register the brew *prefix* symlink: a `readlink -f` Cellar path breaks on the next
  `brew upgrade bash`, and `command -v bash` is worse still — hooks run under whatever bash won
  the PATH race, possibly the 3.2 being escaped. On Linux the distro bash is already 5.2+ and is
  the one to use as a login shell: brew's Linux prefix is under `/home` (may be unmounted at login
  via autofs or NFS), SELinux labels binaries there `user_home_t` not `shell_exec_t`, and brew may
  link its own glibc. Neither package rolls the login shell back on remove — `anfs/bash` does not
  uninstall the formula, so the shell keeps working, and `/etc/shells` is machine-wide.
- **A login shell gets the environment, an interactive one the rest.** The base environment and
  the `00-env` band load in a login shell that is not interactive too (`bash -l -c`, `zsh -l -c`:
  pmm exec, an agent's or a script's shell; anfs-l64j, anfs-ugcc): anfs's line in `.bashrc`, which
  `.bash_profile` sources, and anfs/zsh's `.base.zsh`, which `.zprofile` sources then (`.zshrc`
  sources it in an interactive shell, after its early hook). The bands after `00-env` (the
  wrappers, completion, the prompt) only in an interactive shell (the loader's rule), so `ssh host
  'ppm ...'` gets the real `ppm` binary. Test the interactive rest with `bash -lic`.
- **The rc loads band-major** (ADR anfs-001, its 2026-12-12 addendum): for each band in order,
  `00-env/`, `10-lib/`, `20-tools/`, `30-ui/`, `80-user/`, `90-local/`, it sources
  `sh/<band>/*.sh` and then `<shell>/<band>/*.<shell>`: `sh/00-env`, `zsh/00-env`, `sh/10-lib`,
  `zsh/10-lib`, and so on, the same in zsh and bash. The band says when a file loads, whichever
  tier it is in. So an alias in `sh/20-tools/` comes after a framework loaded in `zsh/10-lib/`
  (oh-my-zsh's plugin aliases of the same name lose to ours, as they did when ours were zsh
  files), and mise, activated in `00-env/`, is on PATH for every `20-tools/` guard. The within-band
  rule above is what makes this safe: a `sh/` file never calls, as it loads, a function a
  `<shell>/` file of its band defines. Nothing else in a tier is loaded: not a file at its top,
  not another directory.
- **One loader, in core's library: `anfs_shell_load <root> <shell> [band...]`**
  (`lib/anfs/shell.sh`, portable: zsh and bash 5.2), the one place the band order is written
  (`ANFS_SHELL_BANDS`; anfs/core's pre-commit piece checks a snippet's band against it). It
  sources `<root>/sh/<band>/*.sh` and then `<root>/<shell>/<band>/*.<shell>`, band by band; with
  no band, `00-env/` in every shell and the rest in an interactive one. The root is a parameter:
  `~/.config` and a package root's `.config`, read in place. The files are
  sourced inside the function, as a reload always did: a snippet's `typeset`/`declare` is global
  only with `-g`. While a snippet loads, `ANFS_SHELL_ROOT` is the root it is in (where its
  package's other files are); `ANFS_SHELL_ROOTS` is the roots the last load read (`zsrc` reloads
  them). **`anfs shell init <zsh|bash>`** prints what an rc evals: `ANFS_PACKAGE_ROOT` when it is
  not the home, `ANFS_LIB` when anfs's settings name one, then the library's
  `anfs_shell_start <shell> <roots> [brew]`: the four XDG base directories (the spec's defaults
  where unset or empty, a set one left alone), `ANFS_CLI_SHELL`, Homebrew's environment where the
  shell has none, PATH (above), and the loader over the package root's `.config` and `~/.config`.
  anfs's commands write into no rc (install.sh puts the line in the login shell's: Repository
  Layout, `install.sh`); stack's `.zshrc` and `.bashrc` carry the line (`eval "$(anfs shell init
  <shell>)"`, anfs found by path when it is not on PATH yet), and source the library and call
  `anfs_shell_start` themselves when anfs cannot run; `zsrc` reloads through the loader. Under a
  bash older than 5.2, the floor (below), `anfs_shell_start` sets the base environment and loads
  no snippets.
- **In-shell hooks: `anfs_hook_add` / `anfs_hook_run`** (`sh/10-lib/anfs-hooks.sh`, anfs/core, ADR
  anfs-001). One package's snippet hooks into another's function without depending on load
  order: `anfs_hook_add <tool>.<name> <function>` adds a handler (idempotent, called in the order
  added), `anfs_hook_remove` removes it, `anfs_hook_run <hook> [args...]` calls each handler as a plain
  function, so it can change the locals of the function that ran the hook. An `…ing` hook (before the
  action) stops at the first handler that returns non-zero and returns its status; any other
  runs every handler and returns 0. `anfs_hook_run --once` remembers the hook and its args, and a
  later `anfs_hook_add` for it is called at once: a tool runs `<tool>.loaded` that way at the end of
  its snippet. Adding to a tool that is not installed needs no guard. `anfs_hook_add --list`
  shows what is added. In-shell only: `anfs_event_log` writes the durable event log.
- **The helpers are core's; nothing in core borrows from a package repo.** `anfs_complete`, `os`,
  `load_conf` and the hooks are anfs/core's (`sh/10-lib/`), so core's snippets (`mconf`,
  `sconf`, `cconf`, the completions) work in bash and need no shell package. The one runtime call
  the other way is `_ppm_shell_reload` asking for anfs/zsh's `zsrc`, looked up when it runs
  (`command -v`). anfs/zsh knows nothing of ppm.
- **Don't declare software the bootstrap owns.** `anfs/core` ships mise's activation but no
  `brew: [mise]`, and `anfs/bash` declares no `brew: macos: [bash]` — both are untracked
  `install.sh` bootstrap formulas, and declaring them would let `ppm remove` uninstall what ppm
  itself runs on.

## Source Precedence

An **organisation** is the namespace of every address (`anfs/pcm`, `lgat/solana`), and a
**source** one of its repositories, `<org>/<label>`, checked out at
`~/.local/share/anfs/sources/<org>/<label>` (anfs-25m4x, anfs-t0r8s; `lib/anfs/sources.sh`). Every
organisation has its **default source** `<org>/anfs` (origin `.anfs`); a bare `<org>` given where a
source id goes stands for it. anfs-io's: `anfs/anfs`, `anfs/kernel` (repository `system`),
`anfs/extensions` (repository `stack`). An address never names a source. An organisation is
known by its own name everywhere: `name:` in its `organization.yml`, else its GitHub owner; the
machine's key for it must equal that name (`source pull` and `organization create` refuse
otherwise: no local relabelling).

The lists come in three layers, merged lowest first (`gitsrc_collect`); a higher layer's value of
a key wins, a value's layer is the layer that states it, a source's the lowest that declares it:

1. **the tool's own list** (`default`), `lib/anfs/machine.yml` inside the installed anfs:
   the organisation `anfs` (`origin: anfs-io`, `resolve: auto`) with `kernel` and `extensions`.
   Read-only, never a file in `~/.config`: a release changes it without touching anyone's file.
2. **each organisation's `organization.yml`** (`org`), at the top of its default source, linked as
   `~/.config/anfs/organizations/<org>.yml` by `gitsrc_org_link` (when `source pull` clones or
   pulls the default source). Its sources only, keyed by label,
   complete, and optionally `name:`. Read only for an organisation the other lists name; the
   sources it declares are cloned in the same `source pull`.
3. **this machine's list** (`machine`), `~/.config/anfs/machine.yml`: written only by `anfs
   organization` and `anfs source`; says which organisations are on this machine, adds sources
   of its own and overrides the rest.

```yaml
# ~/.config/anfs/machine.yml (the tool's own list has the same shape)
organizations:
  rjayroach: {resolve: auto, priority: 1}
  lgat: {origin: lgat-io, priority: 2}
  anfs:
    ui: true
    sources:
      kernel: {ref: v0.50.0}
```

```yaml
# organization.yml at the top of an organisation's .anfs
name: anfs
sources:
  anfs: {origin: .anfs}
  kernel: {origin: system}
  extensions: {origin: anfs-extensions}
```

Beside `organizations:`, the host's `machine.yml` holds its update settings, `updates:`
("Updates"): written by `anfs updates set`, read by `anfs upgrade`; the sources' code ignores it.

Keys of an organisation: `origin` (its GitHub owner; default its name), `resolve`, `priority`,
`ui` (a boolean: the ui shows it), `sources`. Keys of a source: `origin` (a repository's name at
the organisation's owner, default its label; with a `:` or `/`, a git URL or a local path), `ref`
(a tag or a branch `source pull` checks out), `clone` (`false`: declared, not cloned here).
Nothing else. A source's URL is `${ANFS_GITHUB:-https://github.com}/<org origin>/<source origin>`
(`ANFS_GITHUB_SSH=true`: ssh on github.com).

**Priority** (decided, the person, 2026-12-22) is a plain number on an organisation, lower wins;
no meaning is encoded in the numbers. The order every tool reads: the organisations with a
priority, lowest first; then the machine's others in its order; the tool's own last. Within an
organisation: its default source, then its `organization.yml`'s order, the tool's list's, the
machine's additions. `anfs organization list` shows the organisations, `anfs organization show
[<name>]` the merged view with each value's layer, `anfs source list` the sources with `layer`,
`organization`, `priority`, `resolve` and `ui` (`--json`: `ui` a boolean).

**`resolve:`** is `explicit` (the default: only a full name `<org>/<name>` reaches the
organisation's resources) or `auto` (a bare name and a dependency may resolve to them;
`anfs organization create <name> --resolve auto`, `anfs organization update <name> resolve=auto`). An
explicit organisation is cloned and updated like the rest, but a bare name passes over it in
every tool (`anfs_find`, `anfs_effective_ids`, wsm's bare paths, pcm's `depends:` check, `anfs
tool validate <name>`, onboard's offers and profiles): `lgat/solana` reaches its machine, `solana`
does not, and `ppm install anfs` installs no `lgat/anfs` layer. So every host can clone every
organisation, identically, with only the person's own reached by bare names (anfs-6p3i). A bare
dependency of one of its own resources is still found in it (the dependent's origin,
`anfs_find`'s `own`). A "not found" for a bare name only an explicit organisation has names it
(`anfs_explicit_hint`).

| Command | Does |
|---|---|
| `anfs organization create <name> [<origin>] [--resolve auto] [--priority <n>]` | adds it to the machine's list, clones its default source, links its `organization.yml`, clones what that declares; refused (taken off again) when it calls itself otherwise |
| `anfs organization remove <name>` | its entry and link go (the tool's own: only the machine's override); checkouts are left |
| `anfs organization update <name> <field>=<value>...` (origin, resolve, priority, ui) | in the machine's list; an empty value (`ui=`) takes the field off |
| `anfs source create <org>/<label> [<origin>]` | a source only this machine has (a directory is linked at `sources/<org>/<label>`, never pulled); a declared one with `clone: false` is cloned again |
| `anfs source remove <org>/<label>` | a machine-added one goes; a declared one gets `clone: false`; the default source goes with its organisation |
| `anfs source update <org>/<label> <field>=<value>...` (origin, ref, clone) | in the machine's list (an override entry for a declared source); an empty value (`ref=`) takes the field off; a new origin is the clone's too |
| `anfs source list`, `show`, `pull [<id>...]`, `push`, `install` | where each stands; clone and pull; push; install what it holds. An id named that no list has is an error before anything is pulled (69) or pushed (1), with why: a `machine.yml` not read as a list of organisations (the shape before them, `sources:`) is named, with `anfs organization create` (report 056be652) |

The lists before the organisations (`user.yml`, `system.yml`) are not read (a clean cut); `anfs
organization migrate` is gone (anfs-3q9b4: the one machine it was for is moved; any other is
installed clean). The lists are parsed by yq once per process per content
(`gitsrc_read_list`'s memo), and the merged view once per content of the files read
(`gitsrc_collect`), however often a tool collects. The writers (`_gitsrc_list_edit`) edit the
machine's list through yq, comments kept, in place (through a link), in the commands' shape. The
order is global — one order for every tool — and within it each tool sees only the sources
holding its directory.

**Moving a source** is `lib/anfs/rename.sh` (anfs-3p0x), never a `mv`: what `source pull` runs
for a flat checkout of an organisation's `.anfs` (`sources/<org>` to `sources/<org>/anfs`). The
checkout moves (a link at the old place while it runs), and everything this machine keeps about it
follows: `$ANFS_CACHE_HOME/updated/<org>/<label>`; when the organisation's name changes, every
record that names `<old>/<x>` (ppm's trackers, `claims.yml`, the backup manifest, anfs's callbacks
and stack records; psm's skills and pmm's machines by their keepers, `psm __relocate` and `pmm
__relocate` over rename.sh's `anfs_relocate_args`); every path into the checkout; wsm's spaces
root; and every link into it, made again in link.sh's form. It installs, removes and runs nothing
else (no hook), under ppm's run lock (psm's command takes psm's); a step that fails leaves the old
name a link, for the run again. The event log keeps the old names (history). A new record that
stores an `<org>/<name>` id gets its keeper's `__relocate`, which rename.sh runs.

**One rule for every kind** (`lib/anfs/resolve.sh`, the one lookup library; decided 2026-12-15,
the docs' `units/machines/06-lookup`):

1. **Origins, in order**: the tool's local origin when it has one (pcm's
   `~/.config/anfs/tools/pcm/containers`, pmm's machines and images directories: the origin `local`), then the
   sources holding the kind's directory, in priority order.
2. **The same name in two origins: the higher wins**; the others are shadowed (listed, never what
   the bare name means). `<org>/<name>` names exactly that one, across the organisation's
   sources; a name two sources of one organisation define is refused, with a warning naming both.
3. **A dependency resolves in the dependent's origin or a lower one**, bare or qualified: ppm's
   `depends:`, a stack's `stacks:`, pmm's image `from:`, pcm's
   `depends_on` and a container's `depends:` (packages), both in its container.yml. A source never depends on what only a higher source (or `local`) has.
4. **Layering is ppm's alone** (`_ANFS_RESOLVE_LAYERS`): when a package exists in multiple repos,
   each copy is a layer:

- `ppm install git` installs every `git` package in source order (e.g. `you/git`, then `anfs/git`). The layers share one skip list (`_PPM_SKIP_FILE`, exact paths), so files linked by a higher-priority layer are skipped by lower ones. This lets personal repos override individual files.
- `ppm install anfs/git` installs only that layer. The layers need not come in one run: a link
  in the way that is the same path of another layer of the same name (`_pkg_layer_link`) follows
  the same rule as the skip list. A lower layer's link is replaced, no `-f` (the plan says
  `replace`), and dropped from that layer's tracker; a higher layer's is left (`skip`), so
  `ppm install anfs/git` after `you/git` keeps your files. The order is the sources listed in
  the run; a layer they do not place (its source not listed now, or install.sh's bootstrap, which
  reads no lists) owns its link when its tracker holds the path, and keeps it, `-f` or not
  (anfs-d7ro: `ppm install -f anfs/core` and a rerun of install.sh leave your repo's anfs.env).
  Any other package's link is the
  plan's `other` and stops the install (`-f` removes it); a real file stays a conflict (`-f`
  moves it aside). Removing the higher layer takes its files away, as when both came in one run;
  installing the lower one again puts its own back.
- `core` is last in the tool's own list, so every other source may layer over its packages and depend
  on what it ships (`depends: [node]` resolves to `anfs/node`, and to any higher layer of node too:
  a bare dependency is the whole layered package, `anfs_resolve`).

## Syncing a source: never drop a commit (anfs-ox8c)

A commit that exists on one machine only is lost by a reset onto its upstream (2026-12-15: a fix
on the other Mac, thrown away by `git reset --hard origin/main` after a pull, found again only in
the reflog; that Mac's docs and runtime held weeks of unpushed commits nobody had seen).

- **`anfs source pull` never drops a commit** (`anfs_repo_update`, lib/anfs/repo.sh): it fetches,
  then fast-forwards a branch the upstream is ahead of. A branch with commits its upstream lacks
  is never reset: when the upstream moved too, they are rebased onto it only when that applies
  cleanly (`Rebased core: 2 commits of yours onto origin/main (not pushed yet)`); otherwise the
  rebase is aborted, nothing changes, and it says so, naming them, and goes on to the next source
  (exit 1):

  ```
  Not updating anfs/kernel: 2 commits here are not on origin/main, which moved too, and they do not rebase cleanly onto it:
    7adf088 mine: other.txt
    3922487 mine: same.txt
  Nothing was changed. Keep them before anything moves this branch:
    rebase them by hand, then push: git -C ~/.local/share/anfs/sources/anfs/kernel rebase origin/main; anfs source push anfs/kernel
    or keep them on a branch: git -C ~/.local/share/anfs/sources/anfs/kernel branch unpushed-7adf088 7adf088
  ```

  The automatic update (a stale source, before `ppm install`, `stm install`, ...) only
  fast-forwards (`anfs_repo_update --ff-only`): no commit is rewritten unasked; a diverged source
  is one line, `Not updated (commits of yours, and the upstream moved): anfs/kernel — anfs source pull
  rebases them, or says why it cannot`, and retried after the TTL. There is no `--force`: to
  throw commits away is the person's, by hand, after they are kept on a branch.
- **Unpushed work is said**: `source pull` ends with a line per source (of those it was given)
  whose branch has commits its upstream lacks, `anfs/kernel: 3 unpushed`, or tracks none (`anfs/kernel: branch
  wip tracks no upstream (unpushed)`), linked checkouts included, then `Push them: anfs source push
  <sources>`. `anfs source ls` has `AHEAD`; `wsm repo ls` says `unpushed` (the count is its `--json`'s
  `ahead`).
- **Nothing in core runs `reset --hard` on a source** (`src-update.bats` checks sources.sh,
  repo.sh and bin/anfs). `anfs move`'s `reset --keep` undoes its own failed replay, back to the
  HEAD it recorded, and touches no upstream.
- **The rule, for agents and people:** never `git reset --hard` or `git reset --keep` onto an
  upstream (`origin/main`) while the branch has commits it lacks (`git log @{u}..HEAD`, `anfs source
  ls`'s AHEAD). Push them, or keep them on a branch (`git branch <name> <sha>`) first. A sync
  that would drop commits stops and asks the person; it never decides for them.
- Tests: `packages/core/tests/src-update.bats` (the real anfs in a temp HOME, bare remotes over
  file://), `repo.bats`.

## Linking (lib/anfs/link.sh)

ppm, wsm and `install.sh` put files in place with one library, `lib/anfs/link.sh` (GNU Stow did
it before). It knows nothing about packages or spaces: it links a list of files from one
directory into another, skipping a set, and says who a link points into.

- **A link is per file and relative**, exactly what `stow --no-folding` wrote
  (`~/.local/bin/ppm -> ../../.local/share/anfs/sources/anfs/kernel/distro/bin/ppm`), so
  an install stow made is taken over with no link rewritten, and `stow -D` still undoes one.
  Directories on the way are real; a directory on the way that is a link is followed only when it
  resolves inside the target **and not into the sources** (a directory link: a path through it
  would write into a source's checkout, so it is a `conflict`, `inside a directory link: <owner>`,
  never cleared; `anfs_unlink` never removes through one either).
- **A path in a list may be a directory** (a directory link): planned, applied, checked and
  unlinked as one link. A real directory there is a `conflict` (`a directory`, or `a directory,
  with links into another package: <owner>` when it holds any, which ppm's `-f` does not clear).
- **Relative everywhere, absolute only across `/`**: `anfs_link_text <link-dir> <target>` (both
  canonical) is the relative path, or the target itself when the two share only `/` (a source on
  another volume). The plan's and the check's texts follow it. **A caller may want absolute**:
  `_ANFS_LINK_ABSOLUTE=true` (a shell variable, never exported; wsm sets it, so a space moved to
  another depth keeps its links) makes every link the plan, apply, `anfs_link_one` and
  `anfs_res_link` write the target's canonical path, and a relative one to the right file
  `replace` (the check marks it `_ANFS_REDO`, as an absolute one where relative is written). Every link ppm, wsm and ovm make
  goes through `link.sh` (`anfs_link_one` refuses when anything is at its path, a link or a
  directory included).
- **Links out of a tree**: `anfs_link_src_state <link> <src>` (`ok` whether relative or absolute,
  `missing`, `missing src`, `wrong`, `in the way`) and `anfs_unlink_src` (only while it still
  resolves to `src`), shared by ppm's and wsm's `{src}` entries.
- **`lib/anfs/manifest.sh`** reads `links:`, `files:` and `platforms:` of any number of
  `package.yml`/`space.yml` in one yq (`anfs_manifest_read`) and plans one for a platform
  (`anfs_manifest_plan` → `ANFS_MF_LINKS`, `_SRCS`, `_COPIES`, `_OFF`, `_DIRS`, `_ERR`);
  `anfs_manifest_match` is how platforms match. **`lib/anfs/files.sh`** is real files in a target:
  copy-if-missing (`anfs_files_plan`/`_apply`: `missing`, `present`, `differs`, `in the way`,
  `skip`; a copy is moved into place only if nothing appeared meanwhile), and the home of linker
  plan 03's file operations.
- **A plan, then the links.** `anfs_link_plan` classifies every file, one `<class>\t<path>[\t<detail>]`
  line each: `link`, `keep` (a relative link to this file), `replace` (a link into `<from>`
  that is absolute or points at another of its files, or a dangling link into the sources),
  `skip` (the skip set, and `.DS_Store`: the only name the library skips itself), `other` (a live
  link into another directory of the sources: another layer's; detail is its owner) and
  `conflict` (a file, a directory, a link elsewhere). `anfs_link_apply` changes nothing unless
  the plan has no `other` or `conflict`; it returns 1 and the caller decides: ppm moves them
  aside under `-f` (`stow_package`), and so does wsm (`_backup`); without `-f` both refuse. Every
  file in the way is reported, not the first.
- **`anfs_link_check <from> <to> <files-file>...`** is the read-only side: `<state>\t<file>` per
  file, `ok` (the text apply writes, or any link that resolves to the file), `missing`, `wrong` (a
  link to anything else), `in the way` (a file, a directory, or an obstacle on the way). It takes
  several triplets at once (wsm checks every source in one call) and leaves the states in
  `_ANFS_ST` too. A constant number of forks however many files: tests in the shell, the expected
  text built as apply builds it, every link's text read with one `readlink`, and only a link whose
  text differs resolved. wsm's whole state is this.
- **No fork per file anywhere in the library**: a path is resolved by `cd -P` in the shell and
  back (`_anfs_link_physical`), and `anfs_link_apply` makes a directory's links with one `mkdir`,
  one `rm` and one `ln -s` (a link made into a directory is named for its text's last part).
- **Names are data**: spaces, `+`, `(`, `[`, a leading `-`. A name with a newline or a tab is
  refused (exit 2), once. Paths are compared canonical (macOS's `/var` is `/private/var`).
- **`anfs_link_owner <path>`** is the one answer to "is this ours": `<source>/<path in it>` for a
  link into `$_ANFS_SOURCES_DIR` (live or dangling; a local-path source by its id), else 1.
  ppm's implode sweep uses it.
- **`ppm install -n`** prints each layer's plan (and what `-f` would do with what is in the way)
  and changes nothing: no pull, no brew, no hooks, no links, no tracker. It exits 1 when the
  install would stop. Hooks do not run, so a `pre_install` that moves a file aside (anfs/bash's
  `.bashrc`) shows as a conflict.
- ppm and wsm source lib/anfs's `{platform,link,manifest,files}.sh` from the installed anfs's
  library and nothing else: there is no fallback to the clone.
- **`~/.local/lib/anfs/tools/<tool>/` is the tool's own and is always one directory link** (`links: [.local/lib/anfs/tools/<tool>/]` in the tool's package.yml), so a library a pull brings is there at once, with no reinstall: `pcm`, `pmm`, stack's `ovm` (`anfs` and `ppm` are the installed anfs's, not linked). No other package puts anything in it.
- **`~/.local/lib/<tool>.d/` is where other packages add to that tool**: a real directory holding one entry per contributing package, a directory named after that package and itself one directory link (`links: [.local/lib/<tool>.d/<package>/]` in the contributor's package.yml). Ownership is the path; every entry updates live. Only a tool that has extensions has one, never an empty `.d`: today `ppm.d`, libraries ppm sources after its own (`anfs_lib_ext ppm`: `anfs/ruby`'s `ppm.d/ruby/ruby.sh`, the `install_gem` hook helper), and `wsm.d`, harness adapters: executables that wsm never sources (`anfs/claude`'s Claude Code adapter, `wsm.d/claude/{hook,settings}`: anfs/claude's install.sh runs `settings install`, which writes the hooks through which Claude Code runs `hook`; the adapter implements wsm's contract, spaces, `agm coordinator claim|release`, `agm __listen --hook`, the `coordinator:` and `anfs:` that `wsm install` records; it finds core's libraries at `<lib>/anfs` from `<lib>/wsm.d/claude/`; wsm, one script, has no `lib/wsm` beside it). `anfs.d` is anfs's: anfs/nats's `anfs.d/nats/bus.sh`, and the git hook runner's pieces, `anfs.d/<package>/hooks/<hook>` (anfs/anfs's, anfs/vrm's: "Git hooks"); the runner runs them, never sources them. An extension that sources a sibling of its own looks in its own `<tool>.d/<package>/`, never in the tool's directory.
- Tests: `packages/core/tests/link.bats` (the library, under `/bin/bash` too; the stow comparison
  skips without stow), `manifest.bats`, `files.bats`, `packages/ppm/tests/backup.bats`,
  `plan.bats` and `manifest.bats`, `packages/wsm/tests/links.bats`.

### The package root (ANFS_PACKAGE_ROOT)

Where `anfs package` (ppm) installs is a setting, `ANFS_PACKAGE_ROOT` (lib/anfs/paths.sh): a
directory laid out like a home, under which a package's `home/` is placed exactly as it would be
under `$HOME` (`<root>/.local/bin/pcm`, `<root>/.local/lib/anfs/tools/pcm/`, `<root>/.config/anfs/tools/pcm/pcm.env`),
with ppm's records the root's (`<root>/.local/state/anfs/tools/ppm/`). The package format is the same either
way; the root is ppm's parameter.

- **A new machine uses anfs's own**, `~/.local/share/anfs/extensions`: `anfs setup` writes it into
  `anfs.local.env` before it installs core's base, so the packages' files stay in that one folder
  and nothing is linked into the rest of the home (as gh keeps its extensions in its data folder,
  krew in `~/.krew`). One bin, `<root>/.local/bin`, reaches PATH through `anfs shell init` (and
  ahead of it `~/.local/bin`, so yours wins) and the services' units (`anfs_service_path`: a
  fixed PATH, the package root's bin, `~/.local/bin`, anfs's bin, Homebrew's and the system's, or
  the setting `ANFS_SERVICE_PATH`; then what installed packages declare, `meta: {service_path:
  [~/.local/share/mise/shims]}`; never the installing shell's PATH, anfs-k61py).
- **Not set, or set to `~`, is the home's layout**: every package linked into `~/.local` and
  `~/.config`, as before. `anfs setup` keeps it on a machine whose packages are there already.
- **Everything that finds a package's file reads the home first, then the root**: a tool's
  executable (`anfs_tool_bin`), its library (`anfs_lib_dir`), the adapters other packages add to it
  (`anfs_lib_ext <tool>`: ppm.d, agm.d, wsm.d, dvm.d, vsm.d, pmm.d, anfs.d), its shipped settings
  (`<tool>.env`: `_anfs_conf_shipped`; your `<tool>.local.env` stays in `~/.config/anfs/tools/<tool>`),
  a file a package ships in a tool's config directory (`anfs_conf_file <tool> <file>`: agm's
  `hooks.yml`) and a directory of them (`anfs_conf_dirs <tool> <sub>`: pmm's `installers/` and
  `provisioners/`, pcm's `edges/`; the home's first, so yours wins), a `~/` path a package.yml
  names (a `migrate:` step's, a `save:` hook's: `anfs_home_path <rest>`, anfs-walj8), the
  shell snippets (`anfs shell init` loads `<root>/.config` then `~/.config`, band
  by band), the git hook pieces, and anfs's commands from packages (`anfs-<name>`). A tool or a
  package's file never names `~/.local/...` or its config directory for what a package ships: it
  asks these, so it works in both layouts (3b5848eb). A hook's
  `BIN_DIR` and a pinned binary (`anfs_pin_link`) are the root's bin.
- **Under a root ppm installs extensions**: the software a package declares (brew, casks, the
  distro's packages) is listed and asked for before anything is installed (`-y` installs it
  unasked; no terminal and no `-y` is 77); the system packages it installed are recorded
  (`installed_deps.system`) and removed with the last package that declares them, with what apt
  then autoremoves that it would not before; and a remove takes the packages only it brought (a
  dependency nobody else asks for) with it, said before it is asked. `ppm file` is the home's
  only.
- **A file another program reads at a fixed place in the home** (podman's
  `~/.config/containers/containers.conf.d`, ssh's `~/.ssh/config.d`, mise's
  `~/.config/mise/conf.d`, systemd's and launchd's user directories: `ANFS_PPM_HOME_PLACES`) is placed
  in the root like the rest, then linked from the home to the root's copy, so that program finds
  it; the record lists it (`home:`) and the remove unlinks it. One of the person's in the way is
  left, and said.
- **The distro's packages a package's install pulled in** are recorded too (Debian:
  `installed_deps.system_brought`, what dpkg has after that it did not before) and the remove
  takes the ones apt's autoremove leaves (something installed before recommends them), each only
  when removing it takes nothing else; dnf removes its own.
- What a package's hooks do outside the root is still theirs to undo (a systemd socket enabled,
  `/etc/subuid`), as in the home's layout.
- Tests: `packages/ppm/tests/root.bats`, and `setup.bats` (the root a new machine gets).

## Your Customization Repo

Your own repo is your organisation's default source: the highest-priority organisation of the
machine's list that a bare name reaches (`gitsrc_own_repo` in `lib/anfs/sources.sh`, into
`<org>/anfs`; ppm's `ppm_user_repo`, for hooks); `gitsrc_add_own` lists it with `resolve: auto`,
priority 1. (Claude's reading, not decided by the person: it is the first of the machine's own
organisations a bare name reaches.) Its name is an organisation's like any other (`name:` in its
`organization.yml`, else its GitHub owner); `user` and `local` cannot be one.

- `anfs setup` (its `repo` step, `lib/anfs/onboard.sh`) creates it locally: `git init` at `~/.local/share/anfs/sources/<name>/anfs` (`--repo-name`, an option only, default this machine's user name; one that cannot be an organisation's name, `user` and `local` included, is 64), with an `organization.yml` at its top (`name: <name>`, `sources: {anfs: {origin: .anfs}}`), listed first in the machine's `machine.yml` (priority 1, `resolve: auto`, its default source's origin the directory), and committed. `--repo url --repo-url <url>` (or `--repo <url>`) does what `install.sh --repo` does; `--repo new` is `local` plus anfs/git's `publish` step creating it on GitHub and rewriting its entry's url to it; `--repo skip` leaves it (the row is `skip`). This replaced `ppm customize`.
- `anfs setup` is the install made yours, then its steps (anfs-x11ls: onboard and setup are one command): the install (core, its packages, the sources, the toolkit: `lib/anfs/setup.sh`), then, at a terminal or with `-y`, the steps (without either, the install only, and a next: line). `anfs setup --steps`, a step named, `--check`, `--collect`, `--answers` or `-n` is the steps only (`lib/anfs/onboard.sh`'s `anfs_onboard`); `--sources`, `--as`, `--base` and `--dev` are the install's and refused there. `--repo` is both: a URL or a path the install registers, `local`, `new` or `skip` the repo step's answer. `--install` names packages the install installs after the toolkit (all, ask: the packages step's). `anfs setup [--check] [step...]` is the whole walk, and it is extensible: anfs owns only the runner and two steps, `packages` (what the sources offer and is not installed) and `repo`. Every other step belongs to an installed package:
  - **Declared** in `package.yml` under `onboard:` (a key ppm owns): `offer` (one line, read while the package is *not* installed, so no code of a package you did not choose ever runs) and `steps` (`name`, `summary`, `after`, `before`; names nobody has are ignored, so they never require another package; and `questions`). anfs's own two are declared the same way, in anfs/anfs's `package.yml`.
  - **Questions** (setup/06, `lib/anfs/onboard.sh`): per question a `name`, a `type` (`input`, the default; `confirm`, answered `yes`/`no`; `select`; `multi`), a `prompt` (the label: the question as a newcomer would be asked it, "What is your full name?"), a `help` (one line, why it is asked, shown under the question), a `flag` (the option's help for whoever types it; default the prompt), `choices` (a list of `{value, label, help}` maps, the label shown and the value the answer, or of `value` / `"value: description"`; or `{run: [cmd, arg...]}` printing `value<TAB>label<TAB>help` lines, label and help optional: vsm's `ppm list --all --meta vsm.backend --columns=package,title`), `none` (a `multi`'s extra choice `none`, labelled so, "Neither": it picks nothing, and an `installs:` question installs nothing for it), `power: true` (never asked of a newcomer: the default is taken, or the option; `--<name> ask` asks it: the profile and the extra packages), a `default` (a value, a list for `multi`, `{run: [...]}`: its first line, every line for `multi`, or `{answer: <question>}`: that question's answer when it has one, else the `run:`; `{user}` in a value is this machine's user name), a `check` (an extended regex every answer must match; a `select` answer that is none of a listed choice must match it), `when: {other: value}` (asked only then), `kind` (the option's value word; default the name upper-cased) `collect: false` (an option only: the step asks for it itself, ssh's `authorize`), `secret: true` (an `input` asked hidden, never written to an answers file nor to the facts: given when applying) and `installs: true` (the answer names a package, or packages for a `multi`: the walk installs those not installed, `ppm install --by manual`, before the step runs, then looks for the steps they bring; vsm's `backend`, whose choices are `ppm list --all --meta vsm.backend`). A `run:` is an argument list, never a shell: its first word is `anfs` itself, a tool in `~/.local/bin`, else found on `PATH`; it must only read (it runs while answers are collected), and one that fails gives nothing. **What a question says is a newcomer's** (`skills/anfs-tool`, "Onboarding text", MUSTs; `anfs tool validate`'s `onboard` row fails a question with no prompt or help, and a listed choice labelled with a `<org>/<name>` id): no tool names (anfs, ppm, vsm, fnox, psm) and no ids in a prompt, a help or a choice a newcomer sees; a package is shown by its `title:`. **Every question is an option of `anfs setup`** (`--<name> <KIND>`, its `flag` (else its prompt) as the help, a listed choice set added; a `multi`'s is `<KIND>...`, repeating, and any other given twice is a usage error): derived, never written twice, read from every source's packages when the line is about onboard, so `--install ssh --key local` works in one go. Before a step that is not done runs (its detect first), the walk answers what its questions lack: given (an option) and checked (64 when the question does not take it); else a person at a terminal is asked (`anfs_prompt`, again until the answer is one it takes); else `-y` takes the default; else the step asks itself, which without a terminal is its usage error naming the option. The answer is `CLI_OPT[<name>]` and `onboard_opt <name>` in the step. `anfs setup` is `cli_cmd --asks`: `-i` asks only what the steps lack, never every option.
  - **Dependencies** (setup/06): the steps in play are anfs's own, every installed package's, and those of the packages a profile or an `installs: true` answer brings, with **every package those depend on** (`depends:`, resolved as ppm resolves an install: `anfs_resolve`): picking anfs/git brings anfs/ssh's `key`. They are taken dependencies first (a package's steps before those of the packages depending on it; then `after:`/`before:`), each step and each question once.
  - **Profiles** (setup/06): a stack named `onboard-*` in a source is a profile (core's `onboard-minimal`: anfs/git, anfs/agm; `onboard-full`: anfs/git, anfs/ssh, anfs/vsm, anfs/agm). When a source has one there is a `profile` question, a power one: **`onboard-full` (the highest-priority source's) unless `--profile` names another** (`anfs __profiles --default`; `none`, the walk of what is installed, when no source has onboard-full), never asked unless `--profile ask` (its choices by description, `anfs __profiles`). `--collect` says the profile in one plain line, its description (`-v`: its id). The profile's packages' steps are in play though none is installed (only its own `packages:`, not its `stacks:`'); applying it is `stm install -y <profile>`, so its packages are claimed by `stack:<profile>` and `stm remove <profile>` undoes it; then their steps run. The `profile` row (and question) is there only when a profile exists; one no source has is 64.
  - **Collect, then apply** (setup/06): `anfs setup --collect [-o FILE] [--fresh] [step...]` asks every question of the steps in play and acts on nothing. It is written for a newcomer: an intro (what is about to happen, the profile, the parts, and that nothing changes yet), then the steps grouped by their `topic:` (a step's heading, "About you"; a package's topics first, in walk order, anfs's own last) under a heading with progress ("Your keys and GitHub (2 of 4)"; none with `-y`), a step already done said as "Already set up: <summary>", and at the end the answers said back as given (a choice's label), where they were saved, and the command that applies them; step names and packages only with `-v`. The extra packages (`packages`, its `install` question) are a power question too: asked only with `--install ask`, else what `--install` names (each step's detect, side-effect free by contract, decides what is done: a done step is said and not asked, `--fresh` looks at nothing; the questions' `run:` commands only read). A step of a package an `installs: true` answer picked joins, from its package.yml, though nothing is installed. It writes the answers, mode 600, to `~/.config/anfs/answers.yml` (CONFIG: the person's declaration) unless `-o`: `answers:` (name: value, a `multi` a list), `done:` (steps not asked) and `left_out:` (secrets answered, not written). A file there is replaced after a yes, or with `-y`. `-y` takes every default unasked; with no terminal and no `-y` it is 77. `--answers FILE` makes them the walk's options (an option on the line wins; a name no question has is warned about and left out; 66: no file, 65: no `answers:` map), so `anfs setup --answers FILE -y` is unattended and `-i` asks only what the file lacks. With `--collect`, `--answers` gives the defaults offered. **`--answers FILE -n`** (`--dry-run`) says what applying would do, step by step and package by package, and acts on nothing: each step's detect only (a package that is installed; a done step is "nothing to do"), its answers (a secret only as given; one in `left_out:` or not answered "asked at apply", `-y` its default), what anfs's own steps would do, and every install with the claims it would make (`stack:<profile>` for a profile's packages, `manual` for a pick, `dep:<layer>` for what they depend on; one already installed, or by an earlier step, "the claim is added"). No `ppm install`, not even `-n`: `ppm install -n <pkg>` is that preview. An answer a question does not take is 64 as when applying; `-n` with `--collect` or `--check` is 64.
  - **Implemented** in the package's `install.sh` as `onboard_<step>_detect` (true when done, no side effects: it is all `--check` runs) and `onboard_<step>` (detect, then apply). The contract and the helper functions (`onboard_get/set`, `onboard_opt`, `onboard_detail/state`, `onboard_next` (what the person runs to finish a step it skipped, said as a `next:` line once the walk is over; ppm 0.7.2), `onboard_propose/confirm/ask/choose`, `onboard_user_repo`, `onboard_commit`) are in `lib/ppm/onboard.sh`.
  - **Run** by `ppm __onboard <repo/pkg> <function>`, one process per call, so steps share what they learn through a facts file that lasts for the run. Exit 0 is done, 1 is not done, anything else ends the walk (64: a question no option answered).
  - Nothing is recorded: a rerun does only what is missing. `-y` takes proposals but never installs an offer, authorizes a key, picks a vault or publishes a repo; those need their option.
  - `anfs/git` (identity; github and publish, each a `confirm` question, `--github`/`--publish yes|no`: github's sign-in needs a browser, so with no terminal the step is skipped with a `next:` line and `-y` unattended goes on), `anfs/ssh` (key, access) and `anfs/vsm` (backend) use it. (`anfs/1password`'s 1Password steps, pm, pm-key and pm-github, were removed in the anfs space's secrets/03: secrets setup is vsm's; onboarding is being redesigned, `units/onboarding.md`.) Tests: `packages/core/tests/onboard.bats` (the runner, with a fixture source) and stack's `packages/git/tests/onboard.bats` (those steps, with `gh` and `ssh-add` stubbed).
- Its `core` package, if it has one, is a layer of `anfs/core` (`packages/anfs`, its name before
  anfs-mku3m, is still installed, with a note to rename it), so files it ships win over the toolkit's defaults: an `anfs.env` of its own if it wants one (the list of organisations is never a package's: only `anfs organization` and `anfs source` write `~/.config/anfs/machine.yml`) (it replaces core's whole; a machine's values belong in `anfs.local.env`, a tool's in `~/.config/anfs/tools/<tool>/<tool>.local.env`).
- `install.sh --repo <url> [--as <name>]` (a git URL or a local path) and `anfs setup --repo
  <url>` add it with `gitsrc_add_own` (`anfs organization __own <url> [<name>]`, plumbing, prints
  the name): an organisation of the machine's list, `resolve: auto`, priority 1, its default source
  cloned or linked. Its name: `--as`; else the name the machine's list has for an organisation
  whose default source is cloned from `<url>` (a rerun; `gitsrc_url_norm` makes GitHub's ssh and
  https forms one); else the GitHub owner, lower case (`github.com/rjayroach/.anfs`: `rjayroach`);
  else (another host, a local path) the repo's name. A GitHub repo other than `.anfs`, another host
  and a local path are its default source's `origin`. A name another organisation has stops it
  (1: `--as`), nothing added; nothing is guessed.
- `ppm file claim` defaults to it (`ANFS_PPM_DEFAULT_REPO` unset: `ppm_user_repo`).
- Local-path sources are never pulled: after pushing it, `anfs source update <org>/anfs origin=<git
  url>`. Nor is a source whose directory is a link, whatever its list says (`gitsrc_linked`):
  `install.sh --sources`'s links. `anfs source list` shows the link's path as its URL.
- **`install.sh --sources DIR`** (`_ANFS_INSTALL_SOURCES`; the docs' `units/setup/07`): local
  checkouts, laid out as the sources' directory (`DIR/<org>/anfs`, `DIR/<org>/<label>`:
  `gitsrc_subdir`), for the sources install.sh would clone: anfs/kernel (in place of the clone;
  piped, its bootstrap libraries too) and every source the lists name (the tool's own, and the
  machine's after `--repo`; explicit ones too), linked before anything would clone them (`link_sources`,
  before `install_repo` and again after it). A directory no list names is not made a source (`anfs
  source create`); a source directory already there is left. The round trips and an install in a
  test box (anfs/anfs's AGENTS.md) install this way: no pre-linking or list of their own.

## Homebrew Ownership

Homebrew supports one owner per installation (`/opt/homebrew` on Apple silicon macOS, `/home/linuxbrew/.linuxbrew` on Linux; Intel Macs are not supported). The user who installed it owns it and is the only one who installs, updates or upgrades formulas. Other users on the machine run the tools but never write to the prefix. ppm puts brew on PATH itself (`brew_env`), skips `brew update` for non-owners, and uses `brew_require_owner` to tell a non-owner which command the owner has to run (`ppm upgrade`: the formulas are `skipped` and a note names the owner and the `brew upgrade` to ask for).

## Claiming and Protecting Files

Three levels of ownership for an individual file: ppm owns it (default), *you* own it in
*your repo* (`claim`), or *you* own it locally with ppm detached (`protect`).

- `ppm file claim <file...> [--repo REPO] [--package NAME]` copies files into `REPO/NAME/home/` and links them from there (`anfs_link_one`, that file only). The default repo is `$ANFS_PPM_DEFAULT_REPO` (default: your own repo, `ppm_user_repo`; settable in `ppm.local.env`). The default package has the same name as the owning package. A new package with a different name gets `depends: [<owner>]`.
- `ppm file adopt <repo/package> <file...>` is `claim` for files no package owns yet (`ppm file claim <file...> --package repo/package`; `--package` accepts that form everywhere). The target is mandatory and the package is created if missing. Directories are refused: pass `dir/*` and let the shell expand it, so exactly the named files move. Directories are always real with a link per file, so files a tool creates there later stay local until added too.
- **Never put a space in a package**: a space is a directory with a `space.yml` under a source's `spaces/`, and wsm links it into its organisation's spaces (`organizations/<org>/spaces/`; implode unlinks it). A space stowed by ppm would be files no tool can remove. Files in a wsm tree go into the source with `wsm file adopt`, not `ppm file adopt`.
- Protected files are refused by `claim`/`add` (unprotect first): claim would link them again.
- A path inside a directory link (`~/.local/lib/anfs/tools/pcm/x.sh`) is refused by `claim`, `add` and
  `protect`: it is a file of the source itself ("inside anfs/pcm's directory link
  ~/.local/lib/anfs/tools/pcm").
- `ppm file release <file...>` deletes the claimed copy, restores the owner's link, and removes the claimant package if it becomes empty.
- `ppm file protect <file...>` turns a package-managed symlink into a plain local copy (preserving its content) and records it in `protected.yml`. ppm then never re-links or force-removes it — including under `-f` — so you can customize it without a repo. The file is also dropped from its package's tracker.
- `ppm file unprotect <file...>` removes it from `protected.yml`; the next `ppm install -f <package>` re-links it.
- `-n` (`--dry-run`) on each of them makes every check the run makes (a refusal is the same),
  then prints the plan and changes nothing (no run lock, nothing written into a source, nothing
  committed): the package made, each file copied, linked, unlinked or deleted, the empty package
  that goes, each record; `file reset` without `-y` prints the same plan before its question.
  `packages/ppm/tests/file-plan.bats`.
- Claims are recorded in `~/.local/state/anfs/tools/ppm/installed/claims.yml` (file → claimant, owner); protections in `~/.local/state/anfs/tools/ppm/installed/protected.yml` (a plain list of `$HOME`-relative paths). The per-package trackers are updated to match.
- None of these touch git. Commit the changes in the repo yourself.
- `ppm install -f` never deletes a file of yours. `stow_package` (`installer.sh`) deletes only a link into the sources (the plan's `other`); anything else in the way (`conflict`) is moved to `~/.local/state/anfs/tools/ppm/backup/files/<path>` and recorded in `backup/manifest` (`repo/pkg<TAB>path`). `ppm remove` of that package puts it back (`_backup_restore`, skipped by a reinstall), and `ppm implode` restores whatever is left before it deletes the state dir, beside the path as `<path>.pre-ppm` when the path is taken. The first backup of a path is the pre-ppm original and is never replaced. A backup that is no original of the person's is dropped, not restored, with a note (`Dropped the backup of ~/<path>, not restored: ...`; remove and implode, `_backup_stale`): a link that points nowhere from `~/<path>` (into a clone that is gone, a pre-anfs ppm's), or a link into the sources (ppm's own, which `-f` deletes now rather than backs up). `packages/ppm/tests/backup.bats`.

## Moving a resource between sources (lib/anfs/move.sh)

```
ppm move anfs/rails user          # a package
wsm move lgat/tech/web rws         # a space, and the spaces under it
<tool> move <source/name> <to-source> [-n] [-f]
```

A resource's directory (`<dir>/<name>`: `packages/rails`, `spaces/tech/web`) moves to another
source **with its history**, as commits, and one commit in the origin removes it. **A move
commits, by design** (history is commits): it is the one place the toolkit commits on the
person's behalf. It never pushes, and leaves both repositories clean, or as they were when it
fails. `-n` prints the checks, the commits that would be replayed (and whether the replay works),
and the tool's own steps; it changes nothing.

**The tool orchestrates; the library supplies building blocks**, with no hooks or callbacks. A
tool that has a move declares it with `anfs_move_cli <noun> <arg-kind>` (the same help, `-f` and
`-n` everywhere) and writes its own `cmd_move`, which reads top to bottom with its own functions
around the two others. A tool without a `cmd_move` has no move (pcm, pmm and psm: linker plan 06).

- **`anfs_move_check [-f] <dir> <id> <to> [deps-fn]`** prints one line per check,
  `<state><TAB><check><TAB><detail>` (`ok`, `refused`, `forced`, `note`); 0 go on, 1 refused (`-f`
  would go on), 2 refused whatever the flags.
  - Always refused: a bare name (it is a layer in every source; `<id>` is `<source>/<name>`), a
    resource the origin does not have (or without its marker), the same source, a destination that
    is not a configured source or has no clone, a source that is not a git repository (a local
    directory has no history to carry), **the path in the destination** (there, tracked, or a file
    on the way: `-f` never overwrites a source), either repository in the middle of an am, rebase,
    merge, cherry-pick or revert, on no branch or with no commit, and **uncommitted or untracked
    changes inside the resource's own path** (what moves is what is committed).
  - Refused unless `-f`: other uncommitted changes in either repository (the commits still hold
    only the path); **dependents** that resolve it now and would not after (the rule is
    `resolve.sh`'s: a dependency resolves from the depending source's position down, so moving
    *up* hides it from the dependents below its new place, and one named `<from>/<name>` never
    resolves again); **its own dependencies** that would not resolve from the destination's
    position down (moving *down* can lose them); a `stacks/*/stack.yml` in any source naming
    `<from>/<name>`. Each with the file that says so. Nothing is rewritten.
  - Notes: the layers before and after (a kind that layers), which source a bare name finds
    after (a kind that does not layer: every one but ppm's), the branches the commits land on, and that nothing is pushed.
  - Positions are in the whole source order: the destination may not hold `<dir>/` yet.
    `deps-fn` is what the tool gives `anfs_resolve` (`meta_depends`, `_space_deps`); without it
    the dependency checks are skipped and said. A nesting kind (`_ANFS_NAME_NEST`,
    `_ANFS_RESOLVE_MARKER`) moves a resource with every one under it.
- **`anfs_move_tree [-n] <dir> <id> <to>`**: `ANFS_MOVE_METHOD` (`replay` or `copy`),
  `ANFS_MOVE_COMMITS`, `ANFS_MOVE_WHY`; one line at the end (`moved packages/rails: stack -> user,
  10 commits replayed`); 0, or 1 with both repositories as they were.
  1. `git format-patch -k --root HEAD -- <path>`: every commit that touched the path, cut down to
     it (merges are skipped).
  2. **A trial in a scratch repository**, then a **verification**: the path's tree equals the
     origin's, and every replayed commit's author, author date and whole message equal the
     origin's (`git log --no-merges -- <path>`). Only a replay known to work touches the
     destination. The am flags, each for a reason found on real history (2026-10-22: 92 of 93
     resources replayed exactly): `-k` (a `[wip]` subject keeps its brackets), `--keep-cr` (CRLF
     files), `--whitespace=nowarn` (no warnings, and no one's `apply.whitespace=fix`), `--no-3way`,
     `--committer-date-is-author-date` (the committer is whoever moves it; the dates are the
     author dates), `--no-verify` (no applypatch hooks: the history was judged where it was made),
     `--no-message-id`.
  3. Into the destination: the same am, verified again; on any failure `git am --abort`, `git
     reset --keep` to the recorded HEAD, then the copy. A staged change there (`-f`) skips the
     replay (`git am` needs a clean index). **The copy**: exactly what is committed (an index of
     its own, `read-tree` and `checkout-index`: modes and links kept, no export attribute), one
     commit `<path>: moved from <from>` naming the origin's URL and SHA, where its history is, and
     why it was not replayed. What fails a replay: merged parallel branches that linearise into a
     conflict (user/claude's history), a message holding a `diff --git` line (am refuses it) or a
     `---` line (am cuts it silently: the verification catches it).
  4. Out of the origin: `git rm -r` and one commit `<path>: moved to <to> (<method>, <sha>)`
     limited to the path. The copy and this commit run the repository's hooks (a manifest it creates),
     and the path is added again after them. If this commit fails, both are put back. What the
     origin ignores in the directory (`.DS_Store`) goes to the destination, so nothing left at the
     old path resolves as a resource.
- **ppm** (`lib/ppm/move.sh`): `anfs/core` and `anfs/ppm` refused without `-f`; every link the
  tracker lists must still be the package's (`anfs_link_plan` says `keep`), else nothing changes
  (`ppm install -f`, or `ppm file protect`, first); the tracker's files unlinked (no remove hooks;
  `links: {src}` links point outside and stay; copies are the user's); the tree; the tracker moved
  unchanged to `installed/<to>/`; the same files linked from the destination (a higher layer's and
  protected files left alone); then claims (claimant, owner), the callback registration and the
  backup manifest's owner renamed. No install hook, no mise, no resources: only the place changed.
- **wsm** (`cmd_move`): a space and every space under it (a source's root space is refused: move
  the spaces under it). Besides the check, refused: the place under the root taken, a moved space
  with `wrong`, in-the-way or leftover links (`wsm install -f` first), and unless `-f` a relative
  `psm.skills` repo that leaves the moved directory. Then the tree; when installed, the
  directory under the root moves in one rename (the clones, the copies and the user's files with
  it), the links are made again from the new source (a link dangling into the sources is the plan's
  `replace`), local-path skills are installed again from it, `git worktree repair` runs in each
  clone with linked worktrees (`agm job`'s), and the events are `remove` with the old ids and
  `install` with the new (an ovm vault link naming the old id is then `unknown`: said). Ids are
  never rewritten.
- `anfs mv <source/name> --to <source>` (linker plan 03) will only run the owning tool's `move`.

## Dependencies

- `yq` (mikefarah/yq) — for YAML parsing of package.yml and tracker files
- `git` — repo cloning and updates

Links are made by the toolkit itself (`lib/anfs/link.sh`); GNU Stow is not needed. A machine that
has it keeps it: nothing uninstalls the formula, and `stow -D` still undoes a package (the links
are the ones it wrote).

## Running a job's code: ANFS_JOB

`ANFS_JOB=<job> <tool> ...` runs a job's copy of the tool (`<work>/<job>/`, anfs/anfs's `anfs
work`), with the job's libraries, on **live data**: this machine's sources, settings, state and
machines. It is how a person tries a branch before it merges (`ANFS_JOB=config-03 pcm list`);
anything the command changes, it changes for real. Tests never use it: they run a checkout's
code by path under a temp `HOME`, and `agm job run`/`env` and every test helper unset it.

- **The preamble**: every entry script's first lines after `set -euo pipefail` (a comment above
  each part says what it is), before `bash.sh`, so they run under macOS's 3.2: the library's
  lookup ("Where the library is"), then the hand-over:

  ```bash
  _anfs_lib=${ANFS_LIB:-}
  if [ -z "$_anfs_lib" ] && _anfs_lib=$(command -v anfs); then
    while [ ! -f "${_anfs_lib%/*/*}/lib/anfs/paths.sh" ] && [ -L "$_anfs_lib" ]; do
      _anfs_l=$(readlink "$_anfs_lib"); case $_anfs_l in /*) _anfs_lib=$_anfs_l ;; *) _anfs_lib=${_anfs_lib%/*}/$_anfs_l ;; esac
    done
    _anfs_lib=${_anfs_lib%/*/*}/lib/anfs
  fi
  [ -z "${ANFS_JOB:-}" ] || [ ! -f "$_anfs_lib/job.sh" ] || . "$_anfs_lib/job.sh"
  ```

  `distro/bin/{anfs,ppm}` take their own path instead of the `anfs` on PATH (`$0`, links
  followed the same way).

- **`lib/anfs/job.sh`** (bootstrap set): only the copy run as `~/.local/bin/<tool>` hands over
  (`$HOME` as given or canonical), so a job's copy, a test's or a checkout run by path never does:
  no loop, no marker. The job is `organizations/<org>/jobs/$ANFS_JOB` (`anfs_job_dir`: the one
  organisation that has it) with a `.job.yml`; none, or a name with a `/` or a leading dot: `anfs:
  no job <job> in <dir> (agm job list)`, exit 64. The
  copy: the installed link's text reads `.../sources/<org>/<label>/<rest>`, the copy is
  `<job>/<label>/<rest>` (`<job>/<org>/<rest>` for a default source, `<label>` anfs) when the job
  has that worktree and the file; then `exec`, arguments
  intact. No copy: the installed tool goes on. `anfs: running job <job>` once per run on stderr
  (`_ANFS_JOB_SAID` is exported so the tools it runs stay quiet), copy or not.
- **Libraries** (`paths.sh`): the installed `paths.sh`, under `ANFS_JOB`, sources the job's copy of
  itself and returns when the library is in the sources (`.../sources/<org>/<label>/<rest>`: a
  checkout's `distro/lib/anfs`; Homebrew's never hands over), so `_ANFS_LIB_DIR` (the directory of
  the `paths.sh` that ran) is the job's `lib/anfs` when the job has core; `_ANFS_LIB_INSTALLED`
  stays the one the run started with (what a repo's hook runner and `anfs shell init` name). A
  tool sources `bash.sh` and `paths.sh` from `$_anfs_lib` (the preamble's) and everything else
  from `$_ANFS_LIB_DIR`. Its own library directory is
  `anfs_lib_dir <name>` (pcm, pmm, tsm): the job's copy of the directory link
  `~/.local/lib/anfs/tools/<name>` (the paths register's `tool` activity, its `lib` base), else
  the installed one. A tool's extensions, `lib/<name>.d/<package>`,
  are `anfs_lib_ext <name>`: each contributor's directory as `anfs_lib_dir` maps it (ppm's).
- A tool the job does not have runs as installed, with the job's `lib/anfs` when the job has core.
- **Environment only**: `ANFS_JOB` and `ANFS_JOB_TMP_DIR` in a settings file are
  ignored with a warning (`anfs_conf_env_only`).
- A new entry script starts with the preamble (`packages/core/tests/job.bats` holds core's, and
  stack's, anfs/anfs's and user's `pjm` when they sit beside core).

## Development

The work is in the anfs space's document store, [anfs-io/docs](https://github.com/anfs-io/docs)
(cloned as `<spaces>/anfs/docs`): units (`units/<unit>.md`), items (`items/<id>-<slug>.md`)
and documents, written to dsm's [FORMAT.md](packages/dsm/FORMAT.md) (the `dsm` skill is the short
form): the store, its items, units and documents, all dsm's.
1. Read the unit for its objective and decisions (`dsm item show <unit>`), then the item you work on
   (`dsm item show <id>`: its spec, plan, tasks, what it waits on, its documents). Take new work from
   `dsm item list --unblocked`.
2. Implement and test.
3. Every commit for the item, in any repo, carries the trailer `Dsm-Item: <id>`: that is how its
   progress is known, never written by hand.
4. Write what happened in the item's `## Log` (or `<id>-<slug>.log.md` beside it), file what you
   found as new items (`dsm item create`), and `dsm item set <id> state=done` when it is done. In the docs
   store commit only your paths, `git commit --only -m ... -- <paths>`, and run `dsm validate`.

**Never `git reset --hard` or `reset --keep` a clone onto an upstream with unpushed commits** (a
source, a worktree, the docs, runtime): push them or keep them on a branch first; a sync that
would drop commits stops and asks the person ("Syncing a source: never drop a commit").

### Lib Structure

ppm is the installed anfs's: the `ppm` script and its libraries are `distro/bin/ppm` and
`distro/lib/ppm/`, beside the library every tool shares, `distro/lib/anfs/` (its settings and
shell snippets are the `anfs/ppm` package's, `~/.config/{sh,zsh,bash}/`: Shell Integration).
The `ppm` script holds only bootstrap: paths, library sourcing, flag parsing and dispatch. Each
command lives in the lib file for its area, next to its helpers:

```
distro/lib/anfs/     what every tool sources
  bash.sh      # the bash floor (5.2): re-exec under a newer bash, or exit 69. Sourced first by
               # every entry point; bash 3.2, the bootstrap set (bootstrap.list)
  bootstrap.list # the bootstrap set, the one list of what runs before the floor (anfs-s6ld2)
  shell.sh     # the shell loader, sourced by an rc (zsh and bash), not a tool: anfs_shell_load
               # <root> <shell> [band...], ANFS_SHELL_BANDS. See "Shell Integration"
  job.sh       # ANFS_JOB=<job> (bash 3.2, bootstrap set): the entry scripts' preamble sources it;
               # anfs_job_handover, anfs_job_find, anfs_job_map/anfs_job_where. See "Running a
               # job's code: ANFS_JOB"
  link.sh      # the linker: anfs_link_plan / anfs_link_apply
               # (<from> <to> <files-file> [skip-file]), anfs_link_check, anfs_unlink, anfs_unlink_tree,
               # anfs_link_one, anfs_link_owner, anfs_relpath, anfs_link_text, anfs_link_src_state,
               # anfs_unlink_src. See "Linking" below
  manifest.sh  # links:, files:, platforms: of a package.yml or space.yml (yq):
               # anfs_manifest_read, anfs_manifest_plan, anfs_manifest_match
  files.sh     # real files in a target: anfs_files_plan / anfs_files_apply,
               # copy-if-missing; the file operations of linker plan 03 go here; anfs_lock,
               # anfs_write_atomic
  record.sh    # install records: the run lock, atomic writes, the by: list (anfs_record_*). See
               # "Records"
  platform.sh  # platform() (macos/debian/fedora) and os() (macos/linux), bash 3.2, bootstrap set
  log.sh       # anfs_info/warn/die/fail/debug, the log file (anfs logs), ANFS_DEBUG, ANFS_TRACE
  callbacks.sh # anfs_callback_register/unregister/invoke/list/file: callbacks across processes
  events.sh    # the event log: space ids (anfs_space_id_new/_read/_write), anfs_event_log (one CloudEvent
               # per line in STATE, built by _anfs_ev_envelope only), anfs_event_space_at/_named, and
               # events ls (anfs_event_cli, anfs_event_ls; read through _anfs_ev_parse only). anfs
               # and wsm source it. See "Events"
  actors.sh    # the harnesses' actor declarations (meta.actor, through ppm, cached): anfs_actors_load,
               # anfs_actor_of; events.sh sources it on its first detection. See "Events" (Who)
  service.sh   # a user's long-running service: a launchd agent or a systemd user unit, written (absolute
               # paths, PATH, HOME), loaded, stopped, removed, asked (anfs_service_*; _ANFS_SERVICE_OS for
               # tests). The bus's two; rpc.sh (socket-activated) stays as it is. Timers too
               # (anfs_timer_*: StartInterval, or a oneshot unit and its .timer): anfs/updates's
  upgrade.sh   # anfs upgrade and anfs updates (anfs_upgrade_cli): the host's update settings
               # (machine.yml's updates:), the check, the sequence with its callbacks and events, the
               # way back, the timer's __upgrade_tick. See "Updates"
  layers.sh    # cascades: layers merged lowest first with per-key rules, each value's layer kept,
               # shown as YAML with a `# <layer>` comment per value or JSON (values, provenance,
               # layers). anfs organization show, wsm show's Policy. See "Cascades: one library"
  pins.sh      # pinned release binaries: anfs_pin_read/_fetch (pins.yml; sha256 checked; CACHE, then
               # DATA), anfs_pin_link/_unlink (~/.local/bin). anfs/nats and anfs/anfsd
  tool.sh      # anfs tool (new, check; sourced only for them): a tool written from tool/template/,
               # and packages checked against the standard's mechanical rules in a temp HOME;
               # anfs_tool_read_settings and anfs_tool_internal_settings, the settings rule settings.bats
               # applies too. See "Writing a tool: anfs tool"
  tool/template/ # the generated tool, placeholders {{tool}} {{TOOL}} {{OWNER}} {{description}} {{author}}
               # and #{{if records}} ... #{{else}} ... #{{end}} blocks (anfs tool new --records)
  tool/calls.awk # anfs tool validate's calls rule: a call to another tool's install or remove passes --by
  secrets.sh   # anfs secret, the secrets contract (sardine anfs-ftkl4 Q4): get, exec, set, reader
               # list|add|remove through ANFS_SECRETS_CMD, else the one ~/.local/lib/anfs.d/<pkg>/secret
               # (anfs_secrets_cmd; none or two: 69); exits 0 1 64 69 77 (a timeout 77, any other 69);
               # stdin closed and ANFS_SECRETS_TIMEOUT on every read (the adapter's process group
               # stopped); --grant terminal. anfs_secret_get <name> for a tool (REPLY, stderr dropped)
  schema.sh    # anfs_schema_check <schema> <file> <root> <shown>: a YAML value against a JSON Schema
               # in YAML (the subset its header names), with yq and bash; findings in arrays. Fails
               # closed: a file of two documents, a key twice, anchors or aliases, a control
               # character, a tag, an empty or shapeless schema is refused (1), never passed. No
               # caller yet: wsm validate's own reader (_schema_check) is to fold into it (anfs-m1y4f)
  iso.sh       # install ISOs: the store ($ANFS_CACHE_ISOS_HOME, ~/.cache/anfs/isos), anfs_iso_fetch (resume,
               # mirrors, sha256 or the publisher's checksum file), and the catalog layered over the
               # sources (isos/isos.yml, ~/.config/anfs/isos.yml first): anfs_iso_ids, anfs_iso_fetch_id.
               # pmm (its images pin a sha256; media:) and stack's ventoy use it.
               # The `iso` tool's commands are cmd_iso_* here (and complete_iso), declared by
               # anfs/iso's lib/anfs/tools/iso/cli.sh: list, pull, remove, path, prune (the store); catalog
               # list|show|create|remove|pull; source list|path|cd. An argument is an id, a file
               # name or a glob.
               # A product entry finds its releases (find:, iso catalog pull; the newest kept in
               # ~/.cache/anfs/iso-releases.tsv); <id>@<version> is one release, --arch or
               # _ANFS_ISO_ARCH its architecture (anfs_iso_release, anfs_iso_names_of, _adopt).
               # bin/iso is the one tool that calls it; pmm and stack's ventoy call the library's
               # functions, not its commands.
               # prune is refused while a catalog is not a list of entries (anfs_iso_bad_catalogs)
               # or there is no entry at all: an unreadable catalog is otherwise read as empty,
               # and every file it names would be a stray. A filename with a / is never used
  table.sh     # anfs_row, anfs_table (aligned on a terminal, tab-separated piped, --json),
               # anfs_result, anfs_json_on
  paths.sh     # ANFS_* paths, anfs_tool_paths <tool> (ANFS_<TOOL>_{CONFIG,DATA,STATE,CACHE}_HOME, then
               # the tool's settings), the settings: anfs_load_conf [tool] (<tool>.local.env, then
               # <tool>.env; the environment wins; anfs's when sourced), anfs_conf_read <file>,
               # anfs_conf_files <tool>, anfs_conf_expand <value> (a leading ~), anfs_conf_env_only <name>,
               # _ANFS_CONF_LOADED (the names it exported).
               # _ANFS_LIB_LOCAL (~/.local/lib, the adapters' place), _ANFS_LIB_DIR (the lib/anfs
               # the rest is sourced from), anfs_lib_dir <name>, anfs_lib_ext <name> (lib/<name>.d/*); under
               # ANFS_JOB it hands over to the job's paths.sh first
  config.sh    # the `config` group (Configuration): anfs_config_declare (cmd_config_list/get/set/
               # unset, complete_setting, complete_assignment), anfs_config_rows <tool>. A tool that
               # ships <tool>.env calls it among its declarations; stack's tools when core has it
  skill.sh     # agent skills through the skills CLI (Homebrew's `skills`, never npx) with a
               # scope, -g or a directory: anfs_skill_cli, _require, _agents (ppm's meta.agent's
               # ids), _package_agents, _display/_id (meta.agent's display names: a table built once
               # per process), _universal, _dir_skills, _load, _has, _status, _sync_rows,
               # _remove (never unscoped: -a for the agents a skill is on, then the shared
               # .agents/skills copy and lock entry; an unscoped remove sweeps ~/agent/skills/<name>,
               # a project's skills/<name>), _remove_for, _unlink. psm runs it with -g, wsm with a
               # space's directory
  resource.sh # the resource standard's type-free parts, for flat types: anfs_res_type, the
               # addresses (anfs_res_parse, _list: a source's, or outside one, intercepted), live
               # links over the places a tool names (_link, _link_state, _unlink), the install
               # record with --by (anfs_res_claim, _rec_rows/_get/_find/_put/_unclaim/_del/_move),
               # anfs_res_ref. skill.sh and psm are on it
  move.sh      # a resource to another source with its history: anfs_move_check, anfs_move_tree,
               # anfs_move_cli (see "Moving a resource between sources"); the one place that commits
  repo.sh      # one clone at one path: anfs_repo_name (the directory git clone would make),
               # anfs_repo_clone <url> <dir> [ref], anfs_repo_status, anfs_repo_ahead,
               # anfs_repo_dirty, anfs_repo_update (fetch, fast-forward or a clean rebase,
               # never a reset; 2 when dirty, 3 diverged and left as it was),
               # anfs_repo_push <dir> [-n] (plain git push of the current branch;
               # its outcome as the exit status). No policy, no messages: anfs source and wsm repo
               # keep theirs, except anfs_repo_push_cli, the push command both share (names or
               # --all, -n, the list, the exit status; the caller fills ANFS_PUSH_IDS/_DIRS)
  sources.sh   # gitsrc_*: source lists, the TTL and marks, linking local paths, provides, the
               # `src` command, over repo.sh (which it sources from where it really lives, its
               # link resolved: every tool that sources sources.sh has it, and a pull that brings
               # repo.sh works before anfs/core is installed again); anfs_gitsrc_env points it at
               # anfs's lists
  cli.sh       # the command line: cli_cmd / cli_group declarations, and from them help, the
               # check of the line (CLI_OPT), `__complete`, cli_run, anfs_confirm
  resolve.sh   # the one lookup library: anfs_sources <dir> [local], anfs_catalog (a local origin
               # and a marker: pcm, pmm), anfs_find, anfs_id, anfs_list, anfs_ids, anfs_resolve
               # <dir> <deps_fn> (topo sort with the same-or-lower-priority dependency rule; the
               # first match of a name, _ANFS_RESOLVE_LAYERS for ppm's layers; _ANFS_NAME_NEST for names that nest to any depth, the
               # first segment the source when it is one, and _ANFS_RESOLVE_MARKER for the file a
               # resource's directory must hold: wsm's spaces, lgat/tech/web and the root lgat)
distro/lib/ppm/
  core.sh        # API for package hooks: arch(), add_to_file(), remove_from_file(),
                 # debug(), user_message(), ppm_fail() (os() and platform() are lib/anfs/platform.sh's)
  platform.sh    # system_pkg_*() (apt/dnf), _system_sudo(), brew_prefix(), brew_env(), brew_owner(),
                 # brew_is_owner(), brew_require_owner(), update_brew_if_needed(), ppm_login_shell()
  sources.sh     # collect_repos() (the sources holding packages/), update_ppm_if_needed()
  packages.sh    # list, show, path, deps; collect_packages(), find_package_dirs() and resolve_deps()
                 # (over resolve.sh), package.yml reads, install trackers
  by.sh          # who asked (by:): the install's claims, remove's decision and the dependents
                 # guard, prune. See "Records"
  installer.sh   # install (and install -n), remove; install_single_package(), remover(),
                 # stow_package() (the manifest, one plan over links, copies and links out of the tree,
                 # -f, then all of them), plan_package() (-n), unstow_package(),
                 # _PPM_SKIP_FILE, _backup_file(), _pkg_manifest() (with
                 # _pkg_key_errors: unknown keys), _reload_stowed_libs()
  file.sh        # file claim|reset|protect|unprotect (file_command), claims.yml, protected.yml
  move.sh        # move: cmd_move over lib/anfs/move.sh (unlink, tree, tracker, relink, renames)
  implode.sh     # implode: every installed package removed, dependents first, then ppm's dirs
  completion.sh  # completion
```

Rules for `lib/anfs`: it only defines functions (and paths.sh its variables), depends on no tool, takes its configuration from its own variables (`GITSRC_*`),
and runs under `set -euo pipefail`. Every tool sources `bash.sh` and `paths.sh` from the
preamble's `$_anfs_lib` and the rest from `$_ANFS_LIB_DIR` (the job's under `ANFS_JOB`); nothing
names `~/.local/lib/anfs`. It never reaches the rest of
core's tree by a path relative to itself (`$_ANFS_LIB_DIR/..`): through `_ANFS_CORE_DIR`.

#### Where the library is (ANFS_LIB, _ANFS_CORE_DIR)

- **One way, for every tool**: core's and stack's commands, their package hooks, the harness
  hooks (anfs/claude's, anfs/opencode's, anfs/pi's), the git hook runner and its pieces find `lib/anfs` as
  `ANFS_LIB` when it is set (as Ruby finds a library through `RUBYLIB`: a checkout's
  `distro/lib/anfs`, for live changes), else the installed anfs's: `<prefix>/lib/anfs` beside the
  `anfs` on PATH (`<prefix>/bin/anfs`), its links followed until a prefix has one (its
  `lib/anfs/paths.sh`: `~/.local/lib/anfs` is the tools' libraries, never core's, and a package's
  `home/.local/lib/anfs` holds its own, so a directory alone says nothing). That is
  Homebrew's prefix (`$(brew --prefix)/lib/anfs`, the same path across upgrades) or, on a
  developer's machine, the core checkout's `distro/` (`~/.local/bin/anfs` a link to its
  `distro/bin/anfs`). No prefix is written into a tool: it differs on macOS and Linux, and a
  package of another kind comes later. The `anfs` and `ppm` commands take their own (`<prefix>`
  from their own path). A package hook that ppm runs uses the library ppm loaded
  (`$_ANFS_LIB_DIR`). No script finds it through a sibling checkout, and nothing links it into
  `~/.local/lib`. With neither (no `ANFS_LIB`, no `anfs` on PATH) a tool says so and exits 69.
- **A developer's machine** (`anfs setup --dev`) runs core's checkout, the source `anfs/kernel` on main:
  `~/.local/bin/{anfs,ppm}` link to its `distro/bin`, and `ANFS_LIB=<core>/distro/lib/anfs` is in
  `anfs.local.env`, so the services use it too. An installed formula is then ignored: the
  shell's `~/.local/bin` comes first.
- **A tool reads `ANFS_LIB` from the environment only**: it picks its library before it reads a
  setting, so `anfs_load_conf` never exports the settings file's line into a run.
- **The services read it from anfs's settings file.** Put `ANFS_LIB=<dir>` in
  `~/.config/anfs/anfs.local.env` (`anfs config set ANFS_LIB=<dir>`): the unit files are written
  with it in their environment (`lib/anfs/service.sh`'s `_anfs_svc_env` for anfs/nats' NATS and
  anfs/anfsd's anfsd, `lib/anfs/rpc.sh` for the API's socket; `anfs_conf_value`, the
  environment first), and `anfs shell init` exports it, so the daemons and the shell use the same
  library. launchd and systemd read no settings file, so a change takes effect when the units are
  written again (`ppm install anfs/core anfs/nats anfs/anfsd`) and in a new shell. The units name
  the installed anfs's own command (`_ANFS_LIB_INSTALLED`'s `bin/anfs`).
- **The version**: `anfs --version` (and `ppm --version`) is the release's: `<prefix>/lib/anfs/VERSION`,
  core's own, tracked in a checkout (`distro/lib/anfs/VERSION`, core's `version_file`: vrm's push
  hook raises it with the release resource) and written by the formula in an install. A package that needs a newer anfs says so,
  `meta: {anfs: {min: X.Y.Z}}`; `ppm install` stops, before anything changes, on an older one,
  and offers the upgrade where the version is available (lib/ppm/anfs.sh): a Homebrew keg,
  `brew upgrade anfs-io/tap/anfs-core` with the doors' formulas installed (`anfs-io/tap/anfs-agents`,
  `anfs-io/tap/anfs-fleet`; by their names before anfs-mku3m, `anfs` and `fleet`, too; anfs-k61py:
  the formulas of one release; a formula too old: `brew update`, asked, then again), then
  `anfs/kernel`'s ref moved to the new tag when it follows one; a source's checkout, `anfs source
  update <source>` then `ppm install anfs/core` only (`next: ppm upgrade`). Asked at a terminal,
  `-y` unasked, 77 without either; then the new ppm runs the same arguments, once
  (`_PPM_ANFS_UPGRADE_RUN`). A compare that gives no answer refuses (`_ppm_version_cmp`). `ppm_anfs_upgrade_allowed` is where policy
  (anfs-m1y4f) may hold it. `anfs tool validate` warns on a min above the anfs a package is developed
  against.
- **A source and the formula in step**: `anfs setup` makes the source `anfs/kernel` follow the tag
  of the installed anfs's release (`ref: v<version>`, `anfs source update anfs/kernel ref=v<version>`); a pre-release or `--dev`
  follows the default branch.
- **`_ANFS_CORE_DIR`** (paths.sh) is core's directory, the one way the library reaches the rest of
  core's tree (anfs/core's `package.yml` for `anfs setup`, the shipped `columns.yml` for `anfs
  tool`): the source `anfs/kernel` (`$_ANFS_SOURCES_DIR/anfs/kernel`), a job's worktree of it under
  `ANFS_JOB`, or the environment's value (a test, a tree run in place).

**The bash floor is 5.2.** Everything but the bootstrap set is written for it: associative
arrays, `mapfile`, namerefs, `"${a[@]}"` on an empty array under `set -u` (no
`${a[@]+"${a[@]}"}`, the guard macOS's 3.2 needs). macOS ships 3.2 and always will, so
`lib/anfs/bash.sh` is what makes the floor true there (anfs-s6ld2), and every entry point sources
it first, at top level, before anything else (only the `ANFS_JOB` preamble comes before it):

```bash
source "$_anfs_lib/bash.sh"
```

- Under an older bash it re-execs the script with a newer one found **by path**
  (`$HOMEBREW_PREFIX/opt/bash/bin/bash`, `/opt/homebrew/...`, `/usr/local/...`, linuxbrew's), or
  exits 69 saying how to get one. Never `command -v bash`: PATH puts `/bin` first in launchd's
  default (a GUI app's, a harness's desktop app's, git's from an editor), sshd's, `env -i`'s and
  `path_helper`'s (see Shell Integration), so `env bash` finds 3.2 on a machine that has 5.
- **Children inherit the floor.** After a re-exec, and on a macOS run started on a newer bash by
  its path while PATH's bash is `/bin/bash`, the bash formula's directory
  (`<prefix>/opt/bash/bin`: bash and bashbug alone, so nothing else is shadowed) goes first on
  PATH. So whatever an anfs tool starts (a resource's hook through `#!/usr/bin/env bash`, `bash x`,
  `bash -c`) meets the floor too. A bash that is no formula's leaves PATH alone; Linux's
  `/bin/bash` meets the floor and PATH is never changed.
- **Who sources it**: a script an anfs tool starts inherits the floor and needs no guard (a
  container's `bind`, `upgrade` and other hooks, pcm's edges, a git hook runner's pieces, a
  package's `install.sh`, which ppm sources). A script anything else starts sources `bash.sh`
  first: the tools, a harness's hooks (`lib/agm.d/<harness>/hook`, `lib/wsm.d/...`), the git
  hook runner, what launchd or mise starts (ruby's postinstall), a person's command. A hook that
  must never fail its harness treats bash.sh's 69 as nothing (its EXIT trap). `bash.bats` checks
  core's entry points.
- `#!/usr/bin/env bash`, never `#!/bin/bash` (3.2 on a Mac), in every file that runs on the host,
  a test's fakes too. A machine image's files (`images/<name>/`) run in its guest and may name
  either.
- `anfs` and `ppm` source it only if it exists.
- **The bootstrap set stays on 3.2**, and is named once: `lib/anfs/bootstrap.list` (paths in
  anfs/kernel). It is what runs before Homebrew's bash exists on a fresh Mac (a Mac fleet node's
  first boot too): `install.sh` and what it sources (`ANFS_BOOTSTRAP_LIBS`: lib/anfs's
  `platform.sh`; `PPM_BOOTSTRAP_LIBS`: ppm's `core.sh`, `platform.sh`), `bash.sh` itself, and
  `job.sh` with its `roots.sh` (the preamble's, before the floor), with the tests that run them on
  `/bin/bash`. No bash 4+ syntax in them; each says so in its header (`BOOTSTRAP SET`), and
  `bash-floor.bats` parses each under `/bin/bash`. They may call functions from bash 5 libraries,
  as long as that only happens once the real `ppm` runs. A file joins only when it runs before
  the floor does.
- **The validates hold it** (`anfs_validate_bash`, lib/anfs/validate.sh), in `ppm validate
  package` (so `anfs tool validate`) and `pcm validate`: `bash.shebang` fails a
  `/bin/bash` shebang, `bash.bootstrap` a file written for 3.2 (its header, "3.2-safe", a test run
  under macOS's `/bin/bash`) that the list does not name. `bash-floor.bats` runs them over
  `distro/` and `install.sh`.
- **A test's PATH**: a test that must keep PATH minimal starts it with the floor's bash
  (`$(dirname "$BASH")` or a link to `$BASH` in its bin), never a bare `/usr/bin:/bin` that a
  hook it runs directly would meet as 3.2; a tool under test passes the floor on by itself.
- Code that predates the floor (wsm, ppm's `packages.sh`, pmm's `image.sh`) still uses parallel
  arrays. Convert it when it is next changed, not for its own sake.

**The yq floor is 4.54.1** (`ANFS_YQ_MIN`, paths.sh; report 70c5f942): the library's yq
expressions use if/then/else, which mikefarah's yq has from 4.54.1, and an older one fails them
with its error dropped (`2>/dev/null`), so a tool exited 1 saying nothing. Every tool that loads
paths.sh checks the yq first on PATH once a command (`hash`, no fork; its `--version`, about 9 ms,
unless `_ANFS_YQ_CHECKED`, exported by a pass, names it: what the command starts is not asked
again; nothing is written) and, below the floor, exits 69 with `<tool>: needs yq >= 4.54.1, found
<version> (<path>): brew upgrade yq`. No yq at all is left to the commands that need it. ppm's
`package.yml` declares yq (brew, which has no version to pin) with the minimum beside it; raise
both when the library starts using a newer yq feature (`packages/core/tests/yq.bats`).

**Every tool's command line is `cli.sh`'s**: see "The Command Line" above. An extension declares
its commands where it defines them: `cli_group <group>` and `cli_cmd "<group> <cmd>" ...` next to
`cmd_<group>_<cmd>` (no package adds ppm commands now; a package's command is an `anfs-<name>`).

Library sourcing in `ppm`: every `*.sh` in `$PPM_LIB_DIR` (`lib/ppm/` beside the `lib/anfs` it loaded: `distro/lib/ppm`), then every `*.sh` of each package's directory in `$PPM_EXT_DIR` (`~/.local/lib/ppm.d/<package>/`: package-contributed extensions, e.g. anfs/ruby's `ruby.sh`), by package, then file (`anfs_lib_ext ppm`: under `ANFS_JOB`, the job's copies). A fresh machine gets ppm with the
formula; `anfs setup` installs `anfs/ppm` and `anfs/core` with it.

### Testing

Unit tests are bats, no network (local bare repos over file://). The whole set, several files at once, is `packages/core/tests/all`; while working, run only the file you touch (or `--changed`, below). It took about 2 minutes in the foreground before the `slow` tag (measured 2026-10-24, 8 at a time on an M-series Mac), most of it `agm/tests/listen.bats`'s fixed sleeps (about 100 s); listen.bats now waits on conditions (about 15 s alone), and the floor is the git fixtures of `report.bats` and the move suites (slow-log.md in the docs' notes/dev-speed has the numbers). Run where anfsd's runs used to, under background QoS, it took about 19 minutes.

- **The order**: each file's time goes to `${XDG_CACHE_HOME:-~/.cache}/anfs/test-times`
  (`<seconds> <file from the repo's root>`, merged with what is there, a file gone dropped), and
  the next run starts the longest first; a file with no time yet goes before them, largest first.
- **A per-test timeout**: `tests/all` exports `BATS_TEST_TIMEOUT` (60 s unless set; the longest test is about 20 s alone), so a test
  that hangs fails on its own, by name (`# timeout after 60s`). Two traps come with it (bats
  1.14): a bare `wait` in a test also waits for bats' watchdog, a job of the test's shell, so it
  waits the whole timeout (wait for your own pids: `wait "$pid"`); and a test that fails leaves
  its watchdog running, so a file with a failure ends up to the timeout late. `runner.bats` checks
  no suite has a bare `wait` or unsets `BATS_TEST_TIMEOUT`.
- **`not`, not a bare `!`**: a line `! command` fails a test only as its last line (bash's errexit ignores a negated command), so a check that something did not happen is `not command` (`packages/core/tests/not.bash`: `load not` in anfs's suites, `load ../../anfs/tests/not` elsewhere; wsm's, pcm's and pmm's helpers load it), a pipeline through a process substitution (`not grep -q x < <(a | b)`); `runner.bats` flags a line that starts with `! ` (or has `&& ! `) in any suite, a `! a || b` guard and an `if` aside.
- **The changed set**: `tests/all --changed [base]` (base `main`) runs only the files the change touches: `git diff --name-only <base>...HEAD` plus what is uncommitted, mapped by `packages/core/tests/affected` from the files' own `X.sh` words and `for v in ...; do ... $v.sh` lists, read at each run (comments left out), so there is no map to keep. A doc (`*.md`) is the smoke set (`system`, `cd`, `stacks`, `settings`, `rpc`, `work`, `isolation`, `registry`); a test file is itself; a helper, the files that load it; a library every tool loads (`bash`, `paths`, `work`, `log`, `cli`, `table`, `callbacks`, `sources`, `repo`), or one such a library loads, everything; another library, the tests of the tools that load it (through the libraries that load it), and the files that source it; a tool's file, its own suite (for anfs: the files of `anfs/tests` that run `anfs`) and the files elsewhere that run one of its commands (`anfs-<x>` also as `anfs <x>`) or name the file; a `package.yml` whose only change is its version, nothing; the runner itself, a path no rule fits, a rule that finds no file, or no merge base, everything. Every rule but the version adds the smoke set. `tests/all --changed --explain` prints each changed path, its rule and its files, and runs nothing: check the map with it. A `--changed` run prints `--changed <base>: N of M files` above the usual summary line, and a run without the timing tests says so there too. `affected.bats` covers each rule on a fake repo.
- **A fix's suite** (a bug report's, the bug-fix skill: its subagent, then the coordinator's
  check): the test file the fix adds or changes, then the changed set once, in the job:
  `agm job run <job> kernel -- packages/core/tests/all --changed main --rerun --no-timing
  </dev/null` (its last line, `N passed, N failed, N files, J at a time, Ns`, quoted in the
  answer). The whole suite (`--slow`) stays the person's, before a merge.
- **--rerun**: a file that failed runs once more, alone, after the others; a pass then counts; its first run's failures are printed under `== <file> (flaky: its first run)` and the summary says `flaky: <file>`, so it stays seen. A dispatched verify runs `tests/all --changed main --rerun` (the anfs space's `space.yml`); the full suite stays the person's, before a merge.
- **The `timing` tag**: the tests that measure CPU or a latency budget (`ps -o time=`, `cpu_5s` and the like, `EPOCHREALTIME`, `/proc/<pid>/stat`) carry `# bats test_tags=timing` on the line above the `@test`. They fail on a busy host, not on a bug, so `tests/all` leaves them out (`--filter-tags '!timing'`) when `ANFS_RUN` is set (a run anfsd dispatched) or with `--no-timing`, and runs them otherwise. `runner.bats` checks every such test is tagged.
- **The `slow` tag**: a test over ~10 s in the foreground carries `slow` in its `# bats test_tags=` (with `timing` when it is one too: `test_tags=slow,timing`). `tests/all` leaves the slow tests out (`--filter-tags '!slow'` on the files that have them) and says `slow tests left out (--slow runs them)` above the summary; `--slow` runs them (the full suite before a merge, the post-merge run). A `--changed` run has a file's slow tests when the change touches the file itself or a path its `# slow-when: <path or glob>...` line names (repo-relative, one line in the file's header), and says which; `tests/affected --slow` marks those files `<file> slow`. Today: `agm/tests/listen-idle.bats` (the two idle-CPU tests; slow-when: agm's coordinator.sh, lease.sh, events.sh, listen.bash). `runner.bats` checks every file with slow tests has a slow-when line whose paths exist. A file whose every test a tag leaves out passes (`--allow-empty-suite`).
- **Waiting, not sleeping**: a test of a follower (agm __listen, events follow) sets `_ANFS_TEST=1` and `_ANFS_EVENT_TICK=0.05` (events.sh: the tick's length, 0.01 to 0.99 s; the real one is 1 s) and `_ANFS_EVENT_TICKS=<file>` (each tick writes its count there), and waits for a round of the follower (`a_round` in `agm/tests/listen.bash`) instead of a fixed sleep; the fake clock (`_ANFS_LEASE_NOW=@file`, written whole with a `mv`) drives TTLs, windows, `--max` and the backoff. A negated check mid-test is `not <command>` (listen.bash): bash's errexit ignores a bare `! command`, so it only counts as a test's last line.
- **One full run at a time**: a run of every file (no tools, or a `--changed` that maps to everything) takes `${XDG_CACHE_HOME:-~/.cache}/anfs/tests.lock` (`anfs_lock`, lib/anfs/files.sh: the holder's pid inside, a dead holder's broken); a second waits, says `all: waiting for another full run (held by pid N, ...)`, and starts when it ends. Two full suites at once on 8 CPUs once took 20 minutes instead of 2. A run of some files takes no lock.
- **The history**: each run of `tests/all` appends to `${XDG_STATE_HOME:-~/.local/state}/anfs/tests/<YYYY-MM>.jsonl` (the UTC month; bats runs with `--timing`), for audits, and removes the months before the last `ANFS_TESTS_KEEP_MONTHS` (12: this one and the 11 before); each line is one write to the file opened for appending, built by the runner's own escaping (no jq), strings cut at 500 bytes. A `test` line per test: `{"kind":"test","run":<id>,"file":<from the repo's root>,"n":N,"name":..,"ms":N or null,"ok":bool,"skip":bool}`; a `file` line per file: `{"kind":"file","run":<id>,"file":..,"secs":N,"passed":N,"failed":N,"timed_out":N}` (the last run of it: a rerun's when there was one; secs the first's); then the `run` line: `{"kind":"run","at":<UTC>,"id":<YYYYMMDDTHHMMSSZ-pid-random>,"repo":<the checkout's directory name>,"head":<sha or null>,"dirty":bool,"mode":"full|changed|files","base":<--changed's or null>,"selected":N,"total":N,"passed":N,"failed":N,"skipped":N,"flaky":[<files>, at most 20],"jobs":N,"secs":N,"slow":<--slow: bool>,"anfs_run":<ANFS_RUN or null>,"host":<hostname -s>}` (`passed` without the skipped; `total`: every file, pmm and pcm left out unless they are on). No event is logged: that would load paths.sh, log.sh and events.sh into the runner and reach the bus from inside test runs. After the summary line, the 5 slowest files, as RSpec's `--profile` prints them. `runner.bats` covers it with a temp `XDG_STATE_HOME`.

**pmm's and pcm's suites are off until further notice** (2026-10-19): too slow to run on every
change. Their helpers skip every test and `tests/all` leaves them out; the person runs them by
hand with `ANFS_TESTS_PMM_PCM=1` (ROADMAP.md, "Last"). Agents do not turn them back on.

```
bats packages/core/tests     # lib/anfs: paths.sh's settings (conf.bats; settings.bats: each tool's <tool>.env
                             # documents what it reads), sources.sh, repo.sh, skill.sh, resource.sh, resolve.sh, link.sh, manifest.sh, files.sh,
                             # bash.sh (the floor, the bootstrap set), install.sh --sources (install-sources.bats),
                             # log.sh, callbacks.sh, table.sh, cli.sh (registry.bats), anfs callback list/log,
                             # move.sh (move.bats: fixture repositories, bare remotes over file://),
                             # tool.sh (tool.bats: a tool generated, installed by ppm, its own
                             # tests and anfs tool validate passing),
                             # events.sh (events.bats: log, ls, follow; ANFS_EVENT_LOG=on per command)
                             # tests/all itself (runner.bats: the order, the times file, the timeout,
                             # --rerun, the timing and slow tags, --changed, the lock, the history;
                             # affected.bats: the map, slow-when)
                             # Run bats with </dev/null: pmm's ssh stub reads stdin, and a test
                             # run that inherits an open one waits on it forever
bats packages/ppm/tests      # ppm: callbacks, meta, linking and -f's backups, install -n, links:/files:/platforms:,
                             # brew update's interval (brew.bats), ppm move (move.bats)
                             # (manifest.bats: platform, brew and mise stubbed)
bats packages/pcm/tests      # pcm: sources, validate, remove
bats packages/psm/tests      # psm: skills from sources, install, implode, never npx (skills CLI stubbed)
bats packages/nats/tests     # anfs/nats's hooks: pins (curl serves fixtures), STATE, server.conf, the service (stubs)
bats packages/anfsd/tests    # anfs/anfsd's hooks (the release or ANFS_ANFSD_BIN), anfs bus (curl, launchctl,
                             # systemctl stubbed: status rows, start/stop/restart, logs, nats --) and
                             # anfs bus
bats packages/agm/tests      # agm: agm.bats (harnesses, sessions, session hosts, sync, check, with stub
                             # adapters), coordinator.bats and listen.bats (the lease: take, release,
                             # show, __listen), headless.bats (fixture runs, a stub
                             # anfsd, a process group the test starts for stop; PATH holds no harness),
                             # job.bats (jobs: sources cloned from local bare repos, the real wsm)
                             # and interaction.bats
bats packages/wsm/tests      # wsm: install (spaces at any depth, ownership, specs, dependencies, the root, -f,
                             # repositories), the state (ls), path/remove/new/add/repo/implode, events,
                             # links: (links.bats), skills: and wsm skill, the ppm callback (skills.bats,
                             # skills stubbed: it logs its cwd), wsm move (move.bats), space ids and
                             # wsm event ls (ids.bats; space_def writes an id unless NOID=1)
bats packages/pmm/tests      # pmm: images (sources, templates, validate, qemu argv, build, provisioners, list,
                             # what is on a build), machines (sources, sizes, validate, run/up/exec/snapshots/reset/
                             # remove, the macOS limit, media), networks, projects. qemu, ssh, tart
                             # and virsh are stubbed, and _PMM_SOCK_DIR is the suite's own
```

The end-to-end round trips (Linux in a podman box, macOS in a tart VM), their harness, the `acme`
fixture and the test boxes are in the anfs/anfs source (`tests/`, `containers/`, `machines/`; its AGENTS.md).

pmm, for real (qemu, hvf/kvm; a few minutes for Debian on Apple silicon):

```
packages/pmm/tests/e2e-cloud-init [debian|fedora]
    # a cloud image built and tested; a project's machine (t09-<distro>/box) whose user_data
    # makes a user with its key and sudo, writes a file, runs a command, mounts a tmpfs, installs
    # a package; the volume; exec's argv and shell's line; user_data once across a reboot and a
    # snapshot's reset, again after a reset onto the build; everything removed
packages/pmm/tests/e2e [debian|fedora]
    # the image: validate, show (every file the build reads), build --test, a cache-hit rebuild,
    # export -c, qemu-img check; a child (image new --from, one step) built on it and run; then two
    # machines from the one build (a size, a volume, run), exec, down, up again (the disk and
    # the settings persist), snapshot/reset, reset onto the build, the build kept while a machine
    # or a snapshot is on it (image remove is refused), prune, rm, implode
```

It runs the working tree's pmm under a temp `HOME` with its own `_PMM_SOCK_DIR` and the repo as
the source `anfs/kernel` (its images, and the catalog their ISOs are in); only the ISO store is the
real one.

**Jobs testing at once** (agm's `agm job`: a job is `<work>/<job>/`, worktrees on one
branch). `agm job run <job> [repo] -- <cmd>` sets the job's variables, from its number `n`, and
runs the command in the job's directory or that repo's worktree (`agm job run a core -- bats
packages/pmm/tests`); the tests use the variables when they are set:

| Variable | Value | Used by |
| --- | --- | --- |
| `ANFS_JOB_NAME`, `ANFS_JOB_NUMBER` | the job's name and number | the harness's box names (`anfs-test-<distro>-<n>`), the tart lock's holder |
| `ROUNDTRIP_SRC_ROOT` | `<work>/<job>` | the round trips: the job's trees |
| `_PMM_SOCK_DIR` | `/tmp/pmm-job-<uid>-<n>` | pmm's helper (`<dir>/bats`) and e2e (a fresh `<dir>/e2e.*`) |
| `ANFS_PMM_SSH_PORT_BASE` | `2222 + 100 × n` | pmm's helper (machine suites from it, image suites 50 above) and e2e |
| `TMPDIR` | `/tmp/anfs-job-<uid>-<n>` | every `mktemp` |

- The ISO store is shared and read-only to tests: the bats helpers use a temp one, only an e2e
  reads the real store.
- tart allows two macOS guests in all: anfs/anfs's `roundtrip-macos` takes `$ANFS_STATE_HOME/work/tart.lock`
  (exit 75 while another run holds it, naming the pid and the job).
- **No test may name `/tmp/pmm-<uid>` (or Linux's `$XDG_RUNTIME_DIR/pmm`), point a `*_HOME` at a real home, write under the real `~`,
  or kill by pattern** (`pkill`, `killall`). `packages/core/tests/isolation.bats` greps every
  suite's bats files, helpers, stubs and e2e scripts for those; the round trips and the harness,
  whose `~` is a box's, are not covered. What no grep sees, a suite that never sets
  `_PMM_SOCK_DIR`, pmm refuses itself: under bats (`BATS_TEST_TMPDIR` set) the live directory, set
  or defaulted, is exit 69 before any command (`sock_dir_path`, `lib/anfs/tools/pmm/core.sh`).
- **A suite that sets `HOME` unsets what a run or a session leaves**: `ANFS_JOB`, and `ANFS_RUN`,
  `ANFS_ACTOR`, `ANFS_SPACE`, `ANFS_EVENT_SPOOL_DIR` and a harness's variables, at the
  top of the file or in the helper it loads. Under anfsd every run has them (`agm
  redispatch` refuses with `ANFS_RUN`), so a suite that inherits them fails only when dispatched.
  isolation.bats checks it.
- **A harness's variables are cleared through `_ANFS_TEST_UNSET`, never by name.** It holds
  variable-name prefixes, space-separated, and the harness's stack package exports it (a
  `00-env` shell snippet appending its prefixes); a test unsets every variable under them:
  `unset ... $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done)`, that exact form (the
  one isolation.bats reads). Core's tests name no harness and no harness's variable
  (`"${!<HARNESS>@}"`, `<HARNESS>CODE`): that is a layering hit, and a new harness needs no
  change in core. `anfs tool new`'s test template has the line.

pmm runs under `set -euo pipefail`, so every best-effort `tart` call needs an explicit guard
(`tart delete` on a missing VM exits 2 and would otherwise kill the command mid-run). The same
option is why **a list is never piped into `grep -q`**: grep leaves at its first match, the writer
is cut short, and pipefail turns a match into a failure, now and then (`tart_exists` reads the
names into a variable first).
