---
name: dsm
description: How to read and write a docs store with dsm - its items (kinds, states, after, needs person), units, documents, the questions asked of the person, the register's notices, the `Dsm-Item:` trailer that gives an item its progress, and `dsm validate`. Use whenever you read or write a space's plans, backlog, findings, decisions or documents, create an item, ask the person a question, answer or post a notice, or put an item on a commit; also when asked where a space's work is written down.
---

# dsm: the records of a docs store

A **docs store** is the git repository a space's `space.yml` names in `stores: {docs:}`: its
units, items and documents, as Markdown with front matter. dsm finds every store through wsm, so
run it in the directory you work in and it reads that space's store (`--store NAME`, `--repo ID`
or `--space ID` address another from anywhere). Add `--json` when a program reads the output.

The rules of the files are dsm's FORMAT.md
(`~/.local/share/anfs/sources/anfs/kernel/packages/dsm/FORMAT.md`): read it before writing an item, a
unit, a decision or a document by hand. `dsm help <topic>` (`stores`, `documents`, `notices`)
explains the ideas; every command has `--help`.

## Before changing anything

1. Find the item for what you are asked to change (`dsm list --unit <unit>`, `dsm show <id>`)
   and read it before changing code; when there is none, say so to the person rather than
   inventing one. Asked to pick work, take it from `dsm list --unblocked`.
2. What the stores above say holds here too: `dsm notice list --in-force` first, then `dsm list
   --up` and `dsm search <words>`. In a space you have not seen, load the orient skill first.

## Reading

- `dsm list [--unit u] [--state s] [--kind k] [--needs person] [--up]`: the items (`ITEM ALIAS KIND
  STATE PROGRESS UNIT TITLE`); `--up` adds the stores above this one (its parent spaces' docs).
- `dsm show <id|alias|unit|path>`: one record, its progress from git, its documents, what it names and
  what names it. An id with another store's prefix is read from that store.
- `dsm list --unblocked`: what can start now (ready, and nothing open in its `after:`). Take work from here,
  not from `--state ready`: a ready item may still be blocked (`dsm show`'s Blocked by, `dsm graph show
  <id>`).
- `dsm unit list`, `dsm feature list <unit>` (a unit's catalog), `dsm doc list`, `dsm decision list`.
- `dsm store list` (`STORE SPACE KIND SOURCE REPOS`), `dsm store show [store]`, `dsm store path
  [store]`: the stores, one store, its directory (a store by its name or a space; none: the current
  directory's). `dsm store cd [store]` changes into it (dsm's shell function).
- `dsm search <words>`: items, units, documents, questions, commit subjects and events in this
  store and every one above it. Search before you conclude something is not written down.

## Items

- **Kinds**: `plan`, `bug`, `idea`, `task`. **States** are the intent: `draft`, `ready`, `done`,
  `dropped`. Progress (`active`, `merged`) is never written: dsm reads it from git.
- A new finding (a bug in a tool, a loose end, a decision made) is a new item, so the next session
  finds it: `dsm create --kind bug|idea|task|plan --unit <unit> "<title>"` (a title of at most 100
  characters). It prints the path and the item's ui link.
- `dsm update <id> state=<state> [--note]` and `dsm update <id> priority|assignee|unit|after|tags=<value>`
  (typed `dsm set`: `dsm set <id> state=done priority=1`, several fields in one commit)
  change an item in one commit of their own. `dsm promote <id>` makes an idea a plan;
  `dsm promote <unit>#<slug>` makes a catalog row an item.
- **Aliases**: every active item has one, a plain word dsm gives it (`falcon`: list's ALIAS,
  show's Alias), unique among the active items and reused once an item closes. It works wherever
  an id does (`dsm show falcon`, `dsm update falcon state=done`, `dsm ask falcon`); an alias no
  active item has names the most recently closed one, its id said. To the person, name an item by
  its alias, the id beside it the first time (`falcon (anfs-w6ker)`), and address an ask `falcon
  Q3`. Links, `after:` and `Dsm-Item:` trailers keep the id. `dsm update <id> alias=<names>` sets
  them (FORMAT.md 2.4).
- An item that must wait for another names it in `after:`; dsm works out what is blocked.
- **What waits on the person** is `needs: person` in the front matter and the step under the
  marker `**Needs the person:**` in the body. When the step is taken, take `needs` off; when the
  work is done, `dsm set <id> state=done`. The only bold markers are `**Needs the person:**`,
  `**Blocked by:**` and `**Decided:**`.
- `dsm verify <id>` is the person's review: never run it.

## Documents

What you write down that is not work is a document, typed in its front matter (FORMAT.md 2.9). A
review or an evaluation done for an item is its attachment: `dsm create --attach
research|review|findings <id> "<what it concluded>"`, then the text under it (its `description`
is the conclusion, one sentence). An ADR, a standard, a guide or a note: `dsm doc create --type
adr|standard|guide|note [--unit u] "<title>"`. An accepted ADR is not edited: a new one
supersedes it.

A long proposal, review or evaluation is written as an item or an attachment, never only in the
conversation: the person reads it in the anfs ui, on a phone too. Report it in one line, its
link, then the numbered decisions or questions the person must answer, not a summary.

## Questions for the person

Ask them beside the item, not as a list in chat: `dsm ask <id> --from q.yml` (or `--question
TEXT --type bool|select|multi|text [--options a,b]`) writes `items/<id>.qa.yml` (FORMAT.md 2.10)
and prints its link; the item's prose refers to them as Q1, Q2. Give the person the link in one
line, run `dsm wait <id>` in the background (it exits 0 once they are answered) and carry on;
then read the answers with `dsm question list <id>` and act on them. A question in `discuss` is the
person's wish to talk it over: take it up in the conversation.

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
gate stops on it. Work on a catalog row with no item carries the row's slug,
`Dsm-Item: <unit>#<slug>`. In the docs store, commit only your paths: `git commit --only -m ...
-- <paths>`, never `-a`. In a repo the space governs, a commit with no trailer gets a warning
(`dsm git check commit-msg`, which the hook runner calls; a `Dsm-Item:` above the last
paragraph is refused: put the trailers in one block, `git commit --trailer`), and `dsm set <id>
state=done` warns when no commit names the item yet. `dsm git history ls <id>` lists the commits that
name an item, in the store's repos; `dsm git history show <commit>` the items one names.

## Links

`dsm create` and `dsm doc create` print the record's ui link; `dsm show <id|path> --url` prints it
alone (`url` in `--json`). Give the person that link, never one built by hand. None printed: the
machine has no `DSM_UI_URL` (`dsm config list`); give the path, and say so.

## Reports

Reports of what was done are rsm's (anfs/rsm): `rsm entry list` lists the space's, `rsm fact list <entry>`
says what one would state, `rsm output list` the ones written. A report is written when the person
asks: do not start one on your own.

## The method

[references/method.md](references/method.md) is how a plan is sized, written and handed over:
the maturity units, a plan's parts, its size.

## Validate

Run `dsm validate` after changing the store, and fix what it flags: the rows not ok (`THING
RULE STATUS DETAIL`, a `fail` or a `warn`; `-a` every row, `--json` each one's `file` and
`line`; exit 1 on a fail, `--strict` a warn too). A commit of items or units runs their own rules
(`dsm validate item|unit --staged`) and is refused on a fail. When it says a unit's list of items is out of date, `dsm unit render`. A store it
reports as not migrated is moved with `dsm migrate` (the person's call: say so).
