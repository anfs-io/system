# wim — work item manager

A space's work: its **items** (`items/<id>-<slug>.md`: one file per piece of work, plan, bug, idea
or task), its **units** (`units/<unit>.md`: an area of work, its decisions, its feature catalog),
the `after:` graph between items and what git says of each (its progress). wim keeps the items'
and units' fields; their files are kept in a space's docs store by dsm (wim's kinds declare
`store: dsm`), so wim names no path and reads or writes no file of its own: it calls dsm's
commands (`dsm record list|show|create|update|commit|resolve`, `dsm git branch list`, `dsm store
show`). Whether an item is being worked on or merged is never written by hand: dsm reads it from
git, from the trailer `Dsm-Item: <id>` on the commits in the space's repositories. The rules are
dsm's [FORMAT.md](../dsm/FORMAT.md) (items 2.2, units 2.3, aliases 2.4, catalogs 2.7, the graph
7.1); `wim validate` checks the work's, `dsm validate` the store's.

## Install

```bash
ppm install anfs/wim
```

It depends on dsm (and sqlite3, through it).

## Commands

| Command | What it does |
| --- | --- |
| `wim list [--unit u] [--state s] [--kind k] [--tags t] [--after-item id] [--up] [--unblocked] [--limit n] [--after cursor\|--offset n]` | The items of the store you are in: `ITEM ALIAS KIND STATE PROGRESS UNIT TITLE`; `--json` every field, with what git and `after` derive; all rows unless `--limit`, then `--after` the page's `next_cursor` or `--offset` n |
| `wim show <id\|alias\|unit\|unit#slug\|path> [--url]` | One item (by its id or an alias: `falcon`), unit or catalog row: its fields, its progress, its documents, what it names and what names it |
| `wim create --kind k --unit u "<title>"` | A new item with a fresh id and, when active, an alias: a word of core's list no active item has (`--alias`: its own) |
| `wim update <id> <field>=<value>... [--note]` (typed `set`) | An item's fields, one commit with its trailer: `state=` draft, ready, done or dropped (`closed:`, a log line), `priority=`, `assignee=`, `unit=`, `after=`, `tags=`, `alias=` |
| `wim log create <id> <text>` | A line in the item's log, under today's entry |
| `wim promote <id\|unit#slug>` | An idea made a plan; a catalog's row made an item |
| `wim verify <id>` | The person's review of an item (refused for an agent) |
| `wim list --unblocked` | What can start now: ready and not blocked, the first first |
| `wim graph show [<id>\|--unit u] [--format mermaid]` | The `after:` graph, as layers or a Mermaid flowchart |
| `wim unit list \| render` | The units; `render` rewrites each unit's generated list of its items |
| `wim feature list [<unit>]` | A unit's feature catalog, one row per feature in build order |
| `wim decision list` | The units' decisions, newest first (the ADRs: `dsm doc list --type adr`) |
| `wim count --repo <id>...` | The items waiting on the person in many stores, in one call, each a count and its first rows, with the store's version (the ui's rail and Home; the questions and notices: `dsm count`) |
| `wim validate [dir] [-a] [--strict]` | The store's work against the format: each item's and unit's own rules, the units' lists, the catalogs, tags, `after:` (refs, cycles), the decisions, `needs:`, done items whose commits are not merged: `THING RULE STATUS DETAIL`; exit 1 on a fail (`--strict`: a warn too). The store's own rules (files, ids, aliases, links, refs, documents, the register, the glossaries) are `dsm validate`'s |
| `wim validate item\|unit [ref...] [--staged]` | Each item's or unit's own rules (front matter, type, id, title, kind, state, objective, fields): what core's pre-commit runs on the records a commit changes |

Every command has `--help`. Most take `--json`, and `--repo` / `--space` to address a store from
anywhere, as dsm's do.

## The cache

A read loads the store's items and units from dsm (`dsm record list`, every field and what git
says of them) and derives the graph and progress itself. What it loaded is kept in
`$XDG_CACHE_HOME/wim` (`WIM_CACHE_HOME`) under the store's version, the one `dsm index --json` and
`dsm record show --json` give (the store's commit and a hash of what differs from it and of its
repos' branches): the load as a script, the files' tree, the list's rows and each item's line
(what a show reads). A later read of the store at that version reads them instead of loading
again; a commit, an edit or a new file moves the version, and the next read loads the store.
Nothing in it is not read again from dsm: deleting it loses nothing.

## Benchmarks

`bench/run` (vrm's perf step) and `bench/scale`: wim's reads (show, list, list.page, validate)
timed on dsm's synthetic stores (`packages/dsm/tests/synth.bash`) of 1k, 5k and 20k items. Dev
tooling: not installed.

## Changes

- **0.52.0-dev.1**, 2026-12-26 (anfs-rp3dk): wim, the work half of dsm as a tool of its own: the
  items, units, their graph and progress; the same commands, rows and JSON as dsm's (`wim list`
  is what `dsm list` was), its records' files kept by dsm.
