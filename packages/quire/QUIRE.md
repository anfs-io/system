# Quire 3: two document types, item and document

Quire is anfs's standard set of **document types**: what a document store's records mean, their
fields, the values each may take and their workflow, whichever tool shows them and whichever
document store keeps them. It says what a record means, never where it is or how its bytes are
written: that is the store engine's (dsm, over git and Markdown; FORMAT.md is Quire's encoding
there). There are two types (crag, anfs-e1zqi, Q14), and every sort of record is a **kind** of one:

- **item** (`type: item`): the work, with the workflow (states in categories, blocking, the
  queue, done): its kinds task, bug, plan, idea and epic.
- **document** (`type: document`): everything else, with no workflow: its kinds unit (the word
  decided is component: anfs-ootps, its rename deferred), the unit's parts feature and decision,
  report, release, context, glossary, adr, standard, guide, note, research, review, findings,
  roadmap, deliverable, log and transcript. A kind may have a **lifecycle**, a field and its values (an ADR
  proposed to accepted, a unit idea to dropped).

`type:` is the document type, as OKF names it; `kind:` the sort of record inside it (STI's role,
Q13). A new sort of record is an item kind when it moves through the workflow, a document kind when
it does not; either costs a line of `<type>.yml` and its fields in the schema, never code: the
tools read (type, kind) by reflection, through core's library (`lib/anfs/quire.sh`) and its SDK
twin (`Anfs::Model`). A report is the document type's kind report (`type: document, kind:
report`: treasure, anfs-ax51s; a store's written before were moved once by rsm's migrate, retired with rsm, beret); the
documents' other records move onto the document type with their tools (okra, garden, daybreak;
units with wim: `wim migrate`).

**The one source** is this package's data, never a copy, a pair of files a type:

- `<type>.schema.yml`: the JSON Schema (2020-12, written in YAML) of a record's stored front
  matter, every field with its type, whether it is required, its shape, its description and the
  kinds that have it (`x-quire-kinds`).
- `<type>.yml`: the standard document type, the values those fields take: its kinds, its
  workflow states each in a category (an item's), its kinds' lifecycles (a document's), the
  defaults, the tag namespaces with a meaning, its kinds' capabilities.

Both are read through one command, `quire show [<type>] [--kind <kind>]` (`--json` has the schema
whole; `--kind` one kind's view: its fields, its required ones, its lifecycle and the capabilities
naming it), and `quire list` names the types, never their files: the tool that keeps a type reads
Quire through core's library, and its clients (the ui, the SDK's models) read the type through
that tool (`wim type show`; core AGENTS.md, "The document layers").

## Records in git

Every record has an id of the store engine's (thistle, anfs-mdzl4): an item, a unit, a generated
record, a standalone document and a part alike. Every record is `records/<id>-<slug>.md` in its
store (format 4, FORMAT.md 1): the id the store engine gave it, then a slug for people browsing
the repository; its type and kind are its front matter's, never its directory's (the kinds
register's `quire:` says which tool keeps one). A part is in its record's file (its id beside its
label, D<n>). The id is the record's key and holds
no meaning; the slug is never read: tools go by the front matter's `id`, and a file renamed keeps
its record.

## The item

An item is a unit of work in a document store: a plan, a bug, an idea, a task or an **epic**, an
outcome that crosses units (crag, anfs-e1zqi, Q1: an item kind, since it moves through the
workflow). An epic has no unit of its own; the items in it name it in `epic_id`, the narrowest
(a child epic, when it has them), and a child epic names its epic in `parent_id` (Q2: `parent_id`
for the same kind, `<kind>_id` for another). A subtask with no `epic_id` is in its parent's epic
(`x-quire-inherit`). An epic is done when the items under it are, its progress theirs: the
`rollup` capability (below), derived, never written.

| Field | Required | What it means |
|---|---|---|
| `type` | yes | always `item` |
| `id` | yes | its id: unique in its document store, stable, never reused (below) |
| `title` | yes | what it is, one line of at most 100 characters |
| `kind` | yes | what sort of work it is, one of the type's kinds; it can change, the id cannot |
| `state` | yes | its workflow state, the intent written by hand; each state is in one category |
| `unit_id` | no | the unit it belongs to |
| `epic_id` | no | the epic it is in, an item of kind `epic`; on a plan, bug, idea or task only (`x-quire-kinds`) |
| `parent_id` | no | the item of its own kind it is part of (a child epic's epic); never a cycle |
| `blocked_by_ids` | no | the items of its store it is blocked by, done first; their inverse is `blocks` |
| `external_blocked_by` | no | the items of other stores it is blocked by, each `{store_id, record_id}` |
| `needs` | no | `person`: a step only the person can take |
| `created_at`, `closed_at` | `created_at` SHOULD | when it was created, and when it became done or dropped |
| `repo_names` | no | the repositories its commits are expected in |
| `name` | SHOULD, an active item's | the word it is said by (two or three joined by `-` once the words are spent), one item's for ever, never reused |
| `objective` | no | its objective, one sentence |
| `priority` | no | how soon, 0 the highest to 4 |
| `refs` | no | the records it names, of any kind, in this store or another |
| `generated`, `verified` | no | who wrote it and when; the person's reviews (OKF's) |
| `tags` | no | free words; the namespaces with a meaning are the type's |
| `status` | no | how settled the document is (OKF's), never its workflow state |

Every key is declared (spigot Q13, 43zj1tmiuo; `additionalProperties: false`): a field of the
schema, or one of the store's own in its `quire.yml` (`fields:`, below); a key neither declares is
an error of `wim validate` and `dsm validate`, naming it. OKF's extension keys, `x-<name>`
(`patternProperties: {"^x-": {}}`), are the exception: kept by every writer (dsm's and wim's
write in place), never checked, never read for a meaning; the store's index keeps them apart
(`x_keys`). The same holds for a document. The
body, Markdown, is the item's spec; its `## Log` its log (FORMAT.md 2.5).

