---
name: wim
description: How to read and write a document store's work with wim - its items (kinds, states, blocked_by_ids, needs person, names), units, their feature catalogs, an item's log, a catalog row made an item, and what git says of an item's progress (the `Dsm-Item:` trailer). Use whenever you read or pick a space's plans, backlog or open work, create or update an item, close one, write its log, render a unit's list of items, or ask what waits on the person; also when asked what is open, blocked or ready to start.
---

# wim: the work in a document store

A document store's **items** (`items/<id>-<slug>.md`: plans, bugs, ideas, tasks) and **units**
(`units/<unit>.md`: a unit of work's objective, state, decisions and its list of items) are wim's.
The store itself, its documents, the questions asked of the person, the register and every
record's files are dsm's: load the `dsm` skill too. wim finds the store as dsm does (run it in the
directory you work in; `--store <store>`, any of its names, or `--space ID` address another), and writes every change
through dsm's store layer, one commit each. Add `--json` when a program reads the output.

The rules of the files are dsm's FORMAT.md
(`~/.local/share/anfs/sources/anfs/kernel/packages/dsm/FORMAT.md`): read it before writing an item or
a unit by hand. Every command has `--help`.

## Before changing anything

1. Find the item for what you are asked to change (`wim list --unit <unit>`, `wim show <id>`)
   and read it before changing code; when there is none, say so to the person rather than
   inventing one. Asked to pick work, take it from `wim list --unblocked`.
2. What the stores above say holds here too: `dsm notice list --in-force` first, then `wim list
   --up` and `dsm search <words>`. In a space you have not seen, load the orient skill first.

## Reading

- `wim list [--unit u] [--state s] [--kind k] [--needs person] [--up]`: the items (`ITEM ALIAS KIND
  STATE PROGRESS UNIT TITLE`); `--up` adds the stores above this one (its parent spaces' docs).
- `wim show <id|name|unit>`: one item or unit, its progress from git, its documents, what it
  names and what names it, what blocks it. An id with another store's prefix is read from that
  store.
- `wim list --unblocked`: what can start now (ready, and nothing open in its `blocked_by_ids:`). Take
  work from here, not from `--state ready`: a ready item may still be blocked (`wim show`'s Blocked by,
  `wim graph show <id>`).
- `wim list --kind unit`, `wim list --kind feature --unit <unit>` (a unit's catalog), `wim list
  --kind decision` (the units' `### D<n>.` decisions; the ADRs are `dsm decision list`): a unit is
  a document of Quire's (`type: document, kind: unit`), its catalog's rows and decisions its parts.
- `wim count`: what waits on the person in each store (WAITING).

## Items

- **Kinds**: `plan`, `bug`, `idea`, `task`. **States** are the intent: `draft`, `ready`, `done`,
  `dropped`. Progress (`active`, `merged`) is never written: wim reads it from git.
- A new finding (a bug in a tool, a loose end, a decision made) is a new item, so the next session
  finds it: `wim create --kind bug|idea|task|plan --unit <unit> "<title>"` (a title of at most 100
  characters). It prints the path and the item's ui link.
- `wim update <id> state=<state> [--note]` and `wim update <id> priority|unit_id|blocked_by_ids|name|tags=<value>`
  (typed `wim set`: `wim set <id> state=done priority=1`, several fields in one commit)
  change an item in one commit of their own. `wim update <id> kind=plan` makes an idea a plan;
  `wim create --from <unit>#<slug>` makes a catalog row an item.
- `wim log create <id> "<what happened>" [--more <file>]` writes a line in the item's log (its
  `## Log`, or `<id>-<slug>.log.md` beside it), one commit with `Dsm-Item: <id>`; an agent adds
  its own trailers with `--trailer` (once each: `--trailer "Co-Authored-By: ..."`), as on `wim
  create --commit` and `wim update`.
- **Names**: every active item has one, a plain word given it (`falcon`: list's NAME, show's
  Name; `name:` in its front matter; two or three joined by `-` once the words are spent), its
  item's for ever, closed too, never reused. It works wherever an id does (`wim show falcon`, `wim
  update falcon state=done`, `dsm ask falcon`), open or closed. To
  the person, call an item by its name, the id beside it the first time (`falcon (anfs-w6ker)`),
  and address an ask `falcon Q3`. Links, `blocked_by_ids` and `Dsm-Item:` trailers keep the id. `wim
  update <id> name=<word>` sets it (FORMAT.md 2.4).
- An item blocked by another names it in `blocked_by_ids:` (`wim create --blocked-by <id>`, `wim
  update <id> blocked_by_ids=<id>`); wim works out what is blocked, and `blocks`, the inverse (`wim
  list --blocked-by <id>`: the items it blocks). A wait on something that is no item (the person's
  go, a vendor) is the marker `**Waiting on:**` in the body, in words.
- **What waits on the person** is `needs: person` in the front matter and the step under the
  marker `**Needs the person:**` in the body. When the step is taken, take `needs` off; when the
  work is done, `wim set <id> state=done`. The only bold markers are `**Needs the person:**`,
  `**Waiting on:**` and `**Decided:**`.
- `wim update <id> verified=true` is the person's review: never run it.
- A question for the person is asked beside the item with dsm (`dsm ask <id>`: the `dsm` skill);
  a review or an evaluation for it is its attachment (`dsm doc create --attach
  research|review|findings <id> "<what it concluded>"`).

## Units

A unit (`units/<unit>.md`) holds an objective, a state and its decisions (`### D<n>.`); its list
of items between the `<!-- dsm:items -->` markers is generated: when `wim validate` says it is out
of date, `wim render`. Its feature catalog (`units/<unit>.features.md`) is read by `wim list
--kind feature --unit <unit>`; a commit for a row with no item carries `Dsm-Item: <unit>#<slug>`.

## Progress is the trailer

Every commit for an item, in any repository of the space, carries the trailer `Dsm-Item: <id>`:
that is how wim knows its progress (dsm's commit check warns when a commit has none). A commit
that serves two items carries two lines, one per item. `wim set <id> state=done` warns when no
commit names the item yet. `wim git history ls <id>` lists the commits that name an item.

## The method

[references/method.md](references/method.md) is how a plan is sized, written and handed over:
the maturity units, a plan's parts, its size.

## Validate

Run `wim validate` (the items', units', catalogs', tags', `blocked_by_ids:`'s and decisions' rules) and
`dsm validate` (the store's: ids, references, links, git, documents) after changing the store, and
fix what they flag (`THING RULE STATUS DETAIL`; exit 1 on a fail, `--strict` a warn too). A
commit of items or units runs their own rules (`wim item|unit validate --staged`, core's
pre-commit) and is refused on a fail.
