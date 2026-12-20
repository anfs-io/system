# dsm — document store manager

A space's plans, backlog, decisions and documents, kept as Markdown in a git repository and read
by people and agents alike.

A **docs store** is the repository a space's `space.yml` names in `stores: {docs:}`. It holds
**units** (`units/<unit>.md`: an area of work, its decisions, its feature catalog), **items**
(`items/<id>-<slug>.md`: one file per piece of work, plan, bug, idea or task) and **documents**
(ADRs, standards, guides, research, notes), each typed in its front matter. Whether an item is
being worked on or merged is never written by hand: dsm reads it from git, from the trailer
`Dsm-Item: <id>` on the commits in the space's repositories. The rules are
[FORMAT.md](FORMAT.md) (format 2.5); `dsm lint` checks them.

dsm finds the stores on your machine through wsm: nothing is registered, and every host gets the
same stores from `git pull`. A store can read the stores above it (its parent spaces' docs), and
an item can name an item of any store (`<store id>:<id>`, or by its prefix).

## Install

```bash
ppm install core/dsm
```

sqlite3 (3.38 or later, with FTS5 and JSON) is required for the index; ppm installs it on Debian
and Fedora, and macOS has one. ripgrep (`rg`) is optional: `dsm search --grep`, and search with
the index off, use it.

## Commands

| Command | What it does |
| --- | --- |
| `dsm list [--unit u] [--state s] [--kind k] [--tags t] [--up] [--unblocked]` | The items of the store you are in: `ID KIND STATE PROGRESS UNIT TITLE`; `--json` every field, with what git and `after` derive |
| `dsm show <id\|unit\|path> [--url]` | One item, unit or document: its fields, its progress, its documents, what it names and what names it |
| `dsm docs [--type t] [--unit u] [--status s]` | The store's documents: `PATH TYPE DATE STATUS UNIT TITLE` |
| `dsm decisions` | Every ADR and every unit's decision, newest first |
| `dsm features [<unit>]` | A unit's feature catalog, one row per feature in build order |
| `dsm units list \| sync` | The units; `sync` rewrites each unit's generated list of its items |
| `dsm new item --kind k --unit u "<title>"` | A new item with a fresh id (`--attach research\|review\|findings <id>`: a typed attachment) |
| `dsm new doc --type adr\|standard\|guide\|note "<title>"` | A new document at its type's home |
| `dsm state <id> <state> [--note]` | draft, ready, done or dropped: one commit of the item, with its trailer |
| `dsm set <id> priority\|assignee\|unit\|after\|tags <value>` | A field of an item, one commit |
| `dsm promote <id\|unit#slug>` | An idea made a plan; a catalog's row made an item |
| `dsm verify <id>` | The person's review of an item (refused for an agent) |
| `dsm next` | What can start now: ready and not blocked, the first first |
| `dsm graph [<id>\|--unit u] [--format mermaid]` | The dependency graph of `after`, as layers or a Mermaid flowchart |
| `dsm search <words>` | Look for words in every store you see: `REF TYPE STORE SNIPPET` |
| `dsm index [stats]` | Bring the store's index current; `stats`, what it holds |
| `dsm ask <id> --question TEXT [--type t]` | Ask the person questions about an item, answered beside it in the ui |
| `dsm answer <id> <Q> [value]` | Answer one (the ui's answer panel writes through this too) |
| `dsm wait <id> [--answered all\|any] [--timeout S]` | Wait until an item's questions are answered |
| `dsm questions [id] [--state s]` | The open (or any) questions of the store or an item |
| `dsm notice publish\|list\|show\|respond\|final\|withdraw` | The register's notices: what the organisation is expected to know (FORMAT.md 2.12) |
| `dsm store list \| show \| spaces` | The stores found here (`STORE SPACE KIND SOURCE REPOS`); one store; each installed space's docs store and register |
| `dsm lint [dir]` | Check a store against the format: `FILE LINE RULE SEVERITY MESSAGE`; exit 0 clean, 1 an error, 2 warnings only |
| `dsm format github --out <dir>` | GitHub issue forms from the format |
| `dsm migrate [dir]` | Move a store onto dsm's files (below); `--to 2.1`, documents typed by front matter |
| `dsm config list \| set NAME=value` | dsm's settings |

Every command has `--help`; `dsm help <topic>` (`stores`, `documents`, `notices`) explains the
ideas. Most take `--json` and `--store NAME` (a store by its prefix) or `--repo` / `--space` to
address a store from anywhere.

## The store's files

```
<store>/
  .anfs/id                 the store's id (wsm repo id --new <repo>, then commit it)
  .anfs/store.yml          its settings: prefix, format, planned, priorities, docs
  .anfs/commits-map.tsv    written by dsm migrate: older commits, to their items
  units/  items/  adr/  standards/  notes/  guides/  notices/
```

```yaml
# .anfs/store.yml
format: 2.1
prefix: anfs          # its items' ids are anfs-<hash>, and it is named anfs
```

## A space's stores

```yaml
# space.yml
stores:
  docs: docs          # the space's docs store, a repository of the space by name
  register: docs      # where its notices go (default: the parent space's, else the top's docs)
  also: [core, stack] # repos beyond the space's tree whose commits count for its items
```

A store's items count the commits of every repository of its space (and of child spaces with no
docs of their own) and of `stores.also`. A space with no `stores: {docs:}` reads its parent's.

A register can be a store of its own with no items: a repository with `.anfs/id`,
`.anfs/store.yml` and `notices/`. `dsm lint` checks only its notices.

## Settings

`~/.config/dsm/dsm.env` documents them; set yours with `dsm config set NAME=value` (written to
`dsm.local.env` beside it).

| Setting | What |
| --- | --- |
| `DSM_UI_URL` | The anfs ui's base URL: `dsm new` and `dsm show --url` print a record's page, `--json` carries it as `url` |
| `DSM_INDEX` | `off`: no index, every read goes to the files |

`DSM_AGENT` and `DSM_SESSION` are set in an agent's shell by the layer that runs it: what the
agent writes is marked as generated by it, and `dsm verify` is refused.

## The index

Each store has an SQLite index, `~/.cache/dsm/<store id>.sqlite3`, rebuilt from the files and git
whenever they change (nothing in it is the truth: delete it and it is built again). It makes
`list`, `search` and the references between stores fast. The stores found are cached in
`~/.cache/dsm/stores.tsv`, found again when a source, a space or a store's settings change.

## Moving a store onto dsm

A store kept before dsm has its settings in `chorus.yml` and its commits trailered
`Chorus-Item:`. dsm reads such a store, but `dsm lint` reports it as not migrated and its items'
progress is not counted until it is:

```bash
dsm migrate ~/spaces/<space>/docs -n     # what it would do
dsm migrate ~/spaces/<space>/docs --commit --trailer "Dsm-Item: <id>"
dsm lint ~/spaces/<space>/docs
```

It writes `.anfs/store.yml` from the old settings (keys that are not dsm's stay in the old file),
moves the README's format line into it, gives the units' generated lists dsm's markers, maps every
commit with the old trailer to its item in `.anfs/commits-map.tsv`, and fills the space's
`stores.also` where it has none (commit that in the space's source). From then on, commits carry
`Dsm-Item:`. Running it again maps what came with the old trailer since, from a host not updated
yet.

## For tools built on dsm

A tool above dsm (a workflow: a guard, a session brief, reports) reads the records through dsm's
CLI with `--json`, or in process through its library:

```bash
. "$(anfs_lib_dir anfs)/paths.sh"   # and lib/anfs's log.sh, cli.sh, table.sh, files.sh
_DSM_HOT=true                       # on a hot path: no warnings
. "$(anfs_lib_dir dsm)/dsm.sh"
_stores_load                        # every store here, into the P_* arrays
```

`~/.local/lib/dsm/dsm.sh`'s header lists what it defines: the store finder (`_stores_load`,
`_store_chain`, `_project_of_repo`, `_project_of_dir`, `_project_here`, `_wsm_source`), `_locate`
(where a path is: its repo, branch and default branch), `_cache_fresh` and `_cache_open` (a cache
the same way dsm keeps its own), the format's libraries (`_format_lib`, `_index_lib`, `_write_lib`,
`_qa_lib`, `_notice_lib`), front matter read by awk, and small helpers. It sets
`DSM_{CONFIG,DATA,STATE,CACHE}_HOME` and `DSM_LIB`.

## Changes

- **0.1.0**, 2026-12-20: dsm, the records of a docs store as their own tool: the format (2.5),
  the store finder, the index and search, questions, the register. `.anfs/store.yml`,
  `Dsm-Item:` and the commits' map; `stores.also`; a register-only store; `dsm migrate`.