**The id**: an id is opaque (random, no meaning), unique across the stores, stable and never
reused, and it is the only thing a reference stores (`epic_id`, `blocked_by_ids`, `parent_id`,
`Decided:`, a link, a `Dsm-Item:` trailer). Its grammar is the store engine's (ten of `0-9a-z`;
one given before, `<prefix>-<hash>`, stays valid and is never read for its store), given out by its
commands as `id_pattern`, never copied (padlock Q3): the schemas' one `$defs/id` names it
(`x-quire-pattern: id_pattern`), and every id field of both schemas is that definition.

**The name**: what a person calls a record, unique in its store across types (an item's, a unit's,
a document's); it may change, the id never. An **address** finds a record by its name from
anywhere: `<org>/<space>[/<child>...]/<type>/<name>`, the type Quire's (`item` or `document`, never
the kind), as `anfs/technical/item/trinket`. Every command that takes an id takes an address, and
the ui's URL is one; nothing stores an address.

**The workflow**: a document type's workflow states, each in one of Quire's four **categories**,
`open`, `active`, `done` and `dropped`. A tool binds to a state's category, never its name. The
item's are `draft` and `ready` (open), `done` (done) and `dropped` (dropped); a store's own may
be `active` too (work started), and git says an item is active whatever its state (its commits).
Quire 1 lets any state follow any; a store's `quire.yml` may list the moves (below); the state
graph in the schema is leapfrog's (anfs-ntfog).

**A document store's own values** (its states, their order, its moves, its tags, the words its
names are given from) replace the type's lists, never the schema: they are lists in `item.yml`, not
enums, so a store's workflow needs no second schema. They are in its `quire.yml`, at the store's
root, read by the tool that keeps the type (wim), never by the store engine (egret, anfs-ucbxp):

```yaml
item:                          # one key per document type it overrides
  states:                      # in their order; each in one of the four categories
    - {name: idea, category: open}
    - {name: triage, category: open}     # the last open state: what can start
    - {name: doing, category: active}
    - {name: shipped, category: done}
    - {name: dropped, category: dropped}
  default_state: idea          # a new item's (default: Quire's, else the first)
  moves:                       # the states each may move to; none: any move
    idea: [triage, dropped]
    triage: [doing, idea, dropped]
  tags:                        # its vocabulary; none: open (a tag of any word)
    - {tag: area/<x>, on: an item, means: its area}
words: words.txt               # the words names are given from, one a line (default: core's)
```

