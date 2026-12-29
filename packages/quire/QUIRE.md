# Quire 1: items

Quire is anfs's standard set of **document types**: what a document store's records mean, their
fields, the values each may take and their workflow, whichever tool shows them and whichever
document store keeps them. It says what a record means, never where it is or how its bytes are
written: that is the store engine's (dsm, over git and Markdown; FORMAT.md is Quire's encoding
there). Quire 1 covers **items** (FORMAT.md 2.3-2.5); the other families (units, questions,
references' resolving, attachments, reports, releases and the rest) stay their tools' until their
rounds (pasture, anfs-s38n0, section 7).

**The one source** is this package's data, never a copy:

- `item.schema.yml`: the JSON Schema (2020-12, written in YAML) of an item's stored front matter,
  every field with its type, whether it is required, its shape and its description.
- `item.yml`: the standard document type, the values those fields take: its kinds, its workflow
  states each in a category, the defaults, the tag namespaces with a meaning.

Both are read through one command, `quire type show item` (`--json` has the schema whole), never
their files: wim reads Quire for items through it, and its clients (the ui, the SDK's models) read
the item type through wim (core AGENTS.md, "The document layers").

## The item

An item is a unit of work in a document store: a plan, a bug, an idea or a task.

| Field | Required | What it means |
|---|---|---|
| `type` | yes | always `item` |
| `id` | yes | its id: unique in its document store, stable, never reused (below) |
| `title` | yes | what it is, one line of at most 100 characters |
| `kind` | yes | what sort of work it is, one of the type's kinds; it can change, the id cannot |
| `state` | yes | its workflow state, the intent written by hand; each state is in one category |
| `unit_id` | no | the unit it belongs to |
| `blocked_by_ids` | no | the items of its store it is blocked by, done first; their inverse is `blocks` |
| `external_blocked_by` | no | the items of other stores it is blocked by, each `{store_id, record_id}` |
| `needs` | no | `person`: a step only the person can take |
| `created_at`, `closed_at` | `created_at` SHOULD | when it was created, and when it became done or dropped |
| `repo_names` | no | the repositories its commits are expected in |
| `name` | SHOULD, an active item's | the one word it is said by, unique among the active items |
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
item's are `draft` and `ready` (open), `done` (done) and `dropped` (dropped); `active` is git's,
read from the commits, never written. Quire 1 lets any state follow any; the moves between them
are egret's (anfs-ucbxp) and the state graph's (anfs-ntfog).

**A document store's own values** (its kinds, its states, its tags) replace the type's lists, never
the schema: they are lists in `item.yml`, not enums, so a store's workflow needs no second schema.
The store's `quire.yml` is read by the tool that keeps the type (wim), never by the store engine
(egret).

## What is not Quire's

- **Derived, never stored**, by the tool that reads Quire (wim for items): `blocks`, blocked, depth,
  unblocks, progress (active, merged: the commits whose `Dsm-Item:` names the item), backlinks.
- **The store engine's**: `path`, `sections`, `url`, `files`, `links_to`, the id's grammar, where a
  record's file is and how its front matter is written.
- **Not yet**: units and their catalogs (FORMAT.md 2.2, 2.7), epics (crag, anfs-e1zqi: `epic_id`
  comes with it), questions (2.10), references' resolving and attachments; names never reused
  (walnut, anfs-wzp7s).

## Associations: x-quire-association

Every field that holds a reference is declared once, in the schema, by `x-quire-association` on an
ordinary JSON Schema field (seaside, anfs-2ie2u). The `x-` makes it an extension a validator
ignores; the `quire` namespace keeps it apart from other tools' keys. Its keys are Rails' words:

| Key | What it says |
|---|---|
| `class_name` | the target's kind (`item`, `unit`) |
| `inverse_of` | the inverse association's name (never a field: an inverse is derived) |
| `name` | the association's name, only when it is not the field's without `_id` or `_ids` |
| `external` | its values point into other stores, each an `external_ref`, `{store_id, record_id}` |
| `polymorphic` | its target's kind comes with the value, so no `class_name` names it |

The macro is never declared: it comes from the field's shape. An id is `belongs_to`; an array of
ids has many by ids; their inverses are has many, and has many by who lists me. Quire 1 declares:

- `unit_id`: `{class_name: unit, inverse_of: items}`
- `blocked_by_ids`: `{class_name: item, name: blocked_by, inverse_of: blocks}`
- `external_blocked_by`: `{class_name: item, external: true}` (an entry of another store still
  sits in `blocked_by_ids` as `<store id>:<id>` until seaside's Step A splits them out)
- `refs`: `{external: true, polymorphic: true}`: any record of any store, its entries FORMAT.md
  2.11's three forms

The values are Quire's; resolving them is the tools'. A model reads an external value as a GlobalID,
`gid://<store_id>/<Kind>/<record_id>`; the store engine never learns a target's kind.
