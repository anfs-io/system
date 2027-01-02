---
name: dsm
description: How to read and write a document store with dsm - its work (items: kinds, states, blocked_by_ids, needs person, names; units, their feature catalogs and decisions; an item's log; what git says of an item's progress), its documents and attachments, the questions asked of the person, the register's notices, the `Dsm-Item:` trailer on commits, its links and `dsm validate`; and its reports (the facts, the report skills and their routines: references/reports.md). Use whenever you read, pick or write a space's plans, backlog, open work, findings, decisions or documents; create, update or close an item, write its log, render a unit's list of items, search a store, ask the person a question, answer or post a notice, or put an item on a commit; also when asked what is open, blocked, ready to start or waiting on the person, where a space's work is written down, what a space did over a time, whether its records match its repositories, or which reports a space runs.
---

# dsm: a document store, its work and its records

A **document store** is the git repository a space's `space.yml` names in `stores: {docs:}`: its
records (items, units, questions, notices) and documents, as Markdown with front matter, each of
a schema (`dsm schema show`). dsm keeps all of it: the store, every record's files and the work's
engine (items and units: `dsm item`, `dsm document`). It finds every store through wsm, so run it
in the directory you work in and it reads that space's store (`--store <store>`, any of its
names: its id, its wsm repository id, its label; or `--space ID` address another from anywhere).
Every change is one commit of its own. Add `--json` when a program reads the output.

The rules of the files are dsm's FORMAT.md
(`~/.local/share/anfs/sources/anfs/kernel/packages/dsm/FORMAT.md`): read it before writing a
record, a decision or a document by hand. `dsm help <topic>` (`stores`, `documents`, `notices`)
explains the ideas; every command has `--help`.

## Before changing anything

1. Find the item for what you are asked to change (`dsm item list --unit <unit>`, `dsm item show
   <id>`) and read it before changing code; when there is none, say so to the person rather than
   inventing one. Asked to pick work, take it from `dsm item list --unblocked`.
2. What the stores above say holds here too: `dsm notice list --in-force` first, then `dsm item
   list --up` and `dsm search <words>`. In a space you have not seen, load the orient skill first.

## Reading

- `dsm item list [--unit u] [--state s] [--kind k] [--needs person] [--up]`: the items (`ITEM
  NAME KIND STATE PROGRESS UNIT TITLE`); `--up` adds the stores above this one.
- `dsm item show <id|name>`: one item, its progress from git, its documents, what it names and
  what names it, what blocks it. An id with another store's prefix is read from that store.