No item kind of a store's own (padlock Q13). **A store's own fields** (spigot Q13) are declared
under its type's `fields:`, each a value's JSON Schema, and join the schema's properties for that
store (`<tool> type show --json`'s `schema`, `store_fields` naming them), so the closed type takes
them; the store's index gives each a column:

```yaml
item:
  fields:
    customer:                  # snake_case, never a field Quire has
      type: string             # string, integer, number, boolean, or array (items: {type: ...})
      description: The customer it is for.
    effort: {type: integer, minimum: 1, maximum: 13, x-quire-kinds: [plan, task]}
```

Its keys are JSON Schema's for a value (`type`, `description`, `enum`, `items`, `pattern`,
`minimum`, `maximum`, `minLength`, `maxLength`, `format`) and `x-quire-kinds`: a store's field
holds a value, never a reference (`x-quire-association` is Quire's alone). A key that breaks
these is not applied, and `wim validate`'s `quire` rows say why.

**A store's model** (crag Q15): Quire's schema is the store's `db/schema.rb`, its `quire.yml` the
model's declarations over it, in Rails' words. Its `validates:` requires more of an item than the
schema does, a field at a time, the rules ActiveModel's validators:

```yaml
item:
  validates:
    epic_id: {presence: true, if: open}           # an open item names its epic
    priority: {inclusion: [0, 1, 2], unless: done}
    title: {format: "^[A-Z]", length: {maximum: 72}}
```

- `presence: true`: the field has a value (not empty, not an empty list).
- `inclusion: [<value>...]`: its value (each of a list's) is one of these.
- `format: <regex>`: its value matches (a list's each).
- `length: {maximum: <n>, minimum: <n>}`: its characters (a list's entries).
- `if: <category>` or `unless: <category>`: only while the item's state is (is not) of that
  category (`open`, `active`, `done`, `dropped`); none, always.

A field is validated only on the kinds that have it (`x-quire-kinds`: an epic has no `epic_id`).
A field neither Quire's schema nor the store's `fields:` has is refused, naming it, as a rule or
a key not above. The tool that keeps the type applies them on every write (`wim create`
and `wim update` refuse what breaks one, exit 1, naming the field) and `wim validate` lists each
item that breaks one (`validates`, a fail); the SDK's models (`Anfs::Model`) read them from the
store's item type and declare the same validations, their errors on the field. What can start is an item in the store's last
open state, with nothing open in its way. A key that is wrong is not applied (Quire's own stand)
and `wim validate`'s `quire` rows say why; a tag none of a declared `tags:` matches is a warning.
The store engine's view read (dsmd's) keeps Quire's state names until rocket (anfs-fk6i1).

## The report

A report is what a space did in a window, accounted from its records and its repos: a document of
kind report (`type: document, kind: report`), written once through dsm (the kind's `generated`
capability: `dsm fact list`'s draft, a report skill's narrative, `dsm document create --kind report`)
for a **report definition** (a report skill, `<source>/<name>`) and its entry (the routine it
continues), a snapshot (FORMAT.md 2.9.1's class): no lifecycle. The keys
follow the naming standard (acorn, anfs-gzh5w; cowboy, anfs-stvz8): no nested map of our own.
Beside every document's fields (its `id`, given by the store engine when it is written, no meaning
in it; its `title`, its report definition's; `description`, one sentence of its counts;
`created_at` and `generated`, when it was written and by whom), its own:

| Field | Required | What it means |
|---|---|---|
| `type`, `kind` | yes | always `document` and `report` |
| `item_ids` | no | the items done and dropped in its window; their inverse is an item's documents |
| `report_definition` | no | the definition it ran, `<source>/<name>` (a plain value) |
| `entry` | no | the entry it ran for: the routine whose reports it continues (a plain value) |
| `space_id`, `store_id` | no | the space it is about; the store it is written in (the store's id) |
| `audience` | no | the role its narrative is written for |
| `window_from_at`, `window_from_commits` | no | its window's start, each repository's commit there |
| `window_to_at`, `window_to_commits` | no | its window's end, each repository's commit there |
| `done_item_ids`, `dropped_item_ids`, `added_item_ids` | no | the items done, dropped and added in its window |
| `decisions_count` | no | the decisions recorded in its window |
| `claims_count`, `backed_count` | no | the claims, and those a commit backs |
| `commits_count`, `trailered_count` | no | the commits, and those with a `Dsm-Item:` trailer |
| `blocking_count`, `minor_count` | no | its findings by weight |
| `findings` | no | each finding: its check, weight, subject, what it found and its one fix |
| `missed_findings`, `misses_count` | no | the last report's findings it did not list, found again |
| `claim_accuracy`, `docs_accuracy`, `coverage` | no | its scores, 0 to 1 (null: nothing to count) |
| `docs_checked` | no | the documents its checks read |
| `child_report_ids` | no | a rollup's: the reports of its child spaces it read, each `{store_id, record_id}` |

Its report skill writes every key (`dsm fact list`'s draft), each checked before it is written; only `type` and
`kind` are required, so a report written by hand holds what it has. A finding's `check` is one of
the reconcile's (`claim`, `untrailered`, `unknown-item`, `undocumented`, `silent`, `narrative`) and
its `severity` `blocking` or `minor`: enums of the schema, since a store cannot add a check.

**Its name** is derived for display, never stored and never its key: the definition's title and
the date of `generated.at` ("Release notes, 2026-12-29"); its file's slug is the name's
(`records/<id>-release-notes-2026-12-29.md`).

**Derived, never stored** (dsm's): its name; an item's reports (the reports whose `item_ids`
name it). A report with recipients, and anything about people, waits with hrm (scholar Q2).

**Associations**: `item_ids` `{class_name: item, inverse_of: documents}`; `done_item_ids`,
`dropped_item_ids` and `added_item_ids` `{class_name: item}`; `child_report_ids` `{class_name:
document, kind: report, external: true}`. `report_definition`, `entry`, `space_id`, `store_id`
and `audience` name no record of a store: plain values.

## What is not Quire's

- **Derived, never stored**, by the tool that reads Quire (wim for items, dsm for reports):
  `blocks`, blocked, depth, unblocks, progress (active, merged: the commits whose `Dsm-Item:` names
  the item), backlinks; a report's name, an item's reports.
- **The store engine's**: `path`, `sections`, `url`, `files`, `links_to`, the id's grammar, where a
  record's file is and how its front matter is written.
- **Not yet**: questions (2.10), notices (2.12), references' resolving.

## The document

A document is a record that is not work (crag Q14): its kind one of `document.yml`'s, its fields
those of `document.schema.yml` its kind has (`x-quire-kinds`), its lifecycle (when its kind has one)
`lifecycles.<kind>`'s field and values. Every document has `type` and `kind`; what each kind keeps:

| Kind | Its own fields | Lifecycle | Capabilities |
|---|---|---|---|
| `unit` | `objective`, `state` | `state`: idea, active, paused, dropped | `index` (its items, by `unit_id`) |
| `feature` | `slug`, `item_id`, `priority`, `area`, `what`, `ref`, `deferred`, `done`, `unit_id` | | `part` of a unit |
| `decision` | `date`, `by`, `supersedes`, `ref`, `unit_id` | `status`: accepted, superseded | `part` of a unit |
| `report` | the report's (below) | | `generated` by dsm |
| `release` | `release`, `version`, `tag`, `resource`, `window`, `parts`, `gate`, `artifacts`, `steps`, `frozen` (all but `resource` and `artifacts` required) | | `generated` by vrm |
| `context` | `space`, `space_id`, `store`, `definition`, `window`, `digest`, `summary`, `facts` | | `generated` by dsm |
| `adr` | `decision_makers`, `superseded_ids`, `superseded_by` | `status`: proposed, accepted, rejected, deprecated, superseded | `frozen` when accepted |
| `standard` | `decision_ids`, `superseded_ids`, `superseded_by` | `status`: draft, stable, deprecated | |
| `guide` | `decision_ids` | `status`: draft, stable, deprecated | |
| `note`, `roadmap`, `deliverable` | | `status`: draft, stable, deprecated | |
| `research`, `review`, `findings` | | | `attached` |
| `glossary` | | | |
| `log`, `transcript` | | | `raw` |

Every kind but a unit may have `unit_id` (a standard's owner); every kind `id`, `title`,
`description`, `created_at` (required on the dated kinds: adr, research, review, findings, release,
context), `item_ids`, `generated`, `verified`, `tags` and `refs`. The keys a
generated kind's tool writes are as it writes them today (a context's `space` and `store`); a
key changes only by a migration.

## Associations: x-quire-association

Every field that holds a reference is declared once, in the schema, by `x-quire-association` on an
ordinary JSON Schema field (seaside, anfs-2ie2u). The `x-` makes it an extension a validator
ignores; the `quire` namespace keeps it apart from other tools' keys. Its keys are Rails' words:

| Key | What it says |
|---|---|
| `class_name` | the target's document type (`item`, `document`) |
| `inverse_of` | the inverse association's name (never a field: an inverse is derived) |
| `name` | the association's name, only when it is not the field's without `_id` or `_ids` |
| `external` | its values point into other stores, each an `external_ref`, `{store_id, record_id}` |
| `polymorphic` | its target's type comes with the value, so no `class_name` names it |
| `kind` | the target is of this kind of its type (STI's role: `epic_id`'s `epic`), checked on write |
| `same_kind` | the target is of the record's own kind (a self-reference, `parent_id`); a chain back to the record is refused |

Beside it, `x-quire-kinds: [<kind>...]` on a field: the kinds that have it (none: every kind), the
kinds of its own type;
and `x-quire-inherit: <field>`: a record with no value of its own has the value of the record that
`<field>` names, up the chain (`epic_id`'s `parent_id`: a subtask is in its parent's epic; crag
Q2), derived by the tool, never written, and present to a store's `validates`.

## Capabilities

A type's `<type>.yml` declares its kinds' behaviours as **capabilities** (crag Q10), so a tool
binds to the capability, never to a kind's name; each names the kinds that have it:

```yaml
capabilities:
  rollup:
    kinds: [epic]
    under: [epic_id, parent_id]
```

The item's:

- `workflow`: its states, each in a category, blocking (`blocked_by_ids`), the queue (what can
  start), waiting on the person (`needs`) and progress from git.
- `log`: its `## Log`, newest first (FORMAT.md 2.5), a line added by the tool (`wim log create`).
- `sections`: a record whose kind is changed to one of these is given that kind's sections it
  lacks (a heading and a placeholder each, before its log): a plan's Spec, Plan and Tasks.
- `rollup`: a record of these kinds is done when every record under it is done or dropped (none
  under it: not done), its progress `n/m` counted over them, both derived and never written
  (crag Q5: the person sets its intent, an open state or dropped; a done set by hand is refused).
  A record is under the first record its `under:` fields name, in that order (an inherited value
  included), and so on up; a record of a rollup kind counts none of its own (its records count).

The document's:

- `generated` (`by:` each kind's tool): written by its tool alone (report: dsm, release: vrm,
  context: dsm); the generic verbs refuse to change one, naming the tool (yardstick Q1).
- `attached`: a snapshot of the work it serves, an item's or a unit's attachment (FORMAT.md 2.9.1).
- `frozen` (`when:` its lifecycle's values): its body is not edited once there (an accepted ADR).
- `index` (`type:`, `by:`): the records of that type naming it in that field (a unit's items, by
  `unit_id`), listed in its body by the tool that keeps it and counted (`items_count`,
  `open_count`, `done_count`, derived).
- `part` (`of:`): a part of a record of that kind (a unit's feature, a row of its catalog; its
  decision, its `D<n>`), its id `<that record's id>#<its own>`, written through that record.
- `raw`: kept as it was written (an item's log file, a transcript): no front matter asked, never
  checked, listed only when asked for (`dsm document list --all`).

`quire show <type> --json` gives them as `capabilities`.

## x-quire-writer

`x-quire-writer: person` on a field: the person's alone to write (OKF's `verified`, the person's
reviews); a tool refuses an agent's write of it (77), as `wim update <id> verified=...` does.

The macro is never declared: it comes from the field's shape. An id is `belongs_to`; an array of
ids has many by ids; their inverses are has many, and has many by who lists me. The item declares:

- `unit_id`: `{class_name: document, kind: unit, inverse_of: items}`
- `epic_id`: `{class_name: item, kind: epic, inverse_of: items}`, `x-quire-kinds: [plan, bug, idea,
  task]`: an epic's `items`
- `parent_id`: `{class_name: item, same_kind: true, name: parent, inverse_of: children}`
- `blocked_by_ids`: `{class_name: item, name: blocked_by, inverse_of: blocks}`
- `external_blocked_by`: `{class_name: item, external: true}` (an entry of another store still
  sits in `blocked_by_ids` as `<store id>:<id>` until seaside's Step A splits them out)
- `refs`: `{external: true, polymorphic: true}`: any record of any store, its entries FORMAT.md
  2.11's three forms

The values are Quire's; resolving them is the tools'. A model reads an external value as a GlobalID,
`gid://<store_id>/<Kind>/<record_id>`; the store engine never learns a target's kind.
