---
name: dsm
description: How to read and write a document store with dsm - finding its stores, reading any record in it, its documents and attachments, the questions asked of the person, the register's notices, the `Dsm-Item:` trailer on commits, its links and `dsm validate`; and its reports (the facts, the report skills and their routines: references/reports.md). Its items and units are wim's (the wim skill). Use whenever you read or write a space's findings, decisions or documents, search a store, ask the person a question, answer or post a notice, or put an item on a commit; also when asked where a space's work is written down, what a space did over a time, whether its records match its repositories, or which reports a space runs.
---

# dsm: the records of a document store

A **document store** is the git repository a space's `space.yml` names in `stores: {docs:}`: its
records (the units and items, wim's; the questions and notices, dsm's) and documents, as Markdown
with front matter. dsm keeps the store and every record's files; a tool that declares a record
type kept by dsm (wim: items and units) owns its fields and commands. dsm finds every store
through wsm, so run it in the directory you work in and it reads that space's store (`--store
<store>`, any of its names: its id, its wsm repository id, its label; or `--space ID` address
another from anywhere). Add `--json` when a program
reads the output. For the work (items, units, their progress), load the `wim` skill.

The rules of the files are dsm's FORMAT.md
(`~/.local/share/anfs/sources/anfs/kernel/packages/dsm/FORMAT.md`): read it before writing a
record, a decision or a document by hand. `dsm help <topic>` (`stores`, `documents`, `notices`)
explains the ideas; every command has `--help`.

## Before changing anything

1. Find the item for what you are asked to change (`wim list --unit <unit>`, `wim show <id>`:
   the `wim` skill) and read it before changing code; when there is none, say so to the person
   rather than inventing one.
2. What the stores above say holds here too: `dsm notice list --in-force` first, then `wim list
   --up` and `dsm search <words>`. In a space you have not seen, load the orient skill first.

## Reading

- `dsm show <id|name|path>`: any record or document, its commits, its documents, what it names
  and what names it (an item's progress and what blocks it: `wim show`). An id with another
  store's prefix is read from that store; `--up` looks in the stores above too.
- `dsm list [--kind k]`: the store's records of every type (`--up` adds the stores above).
- `dsm doc list`, `dsm decision list` (the ADRs; the units' decisions are `wim list --kind decision`).
- `dsm store list` (`STORE SPACE KIND SOURCE REPOS`), `dsm store show [store]`, `dsm store path
  [store]`: the stores, one store, its directory (a store by its name or a space; none: the current
  directory's). `dsm store cd [store]` changes into it (dsm's shell function).
- `dsm search <words>`: every record (items and units too), documents, questions, commit subjects
  and events in this store and every one above it. Search before you conclude something is not
  written down.

## Items and units

Items (kinds, states, `blocked_by_ids:`, `needs: person`, names), units, their catalogs and
decisions, an item's log and the person's review of it are wim's: the `wim` skill. `dsm show`, `dsm list`, `dsm search` and `dsm
ask` read and ask about them as any record.

## Documents

What you write down that is not work is a document (`type: document` and its `kind:` in its
front matter: `dsm schema show anfs/document`; FORMAT.md 2.9). A
review or an evaluation done for an item is its attachment: `dsm doc create --attach
research|review|findings <id> "<what it concluded>"`, then the text under it (its `description`
is the conclusion, one sentence). An ADR, a standard, a guide or a note: `dsm doc create --kind
adr|standard|guide|note [--unit u] "<title>"`. An accepted ADR is not edited: a new one
supersedes it.

A long proposal, review or evaluation is written as an item or an attachment, never only in the
conversation: the person reads it in the anfs ui, on a phone too. Report it in one line, its
link, then the numbered decisions or questions the person must answer, not a summary.

## Schemas

What a store's records are is its schemas: catalog resources (`schemas/<name>/schema.yml` and
`schema.json` in a source, addressed `<org>/<name>`), the core (`anfs/record`, `anfs/item`,
`anfs/document`) and those its `store.yml` `schemas:` names (FORMAT.md 2.6.1). `dsm schema list
[--store s]`, `dsm schema show <address> [--kind k]` read them; a record of a kind none of the
store's schemas has is refused on write, naming `dsm schema add <store> <address>` (the person's
call: it changes the store; `remove` is refused while records of its kinds remain).

A schema is the migration (`db/schema.rb`): it fixes a kind's fields and tables. A store changes
only the model's declarations over it (`validates:`, states, moves, tags, defaults: crag Q15, beret
Q13), never its fields; a new field is a new schema that depends on the old (`dsm schema create
<name> --source <org>/<label> --on <address>`).

## Questions for the person

Ask them beside the record (an item, most often), not as a list in chat: `dsm ask <id> --from q.yml`
(or `--question TEXT --type bool|select|multi|text [--options a,b]`) writes `<id>.qa.yml` beside it
(`items/<id>.qa.yml`: FORMAT.md 2.10) and prints its link; the item's prose refers to them as Q1,
Q2. Give the person the link in one line, run `dsm wait <id>` in the background (it exits 0 once
they are answered) and carry on; then read the answers with `dsm question list <id>` and act on
them. A question in `discuss` is the person's wish to talk it over: take it up in the conversation.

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

Every commit for an item, in any repository of the space, carries the trailer `Dsm-Item: <id>`: that
is how its progress is known (wim reads it). A commit that serves two items carries two lines, one
`Dsm-Item:` per item: naming the second only in the message leaves it unbacked, and the release's
gate stops on it. Work on a catalog row with no item carries the row's slug, `Dsm-Item:
<unit>#<slug>`. In the document store, commit only your paths: `git commit --only -m ... -- <paths>`,
never `-a`. In a repo the space governs, a commit with no trailer gets a warning (`dsm git check
commit-msg`, which the hook runner calls; a `Dsm-Item:` above the last paragraph is refused: put the
trailers in one block, `git commit --trailer`), and `wim set <id> state=done` warns when no commit
names the item yet. `dsm git history ls <id>` lists the commits that name a record, in the store's
repos; `dsm git history show <commit>` the records one names.

## Links

`dsm doc create` and `wim create` print the record's ui link; `dsm show <id|path> --url` prints it
alone (`url` in `--json`). Give the person that link, never one built by hand. None printed: the
machine has no `ANFS_DSM_UI_URL` (`dsm config list`); give the path, and say so.

## Reports

A report of what a space did is a document of kind `report` (`anfs/report`): its facts gathered
by `dsm fact list` with no AI, its narrative written by a report skill (`weekly-summary`,
`digest`, `rollup`, `release-notes`), checked by `anfs report check`, run by a routine a space
names in its `agm.routines` (`agm routine list`). Written only when the person asks or a routine
runs it. [references/reports.md](references/reports.md) is the guide: the skills, the routines,
the facts and findings, the checks, reading a report.

## Validate

Run `dsm validate` after changing the store, and fix what it flags: the rows not ok (`THING
RULE STATUS DETAIL`, a `fail` or a `warn`; `-a` every row, `--json` each one's `file` and
`line`; exit 1 on a fail, `--strict` a warn too). It holds the store's rules (the format, ids,
references, links, git, documents, the register, the glossaries, the settings); the items' and
units' own are `wim validate`'s: run both. A store it reports as not migrated is the person's to
move: say so.