- `dsm item list --unblocked`: what can start now (its queue state, nothing open in its
  `blocked_by_ids:`). Take work from here, not from `--state ready`: a ready item may still be
  blocked (`dsm item show`'s Blocked by, `dsm item graph show <id>`).
- `dsm document list --kind unit`, `--kind feature --unit <unit>` (a unit's catalog), `--kind
  decision` (the units' `### D<n>.` decisions; the ADRs are `dsm decision list`): a unit is a
  document (`type: document, kind: unit`), its catalog's rows and decisions its parts.
- `dsm show <id|name|path>`: any record or document; `dsm list [--kind k]`: the store's records
  of every type; `dsm document list`, `dsm document show <ref>`: the documents.
- `dsm store list` (`STORE SPACE KIND SOURCE REPOS`), `dsm store show [store]`, `dsm store path
  [store]`: the stores, one store, its directory. `dsm store cd [store]` changes into it.
- `dsm count --store <s>...`: what waits on the person in each store (QUESTIONS NOTICES WAITING).
- `dsm search <words>`: every record, document, question, commit subject and event in this store
  and every one above it. Search before you conclude something is not written down.

## Items

- **Kinds**: `plan`, `bug`, `idea`, `task`, `epic`. **States** are the intent, each in a category
  (open, active, done, dropped): `draft`, `ready`, `done`, `dropped` unless the store declares its
  own (`dsm schema show anfs/item --store <s>`: its states, moves, tags). Progress (`active`,
  `merged`) is never written: it is read from git. An epic's done is derived from its items.
- A new finding (a bug in a tool, a loose end, a decision made) is a new item, so the next session
  finds it: `dsm item create --kind bug|idea|task|plan --unit <unit> "<title>"` (a title of at
  most 100 characters). It prints the path and the item's ui link.
- `dsm item update <id> state=<state> [--note]` and `dsm item update <id>
  priority|unit_id|blocked_by_ids|name|tags=<value>` (typed `dsm item set`, several fields in one
  commit) change an item in one commit; a move the store does not declare is refused. `dsm item
  close <id> [--drop] [--note]` moves it to its done (or dropped) state; done is refused while its
  commits are on a branch not merged, and warned of when no commit names it yet. `dsm item update
  <id> kind=plan` makes an idea a plan; `dsm item create --from <unit>#<slug>` makes a catalog row
  an item.
- `dsm item log create <id> "<what happened>" [--more <file>]` writes a line in the item's log
  (its `## Log`, or `<id>-<slug>.log.md` beside it), one commit with `Dsm-Item: <id>`; an agent
  adds its own trailers with `--trailer` (once each).
- **Names**: every active item has one, a plain word given it (`falcon`: list's NAME, show's
  Name; `name:` in its front matter), its item's for ever, never reused. It works wherever an id
  does (`dsm item show falcon`, `dsm ask falcon`). To the person, call an item by its name, the id
  beside it the first time (`falcon (anfs-w6ker)`), and address an ask `falcon Q3`. Links,
  `blocked_by_ids` and `Dsm-Item:` trailers keep the id (FORMAT.md 2.4).
- An item blocked by another names it in `blocked_by_ids:` (`dsm item create --blocked-by <id>`,
  `dsm item update <id> blocked_by_ids=<id>`); what is blocked and what it blocks are derived
  (`dsm item list --blocked-by <id>`). A wait on something that is no item (the person's go, a
  vendor) is the marker `**Waiting on:**` in the body, in words.
- **What waits on the person** is `needs: person` in the front matter and the step under the
  marker `**Needs the person:**` in the body. When the step is taken, take `needs` off; when the
  work is done, close it. The only bold markers are `**Needs the person:**`, `**Waiting on:**` and
  `**Decided:**`.
- `dsm item update <id> verified=true` is the person's review: never run it.

## Units

A unit holds an objective, a state and its decisions (`### D<n>.`); its list of items between the
`<!-- dsm:items -->` markers is generated: when `dsm validate` says it is out of date, `dsm
document render`. Its feature catalog (`records/<unit>.features.md`) is read by `dsm document
list --kind feature --unit <unit>`; a commit for a row with no item carries `Dsm-Item:
<unit>#<slug>`. `dsm document update <unit> state=<state>` changes its state.

## Documents

What you write down that is not work is a document (`type: document` and its `kind:`: `dsm schema
show anfs/document`; FORMAT.md 2.9). A review or an evaluation done for an item is its
attachment: `dsm document create --attach research|review|findings <id> "<what it concluded>"`,
then the text under it (its `description` is the conclusion, one sentence). An ADR, a standard, a
guide or a note: `dsm document create --kind adr|standard|guide|note [--unit u] "<title>"`. A
kind with a workflow of its own (an ADR's proposed, accepted, rejected; a standard's draft,
stable, deprecated) moves with `dsm document update <ref> status=<state>`. An accepted ADR is not
edited: a new one supersedes it.

A long proposal, review or evaluation is written as an item or an attachment, never only in the
conversation: the person reads it in the anfs ui, on a phone too. Report it in one line, its
link, then the numbered decisions or questions the person must answer, not a summary.

## Schemas

What a store's records are is its schemas: catalog resources (`schemas/<name>/schema.yml` and
`schema.json` in a source, addressed `<org>/<name>`), the core (`anfs/record`, `anfs/item`,
`anfs/document`) and those its `store.yml` `schemas:` names (FORMAT.md 2.6.1). `dsm schema list
[--store s]`, `dsm schema show <address> [--kind k] [--store s]` read them; a record of a kind
none of the store's schemas has is refused on write, naming `dsm schema add <store> <address>`
(the person's call: it changes the store; `remove` is refused while records of its kinds remain).
A schema's capabilities (workflow, log, sections, rollup, index, part, ...) are what the engine
does for its kinds.

A schema is the migration (`db/schema.rb`): it fixes a kind's fields and tables. A store changes
only the model's declarations over it (`validates:`, states, moves, tags, defaults), never its
fields; a new field is a new schema that depends on the old (`dsm schema create <name> --source
<org>/<label> --on <address>`).

## Questions for the person

Ask them beside the record (an item, most often), not as a list in chat: `dsm ask <id> --from q.yml`
(or `--question TEXT --type bool|select|multi|text [--options a,b]`) writes `<id>.qa.yml` beside it
(FORMAT.md 2.10) and prints its link; the item's prose refers to them as Q1, Q2. Give the person
the link in one line, run `dsm wait <id>` in the background (it exits 0 once they are answered)
and carry on; then read the answers with `dsm question list <id>` and act on them. A question in
`discuss` is the person's wish to talk it over: take it up in the conversation.

## The register

The register holds the notices to the organisation (FORMAT.md 2.12): what everyone is expected
to know.

- `dsm notice list --in-force` first, in a space you start in: a notice in force outranks anything
  older below it. `dsm notice show <id>` reads one.
- A notice naming your space **Consulted** is answered: `dsm notice respond <id>` (or its page in
  the ui). One naming it **Responsible** is acted on through an item whose `refs:` names the
  notice (`{store: <register id>, id: <notice id>}`).
- What applies to everyone is posted as a notice (`dsm notice post`), never copied into
  other stores.

## Commits carry the item

Every commit for an item, in any repository of the space, carries the trailer `Dsm-Item: <id>`:
that is how its progress is known. A commit that serves two items carries two lines, one
`Dsm-Item:` per item: naming the second only in the message leaves it unbacked, and the release's
gate stops on it. Work on a catalog row with no item carries the row's slug, `Dsm-Item:
<unit>#<slug>`. In the document store, commit only your paths: `git commit --only -m ... --
<paths>`, never `-a`. In a repo the space governs, a commit with no trailer gets a warning (`dsm
git check commit-msg`, which the hook runner calls; a `Dsm-Item:` above the last paragraph is
refused: put the trailers in one block, `git commit --trailer`). `dsm git history ls <id>` lists
the commits that name a record, in the store's repos; `dsm git history show <commit>` the records
one names.

## Links

`dsm document create` and `dsm item create` print the record's ui link; `dsm show <id|path> --url`
prints it alone (`url` in `--json`). Give the person that link, never one built by hand. None
printed: the machine has no `ANFS_DSM_UI_URL` (`dsm config list`); give the path, and say so.

## Reports

A report of what a space did is a document of kind `report` (`anfs/report`): its facts gathered
by `dsm fact list` with no AI, its narrative written by a report skill (`weekly-summary`,
`digest`, `rollup`, `release-notes`), checked by `anfs report check`, run by a routine a space
names in its `agm.routines` (`agm routine list`). Written only when the person asks or a routine
runs it. [references/reports.md](references/reports.md) is the guide: the skills, the routines,
the facts and findings, the checks, reading a report.

## The method

[references/method.md](references/method.md) is how a plan is sized, written and handed over:
the maturity units, a plan's parts, its size.

## Validate

Run `dsm validate` after changing the store, and fix what it flags: the rows not ok (`THING
RULE STATUS DETAIL`, a `fail` or a `warn`; `-a` every row, `--json` each one's `file` and
`line`; exit 1 on a fail, `--strict` a warn too). It holds the store's rules (the format, ids,
references, links, git, documents, the register, the glossaries, the settings) and the work's
(the items', units', catalogs', tags', `blocked_by_ids:`'s and decisions'). A commit of items or
units runs their own rules (`dsm item|unit validate --staged`, core's pre-commit) and is refused
on a fail. A store it reports as not migrated is the person's to move: say so.
When a list or a search seems to miss a record, `dsm index validate` compares the index with
the store's files and schemas (read only); each finding's fix is `dsm index --rebuild`.
