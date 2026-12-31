# Quire 2: items and reports

Quire is anfs's standard set of **document types**: what a document store's records mean, their
fields, the values each may take and their workflow, whichever tool shows them and whichever
document store keeps them. It says what a record means, never where it is or how its bytes are
written: that is the store engine's (dsm, over git and Markdown; FORMAT.md is Quire's encoding
there). Quire 1 covered **items** (FORMAT.md 2.3-2.5); Quire 2 adds **reports** (rsm's, below).
The other families (units, questions, references' resolving, attachments, releases and the rest)
stay their tools' until their rounds (pasture, anfs-s38n0, section 7; scholar, anfs-9w5zq, Q12:
releases next).

**The one source** is this package's data, never a copy, a pair of files a type:

- `<type>.schema.yml`: the JSON Schema (2020-12, written in YAML) of a record's stored front
  matter, every field with its type, whether it is required, its shape and its description.
- `<type>.yml`: the standard document type, the values those fields take: its kinds, its
  workflow states each in a category, the defaults, the tag namespaces with a meaning.

Both are read through one command, `quire show <type>` (`--json` has the schema whole), never
their files: the tool that keeps a type reads Quire through it (wim for items, rsm for reports),
and its clients (the ui, the SDK's models) read the type through that tool (core AGENTS.md, "The
document layers").

## Records in git

Every record a Quire document type keeps in git is `<type's plural>/<id>-<slug>.md`: the type's
directory (`items/`, `reports/`), the id the store engine gave it, then a slug for people browsing
the repository. The id is the record's key and holds no meaning; the slug is never read: tools go
by the front matter's `id`, and a file renamed keeps its record.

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

A key Quire does not declare is kept and warned of, never read (`additionalProperties: true`). The
body, Markdown, is the item's spec; its `## Log` its log (FORMAT.md 2.5).

**The id**: Quire says only that an id is unique in its document store, stable and never reused.
Its grammar (`<prefix>-<hash>`) is the store engine's, given out by its commands, never copied
(padlock Q3).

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

No item kind of a store's own (padlock Q13), and no field: a field and its association
(`x-quire-association`) are the schema's alone.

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
A field Quire's schema does not have is refused, naming it (no field of the store's own), as a
rule or a key not above. The tool that keeps the type applies them on every write (`wim create`
and `wim update` refuse what breaks one, exit 1, naming the field) and `wim validate` lists each
item that breaks one (`validates`, a fail); the SDK's models (`Anfs::Model`) read them from the
store's item type and declare the same validations, their errors on the field. What can start is an item in the store's last
open state, with nothing open in its way. A key that is wrong is not applied (Quire's own stand)
and `wim validate`'s `quire` rows say why; a tag none of a declared `tags:` matches is a warning.
The store engine's view read (dsmd's) keeps Quire's state names until rocket (anfs-fk6i1).

## The report

A report is what a space did in a window, accounted from its records and its repos: written once
by rsm from a **report definition** (a source's `report-definitions/<name>/report.md`) for an
entry of its space's `rsm.reports`, a snapshot (FORMAT.md 2.9.1's class): no kinds, no workflow.
The keys follow the naming standard (acorn, anfs-gzh5w; cowboy, anfs-stvz8): no nested map of
our own.

| Field | Required | What it means |
|---|---|---|
| `type` | yes | always `report` |
| `id` | yes | its id, given by the store engine when it is written; no meaning in it |
| `title` | yes | its report definition's title |
| `description` | no | one sentence of its counts |
| `created_at`, `generated` | no | when it was written; who wrote it and when (OKF's) |
| `item_ids` | no | the items done and dropped in its window; their inverse is `reports` |
| `report_definition` | no | the definition it ran, `<source>/<name>` (a plain value) |
| `entry` | no | the entry of its space's `rsm.reports` it ran for (a plain value) |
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

rsm writes every key; only `type`, `id` and `title` are required, so a report written by hand
holds what it has. A finding's `check` is one of the reconcile's (`claim`, `untrailered`,
`unknown-item`, `undocumented`, `silent`, `narrative`) and its `severity` `blocking` or `minor`:
enums of the schema, since a store cannot add a check.

**Its name** is derived for display, never stored and never its key: the definition's title and
the date of `generated.at` ("Release notes, 2026-12-29"); its file's slug is the name's
(`reports/<id>-release-notes-2026-12-29.md`).

**Derived, never stored** (rsm's): its name; an item's `reports` (the reports whose `item_ids`
name it). A report with recipients, and anything about people, waits with hrm (scholar Q2).

**Associations**: `item_ids` `{class_name: item, inverse_of: reports}`; `done_item_ids`,
`dropped_item_ids` and `added_item_ids` `{class_name: item}`; `child_report_ids` `{class_name:
report, external: true}`. `report_definition`, `entry`, `space_id`, `store_id` and `audience`
name no record of a store: plain values.

## What is not Quire's

- **Derived, never stored**, by the tool that reads Quire (wim for items, rsm for reports):
  `blocks`, blocked, depth, unblocks, progress (active, merged: the commits whose `Dsm-Item:` names
  the item), backlinks; a report's name, an item's reports.
- **The store engine's**: `path`, `sections`, `url`, `files`, `links_to`, the id's grammar, where a
  record's file is and how its front matter is written.
- **Not yet**: units and their catalogs (FORMAT.md 2.2, 2.7), questions (2.10), references'
  resolving and attachments.

## Associations: x-quire-association

Every field that holds a reference is declared once, in the schema, by `x-quire-association` on an
ordinary JSON Schema field (seaside, anfs-2ie2u). The `x-` makes it an extension a validator
ignores; the `quire` namespace keeps it apart from other tools' keys. Its keys are Rails' words:

| Key | What it says |
|---|---|
| `class_name` | the target's document type (`item`, `unit`) |
| `inverse_of` | the inverse association's name (never a field: an inverse is derived) |
| `name` | the association's name, only when it is not the field's without `_id` or `_ids` |
| `external` | its values point into other stores, each an `external_ref`, `{store_id, record_id}` |
| `polymorphic` | its target's type comes with the value, so no `class_name` names it |
| `kind` | the target is of this kind of its type (STI's role: `epic_id`'s `epic`), checked on write |
| `same_kind` | the target is of the record's own kind (a self-reference, `parent_id`); a chain back to the record is refused |

Beside it, `x-quire-kinds: [<kind>...]` on a field: the kinds that have it (none: every kind);
and `x-quire-inherit: <field>`: a record with no value of its own has the value of the record that
`<field>` names, up the chain (`epic_id`'s `parent_id`: a subtask is in its parent's epic; crag
Q2), derived by the tool, never written, and present to a store's `validates`.

## Capabilities

A type's `<type>.yml` declares its kinds' behaviours as **capabilities** (crag Q10), so a tool
binds to the capability, never to a kind's name:

```yaml
capabilities:
  rollup:
    kinds: [epic]
    under: [epic_id, parent_id]
```

- `rollup`: a record of these kinds is done when every record under it is done or dropped (none
  under it: not done), its progress `n/m` counted over them, both derived and never written
  (crag Q5: the person sets its intent, an open state or dropped; a done set by hand is refused).
  A record is under the first record its `under:` fields name, in that order (an inherited value
  included), and so on up; a record of a rollup kind counts none of its own (its records count).

`quire show <type> --json` gives them as `capabilities`.

The macro is never declared: it comes from the field's shape. An id is `belongs_to`; an array of
ids has many by ids; their inverses are has many, and has many by who lists me. The item declares:

- `unit_id`: `{class_name: unit, inverse_of: items}`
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
