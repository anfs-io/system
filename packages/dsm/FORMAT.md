---
type: document
kind: note
title: Format 5
format: "5"
---

# Format 5

The one source of the rules for a document store that dsm reads (its *source*): its units, items,
documents, questions, notices and the progress derived from git. Version 2, decided 2026-12-15
(anfs-io/docs `notes/doc-structure-review.md`, recommendation 0 and section 6); 2.1, documents
(2.9), decided 2026-12-18 (anfs-io/docs `items/anfs-v19zc-*`); 2.2, references across stores
(2.11), 2026-12-19 (anfs-ivt4w); 2.3, the register's notices (2.12), 2026-12-19 (anfs-zil8n); 2.4,
what `after` derives (7.1: blocked, the ready queue, the graph) and `after` across stores,
2026-12-19 (anfs-rbv2c); 2.5, the store's own files (`.anfs/store.yml`, the trailer `Dsm-Item:`
and the commits' map, `stores.also`, a register-only store), 2026-12-20 (anfs-hgiui, anfs-4ysxi);
2.6, every active item an alias, a word it is said by (2.4), 2026-12-24 (anfs-w6ker); 3, one
naming standard for front matter and dsm's index (Rails' conventions, OKF's fields kept as OKF
names them: the docs store's `standards/naming.md`), every field renamed by it and an item's one
name, 2026-12-29 (anfs-gzh5w); 3.1, the relation between items one word, blocked by and blocks
(`blocked_by_ids`, the marker **Waiting on:**), 2026-12-29 (anfs-2zt2u).
2.1 to 2.4 are additive: a source that declares 2 lints as before (2.11's and 2.12's checks apply
to every source: they find nothing in one that names no other store and holds no `notices/`;
7.1's find what its `after` already says). 2.5 asks each store once for `dsm migrate` (11); 2.6
once for `dsm migrate --to 2.6` (its items' `aka:` made `alias:`, every active item a word). 3
renames fields: a store below it is refused by every reader (`dsm migrate --to 3` moved every
store once and is gone, anfs-89xei: 11); 3.1 renames a field and a marker, and asks `dsm migrate
--to 3.1` of a store at 3.
`dsm validate` checks every rule marked **[lint]**; the rule's name (its RULE) is in brackets. MUST, SHOULD
and MAY are normative.

Four rules carry the format (and 2.1 a fifth: **everything else is a document**, typed in its front
matter, 2.9):

1. **Write intent, derive progress.** A document says what is meant (`state`); whether work is
   active or merged comes from git (commit trailers, branches), never from prose.
2. **One record per file.** Every record, item or document, is one file of `records/`. Two agents never edit the same file to add work.
3. **Ids never change.** An item's id is random, allocated once, and stays when its kind, unit or
   title changes.
4. **A closed set of fields and markers**, checked by `dsm validate`.

## 1. Files

Format 4 (spigot, 43zj1tmiuo): a store is a directory with `store.yml` at its root, and every
record of it, item or document, is one file in one directory, `records/`, its type and kind in its
front matter.

```
<store>/
  store.yml                       the store's id and every setting of it: prefix, format, schemas, docs, ... (2.6)
  commits-map.tsv                 written once by `dsm migrate`: commits from before dsm, to their items (7)
  index.md                        OKF's bundle fields (okf_version, title, description, license) and a short body (1)
  README.md                       what the project is
  GLOSSARY.md                     optional: the developers' glossary, one a store (2.13)
  ROADMAP.md DELIVERABLE.md       optional: the order, the milestones (5)
  records/<id>-<slug>.md          a record: an item (type: item), a unit (type: document, kind: unit), a
                                  report, an ADR (<id>-NNNN-<slug>.md), a standard, a guide, a note, ...
  records/<id>-<slug>.<part>[.<ext>]  its attachments: its log, research, a review, findings, a
                                  feature catalog, a directory of transcripts (2.9): anything in records/
                                  starting with "<id>-<slug>." is that record's
  records/<id>.qa.yml             the questions asked about record <id> (2.10)
  records/<id>.yml                a notice, in a store that is a register: written by dsm notice only (2.12)
  <dir>/store.yml                 a child store: the directory is a store of its own (1.1)
```

- **[lint: type]** a `.md` file of `records/` (not an attachment) is a record: Quire's `item` or
  `document` (`type:` in its front matter, `kind:` a document's), its front matter opening and
  closing (`---` ... `---`) **[lint: frontmatter]**. Which tool keeps it is its type and kind, the
  kinds register's `quire:` (wim: `{type: item}` and `{type: document, kind: unit}`; the
  reports: `{type: document, kind: report}`), never its directory.
- **[lint: id]** a record's file is `<id>-<slug>.md`: its id (the store engine's, 10 of `0-9a-z`
  with a digit and a letter, 2.4; an item's, its store's prefix and the engine's), then lowercase
  words; an ADR's number is in its slug (`<id>-0009-<slug>.md`, cited "ADR 0009").
- **[lint: attachment]** any other file of `records/` starts with a record's stem or id, or is a
  notice or questions file.
- **[lint: doc-type]** a file with Quire's type outside `records/` is an error (`dsm migrate --to 4`
  moves a store's), but the root's `GLOSSARY.md`, `ROADMAP*.md` and `DELIVERABLE.md`. An untyped
  file elsewhere is the project's own: dsm reads it for links (**[lint: link]**).
- **The reserved names** are `store.yml` and `records` alone. A directory with its own `store.yml`
  is a child store (1.1): its parent's records stop at it.
- **The kinds are declared** (sagebrush, anfs-89xei): dsm finds every record type in the kinds
  register (a kind's `files:`, `place:` and `quire:`, its `id:` rule: `engine`, the store engine's
  ids, or `name`), a store by its `store.yml`, and reads a record's fields for what they are by the
  kind's `roles:` (`state`, `closed`, `unit`) and its name by `alias:`; it names no field of another's
  kind (core's `tests/store-side.sh`).
- Nothing generated is committed but a unit's item list (2.2), `MIGRATION.md` and the commits'
  map (7).
- **The bundle** (format 3, OKF's 3 and 8.1): a store's root `index.md` says it is an OKF bundle,
  front matter `okf_version: "0.3"`, `title`, `description` (one sentence: what the store holds
  and when to read it) and `license`, then a short body, written by hand. A child store has no
  `index.md` front matter: its description is its `store.yml`'s. **[lint: reserved]** `index.md`
  and `log.md` are OKF's reserved names: no record of the store is called so.
- **A store before format 4** (its settings in `.anfs/store.yml`, its id in `.anfs/id`, its
  records in each kind's directory) is read where its files are, for `dsm migrate` alone: `dsm
  validate` fails it (**[lint: migrate]**) until `dsm migrate --to 4` moves it.

### 1.1 Child stores

A directory of a store with its own `store.yml` is a store of its own: a child store. Its
records are its `records/`; the parent's lint, index and search stop at it. A child space's store
is a child store in its parent space's repository at the same relative path, declared in the
child space's `dsm` block (`{repo, path}`) and found by the stores' finder; the link itself is wsm's.

## 2. Front matter

The front matter is YAML, read by dsm without yq: `key: value`, quoted values, flow lists
(`[a, b]`), block lists, block scalars, nested maps (as text). Dates are `YYYY-MM-DD`; datetimes
ISO 8601 with an offset, quoted (`"2026-12-29T10:04:37+08:00"`). The names follow one standard
(the docs store's `standards/naming.md`): snake_case; a record's key `id`; a reference
`<singular>_id`, a list of them `<singular>_ids`; a datetime `_at`, a date `_on`; a boolean without
`is_`; an actor `<verb>_by`; and OKF's own fields keep OKF's names and shapes (2.1). Every key not in a type's table (Quire's, or the store's own
`fields:` in its `quire.yml`: QUIRE.md) is **[lint: field]** an error, so a misspelt key is
caught; an `x-<name>` key is OKF's extension, kept and never checked (2.1). `status` is never work state (OKF and other formats use it for how settled
a document is).

### 2.1 Common, borrowed from OKF

| Field | Type | Rule |
|---|---|---|
| `type` | `unit`, `item`; a document's type (2.9) | required on a unit and an item **[lint: type]**: `item` an item, `document` with `kind: unit` a unit, in `records/`; on a document, 2.9 |
| `generated` | map `{by: <actor>, at: <datetime>}` | SHOULD when an agent wrote the document; actor `<harness>/<version>` (`claude-code/2.3.1`), `human:<id>`, `process:<id>`. `at` is OKF's: the last meaningful change to the content (a format, whitespace or link fix does not move it); the creation is `created_at` (2.3, 2.9.2). OKF's map, kept as a map: the standard's named exception |
| `verified` | list of `{by, at}` | MAY: a person's review, OKF's list of events (each kept as history; a map, not flattened). A report marks a claim that rests on a document an agent generated and nobody verified since (`verified[].at` ≥ `generated.at`). `dsm item update <id> verified=true` adds one (the person's; refused for an agent) |
| `tags` | list of strings | MAY; the namespaces dsm reads are 2.8's |
| `status` | `draft`, `stable`, `deprecated` | MAY: OKF's meaning (settledness), never work state |
| `x-<name>` | any | MAY: OKF's extension prefix, never checked, kept by every writer (Quire's `patternProperties: {"^x-": {}}`); a key another tool shares is `x-anfs-<name>` |

### 2.2 Units: `records/<id>-<slug>.md`, kind unit

| Field | Type | Req | Rule |
|---|---|---|---|
| `type` | `document` | yes | Quire 3 (cove, anfs-cfjg3): a unit is a document of Quire's, of kind `unit`; one written `type: unit` before it is a warning, `dsm migrate` moves a store's |
| `kind` | `unit` | yes | |
| `id` | the store engine's (2.4) | yes | **[lint: id]** the file starts with it; a unit named before units had ids (`units/<name>.md`, its name its id) is read as it is, said (an ok row, `-a`; an error at 3.3): `dsm migrate --to 3.3` gives it one |
| `name` | its words | yes | what it is called, unique in the store across types (2.4); its file's slug |
| `objective` | one sentence | yes | **[lint: required]** |
| `state` | `idea`, `active`, `paused`, `dropped` | yes | intent only **[lint: enum]**; a unit is *done* when every item of it is `done` or `dropped` (derived) |
| `tags` | list | no | its product areas, `area/<x>` (2.8), when it has some |
| `refs` | list | no | its references (2.11) |

A unit is a **part of the project**, long-lived: its decisions (`D<n>`, 3) and its feature catalog
(2.7). Grouping work has a second axis, never a hierarchy over units: an **epic** is an outcome
that crosses units, ordered against other epics and done when its items are (derived); an item has
one unit and at most one epic, and the groups inside an epic are **child epics** (anfs-pfjaa Q30).
An epic is an item of kind `epic` (2.3; crag, anfs-e1zqi, Q1): in `records/`, it moves through the
workflow as any item, has no unit of its own (it crosses them), and its items name it in `epic_id`;
a child epic names its epic in `parent_id`. A subtask with no `epic_id` is in its parent's epic
(up the chain: Quire's `x-quire-inherit`), derived, never written. An epic's progress is the items
under it (through `epic_id`, inherited or its own, and its child epics) done or dropped of all, and
it is done when they all are: derived from Quire's `rollup` capability, never written (crag Q5).
DELIVERABLE.md's milestones (5) fold into epics (crag Q8).

Body: the case; `## Features`, its feature catalog (2.7), when it keeps one; `## Decisions` (3);
`## Open questions`; `## Completion criteria`; and the generated list of its items, between two comment lines that `dsm document render` rewrites (the marker's words are the format's, from before the command's name changed):

```
## Items

<!-- dsm:items: generated by dsm unit sync; edits here are lost -->
- [anfs-7k3q](../items/anfs-7k3q-cloud-init.md) plan, done: cloud-init
<!-- /dsm:items -->
```

**[lint: items-list]** a unit's list differs from what `dsm document render` would write (warning).

### 2.3 Items: `records/<id>-<slug>.md`, type item

| Field | Type | Req | Rule |
|---|---|---|---|
| `type` | `item` | yes | |
| `id` | ten of `0-9a-z`, or one given before, `<prefix>-<hash>` (2.4) | yes | **[lint: id]** the file starts with it; unique across the stores; never changed (**[lint: renamed]**, from git's renames under `items/`) |
| `title` | one line, ≤ 100 characters | yes | **[lint: required]**, **[lint: title]** |
| `kind` | one of Quire's kinds (QUIRE.md): `plan`, `bug`, `idea`, `task`, `epic` | yes | **[lint: enum]**. Promoting an idea to a plan changes `kind`, never the file or the id |
| `state` | one of the store's workflow states (QUIRE.md: Quire's `draft`, `ready`, `done`, `dropped`, or its `quire.yml`'s) | yes | **[lint: enum]**: the only status written by hand |
| `unit_id` | a unit's id | no | **[lint: ref]** resolves |
| `epic_id` | an item id, of kind `epic` | no | the epic it is in, the narrowest (a child epic, when its epic has them); on a plan, bug, idea or task, never an epic (its group is `parent_id`) **[lint: ref]**; its inverse an epic's `items` |
| `parent_id` | an item id, of the item's own kind | no | the item it is part of (a child epic's epic); another kind's is refused **[lint: ref]**, a chain back to itself **[lint: cycle]**; its inverse `children` |
| `blocked_by_ids` | list of item ids: the store's own, or another store's (an id another store has, or `<store id>:<id>`: 2.11) | no | the items it is blocked by, done first **[lint: ref]**; its inverse `blocks` and what it derives (blocked, depth, unblocks) and its checks (**[lint: cycle]**, **[lint: blocked-by]**): 7.1 |
| `external_blocked_by` | list of `{store_id, record_id}` (2.11's canonical map) | no | the items of other stores it is blocked by (seaside, anfs-2ie2u): declared in Quire's schema; until its entries are split from `blocked_by_ids` (`<store id>:<id>` there today), no store holds one (11, 3.1) |
| `needs` | `person` (or a list holding it) | no | a step only the person can take (4) |
| `created_at` | datetime, quoted | SHOULD | when it was created (`dsm item create` writes the instant) |
| `closed_at` | datetime, quoted | no | when it entered a state of the done or dropped category (`done`, `dropped`) |
| `repo_names` | list of repo labels | no | where its commits are expected (today's labels: `kernel`, `extensions`) |
| `name` | one word, a string | SHOULD, an active item's | the word it is said by (`falcon`, 2.4); **[lint: name]** |
| `objective` | one sentence | no | |
| `priority` | 0 (highest) to 4 | no | beads' scale; Backlog.md's high, medium, low are 1, 2, 3 |
| `refs` | list | no | its references (2.11) |
| `generated`, `verified`, `tags`, `status` | | no | 2.1 |

An item's old fields are gone in 3: `unit`, `after`, `created`, `closed`, `repos` and `alias` are
the names above (`after` was `after_ids` in 3, `blocked_by_ids` since 3.1); `report`, `issue`,
`assignee` and `v1_status` are dropped, their values kept in git only (11, 3).
A key that is not in the table is [lint: field]'s warning.

What these fields mean, their types and the values they take are Quire's (`packages/quire`'s
QUIRE.md, its schema given by `quire type show item --json`): this section is their encoding
(trowel Q4), and the table names exactly the schema's fields (quire's `data.bats` holds it).
A store requires more of its items in its `quire.yml`'s `validates:` (QUIRE.md: a store's model),
`dsm validate`'s **[lint: validates]** (a fail, naming the item and the rule).

The body is the spec. A bug says what was expected, what happened, how to reproduce. An idea may
be one paragraph. A plan MAY use these sections, in this order (the shapes of spec-kit and
Backlog.md, so an adapter maps them one to one; section 6):

| Section | What | spec-kit | Backlog.md |
|---|---|---|---|
| `## Spec` | what and why; acceptance criteria as checkable lines ("When ..., the tool shall ...") | `spec.md` | Description, Acceptance Criteria |
| `## Plan` | the approach: files to read first, the implementation, the test spec | `plan.md` (and `research.md`, `data-model.md`) | Implementation Plan |
| `## Tasks` | a checkbox list, `- [ ] T001 [P] text`: `[P]` may run in parallel with the others | `tasks.md` | Definition of Done, subtasks |
| `## Log` | what happened (2.5) | | Implementation Notes, Final Summary |

Plans written before format 2 keep their own sections (Context, Overview, Implementation, Test
spec, Verification) and are not rewritten. A ticked task box is a task's progress inside a plan,
not the plan's state.

### 2.4 Ids

What an id and a name mean for an item is Quire's (QUIRE.md: unique in its store, stable, never
reused); their grammar here is the store engine's encoding.

An id is opaque (thistle, anfs-mdzl4): ten characters of lowercase base36 (`0-9a-z`), random, no
prefix, no meaning (`k3j5x9q2ab`). A new one holds at least one digit and one letter (the engine
draws again until it does: thistle Q1), so written bare in prose it is never a word and is always
found; an id given before without one stays valid. It is a primary key: unique across every store, stable, never
reused, and the only thing a reference stores (front matter's `unit_id`, `epic_id`,
`blocked_by_ids`, `parent_id`, `decision_ids`, `superseded_ids`, `refs`; `**Decided:**`; a
`Dsm-Item:` trailer; the index).

- **Every record has one**: an item, a unit, a generated record (a report, a release, a context), a
  notice, a standalone document (2.9: an ADR, a standard, a guide, a note, the glossary, a roadmap,
  a deliverable) and a part (a unit's decision: its `<!-- id: <id> -->` line under its heading,
  `D<n>` its label in its unit). `dsm record create`, `dsm item create`, `dsm document create` and `dsm notice
  post` allocate one, retrying on a clash; nothing ever reuses one.
- **Its store is found, never read from it**: a store is the one whose index has the id (`dsm show
  <id>` from anywhere: the current store first, then those above it, then every other). An id
  given before (`<prefix>-<hash>`, anfs's items `anfs-7k3q`) stays valid as an opaque string: never
  rewritten, never parsed for its store; a store's `prefix:` (2.6) names no id now.
- One id space for every kind: the kind can change, the id cannot. Old names (format 1's
  `machines/09`, a bug report's id) stay in git only (format 3).
- **One definition** (anfs-akuyt): the grammar is the store engine's, given out by `dsm store show
  --json` and `dsm index --json` as `id_pattern` (`^(([a-z][a-z0-9]{0,8}|[a-z][a-z0-9]{10,11})-[0-9a-z]{4,8}|[0-9a-z]{10})$`:
  a new id, or one given before; a prefix of ten is never one, so a file's stem reads one way); a tool
  that reads ids reads it there (wim and dsm's facts do, anfs-89xei), never a copy. It is one of the
  store's **rules** (`rules` in `dsm store list|show --json` and `dsm index --json`; `dsm help
  stores`): with it the name's grammar (`name_pattern`) and each record kind's place, the template
  a record's file is (`items/{id}-{slug}.md`), and the pattern its paths match (`match`), with a
  `version` that moves when one does. A client applies them, never copies them (sagebrush Q5 d).

**Names** (2.6, anfs-w6ker; one word since 3, anfs-gzh5w). An id is for files, links, trailers and
`blocked_by_ids`; a name is for people: one plain English word an item is said by, out loud too ("on
falcon, question 3, yes"). A name is unique in its store across types (an item's, a unit's, a
document's: thistle, anfs-mdzl4); it may change, the id never. A unit's and a document's name is
its words (`name: catalog`, `name: sources-and-the-catalog`).

**Addresses** (thistle, anfs-mdzl4): a record found by its name from anywhere,
`<org>/<space>[/<child>...]/<type>/<name>`, the space's id, then Quire's type (`item` or
`document`, never the kind), then the name (or the id): `anfs/technical/item/trinket`,
`anfs/technical/document/catalog`. Every command that takes an id takes one (`dsm show`, `wim
show`, `dsm item update`, ...), and the ui's URL is one; nothing stores an address (**[lint: xref]**: a
reference holding a name or an address is a fail).

- `name:` is one word, a string, lowercase letters only (`name: falcon`); once every word of the list
  is had, two of them joined by a dash (`quiet-otter`), then three. An item has one name or none; the names an item had before (format 1's `machines/09`, a catalog's row, a bug report's id)
  stay in git only.
- **The word** is one of core's list (`lib/anfs/words`, beside core's libraries: common words of at most two
  syllables, easy to say and to hear, none a homophone of another, nothing offensive, none a word
  the asks are answered with, a letter's or a number's sound). `dsm item create` gives an active item
  one (an item made from a catalog's row too, `dsm item create --from`; `--name` gives it its own).
- **One item's, for ever** (anfs-wzp7s; it reversed "reused once its item is closed"): no item, open
  or closed, has another's, nor an item's id or a unit's (those are found first). Closing an item
  releases nothing; a closed item made active again (`dsm item update <id> state=ready`) keeps its name.
  `dsm item create` gives a word no item of the document store has (a word a rename gives up,
  `dsm item update <id> name=`, is the person's to give up; dsm reads no history for it).
- **Taken wherever an id is**: `dsm item show falcon`, `update`, `log create`, `dsm show`,
  `dsm ask`, the ui's `/items/falcon`, the RPC: the one item that has it, open or closed. Links,
  `blocked_by_ids` and `Dsm-Item:` keep the id: `dsm item update <id> blocked_by_ids=falcon` writes the id.
- Shown beside the id: `dsm item list`'s and `dsm list`'s NAME, `dsm item show`, `dsm show`, `--json`'s
  `name`, the ui's item page. `dsm item update <id> name=<word>` sets it.
- The rule dsm follows is the record kind's declaration (its `package.yml`'s `alias:` key in the
  kinds register: the fields that hold the name); the declaration's key keeps its name, only the
  item's field is renamed. dsm reads no other field for it: it gives a word when the tool writes
  the field empty (`name: ""`, wim's for an active item), and never releases one.
- **[lint: name]**: a name is a word of the letters a-z, or two or three joined by `-`; a name
  another item has, open or closed, or an item's or a unit's id (errors); an active item with no
  name (warning).

### 2.5 Logs

An item's log is Quire's meaning (QUIRE.md), this section its encoding.

What happened, apart from the spec: `## Log` at the end of the item, or a sibling
`<id>-<slug>.log.md` when it is long. Entries are `### YYYY-MM-DD` (in the item) or
`## YYYY-MM-DD` (in the log file), newest first: what was done, deviations, decisions, commits
named `repo@sha`. A new log file has no front matter (OKF's `log.md`); a log migrated from format
1 keeps its own.

### 2.6 The store: a space's `dsm.stores`, `store.yml`

A source is a **document store**: the repository its space's `space.yml` names in `dsm: {stores: {docs:}}`,
by its name (wsm's: the URL's last part, or the entry's `name:`; `wsm repo list --json`). Every
host gets the same definition from `git pull`, and dsm *finds* the stores, never registers them:
through wsm (`wsm ls`, `wsm repo list`). What is the store's own (its prefix, its format, its
documents) and its id (`id:`) are its `store.yml`, at its root, on its default branch (`dsm store
create` writes it); its index is named by the id. Each package reads only its
own block of a `space.yml`, keyed by its name (anfs-98gdy: wsm's `repositories` and `wsm:`; dsm's
`dsm:`, its `stores` and `notices`; anfsd's `anfsd:`; ...), through `wsm ls --json`'s `sections`: a
workflow layer above dsm (a guard, reports) keeps its own block there and its own file in the
store, and dsm reads neither.

```yaml
# the space's space.yml (one YAML document)
repositories:
  - url: git@github.com:anfs-io/docs      # its name: docs (the URL's last part)
  - url: git@github.com:anfs-io/runtime   # in the tree
  - source: anfs/kernel                   # an anfs source, linked into the space (wsm's): in the tree too

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores:
    docs: docs                  # the space's document store, by name
    register: docs              # optional: its register (2.12); default the parent space's, else the top's docs
  notices:
    demand: [lgat/marketing]    # optional: the spaces it may name Responsible or Consulted (2.12)

# anfsd: ...
anfsd:
  approvals: {merge: person}    # anfsd's
```

```yaml
# the store's store.yml
format: "3"                     # the format it declares (3: the naming standard, 11); below 3: refused, the migration named
prefix: anfs                    # its name (its label; a second store with the same one is named
                                # <prefix>.<space>); the ids given before 3.3 start with it, no id now (2.4)
planned: [mail]                 # optional: repos to come, by the name they will have
priorities:                     # optional: what each priority (0-4) means in this project
  1: a small team misses it in week one
  2: wanted in the first months
docs:                           # optional: its documents (2.9)
  adr: {dir: adrs, pattern: "[0-9][0-9][0-9][0-9]-*.md"}   # where its ADRs are (3); adr: is another name for it
  standard: {dir: standards}    # where its standards are
  types: [canon]                # its own document types
  status: {canon: [ground-truth, decided, draft, proposed, superseded]}   # its own words, per type
  canon: {dir: canon}           # a home for one of its own types
glossary:                       # optional: its glossaries (2.13)
  vocabulary: warning           # [lint: vocabulary]'s severity: warning (default), info or off
  consumers: docs/concepts/glossary.md   # where a repo of its tree keeps its consumers' glossary (default)
```

- **The tree.** A store's tree is the repositories of every space whose docs resolve to it: its
  own space's, and a child space's with no `dsm.stores.docs` of its own (the nearest up the tree),
  but the stores themselves. A source the space works on is one of its repositories, `{source:
  <org>/<label>}` (wsm's, anfs-mtsyn: the source's clone, where anfs keeps it, linked into the space),
  counted from the source's own clone even where the link is not made. Its items count the commits
  of the tree (their `Dsm-Item:` trailers, 7); a repo counts with every worktree of its clone (its
  git common directory), so a source counts the same from its link and from its own path. A tree
  repository not cloned on this machine is left out.
- **Read up the tree** (anfs-hw0r8). A reader in a store reads it, then the store above it (the
  docs its space's parent resolves to), up to the top: `dsm item list --up`, `dsm list --up`, `dsm
  search`, and `dsm show` of an id a store above has (found through the stores' indexes, never
  from the id: 2.4).
- **Ids, never paths.** An id is a source's (`<org>/<label>`; `<org>` for its default source) or a
  wsm repository's (`<space>/<name>`); each is resolved through anfs (`anfs source ls`, `wsm repo list`), never by guessing a path.
- **The name** of a store is its prefix (its label in `dsm store list` and `--store`); `dsm store
  list` says its space beside it, and in `--json` its `spaces`: each installed space that reads it, its
  directory and register.
- **A register-only store** (anfs-4ysxi). The repository a space's `dsm.stores.register` names is a
  store when it has `store.yml`, its notices `records/<id>.yml`, though it holds no items and
  no space calls it its docs: `dsm store list` lists it, kind `register`. `dsm validate` checks only
  what a register holds: its settings and its notices (2.12).
- **[lint: project]** `store.yml` is YAML, a map; `id` the store's id (10 of `a-z0-9`); `prefix` the store's name (a word, 2.4's shape); `format` a
  version of this format. A file that is not right is an error and the store is skipped. A store
  with no `id:` is a warning.
- **[lint: migrate]** a store with no `store.yml` (its settings still in `.anfs/store.yml`, a store
  before format 4) is an error naming `dsm migrate --to 4`: its items' progress is not read
  until it is migrated (an error, not a silent zero). Its old `name:` and `repos:` are read by
  nothing (a **[lint: project]** warning each; `dsm migrate` takes them out, refusing while
  `repos:` names a repo not in the store's tree); the keys dsm does not own stay there for the
  layer that does.
- **`planned`**: the repos the project will have and does not yet (an engine not split out, a
  service to come), by the name they will have. Named, never resolved or counted: an item's
  `repo_names` and a catalog's own columns may name one. **[lint: project]** a name that is a repo anfs
  knows here now is a warning: move it to its space (a repository, or a `source:` entry).
- **`priorities`**: what `priority` 0-4 means here, in words (a product's P1 is "a small team misses
  it in week one", not beads' urgency). `P1` in a catalog's row is `priority: 1`. A key that is not
  0-4, or a meaning that is not a string, is **[lint: project]** an error. `dsm store show`
  prints them.
- **`docs`** (2.9): per type, its home (`dir`, relative to the source) and, for `adr`, its file
  names (`pattern`, a glob; default section 3's), for a project whose ADRs were published before it
  adopted the format and are cited by their names ("ADR 0008"); `types`, the project's own document
  types; `status`, its own status words per type. **`adr`** at the top level, format 2's, is another
  name for `docs.adr` (`docs.adr` wins when both are there). A record keeps its name and its own
  shape there; **[lint: adr]** the directory exists (error) and a `.md` in it that does not match
  the pattern is a warning (a README or index.md aside). Anything else in `docs` that is not a map
  is **[lint: project]** an error.

#### 2.6.1 The store's schemas (format 5)

What a store's records are is its schemas (beret, 1z8u88k7lm; sage Q7, Q11): each a catalog
resource of the kind `schemas` (dsm's), `schemas/<name>/` in a source with `schema.yml` (its head:
`name`, `version`, a semantic version, `description`, `depends`; its behaviours: `kinds`, `states`,
`categories`, `lifecycles`, `capabilities`, `tags`, and `store`, its record kinds' declarations)
and `schema.json` (its fields, plain JSON Schema: `$id` its address `<org>/<name>`, what it builds
on `allOf: [{$ref: <address>}]`, named the same as `depends`). `schemas/README.md` says more.

```yaml
# the store's store.yml
format: "5"
schemas:                        # its schemas by address, each with its declarations over it
  anfs/item:                    # (the core, anfs/record, anfs/item, anfs/document, is every store's:
    validates:                  #  named only to declare over it)
      priority: {inclusion: [0, 1, 2]}
  anfs/report: {}               # {}: it adds nothing
  anfs/unit: {}                 # every store is made with it (dsm store create)
```

- A store's set is the core and the schemas its `schemas:` names, with what each depends on, found
  in the catalog by address (`dsm schema list --store`), never copied or linked; the same
  `store.yml` gives the same set on every host that has the sources. It is written by `dsm schema
  add|remove <store> <address>` alone (sorted, comments kept, that file one commit); `remove` is
  refused while a record of a kind that leaves with it remains.
- A schema is the migration (`db/schema.rb`): it fixes a kind's fields and tables. A store changes
  only the model's declarations over it (`validates:`, states, moves, tags, defaults: crag Q15,
  beret Q13), never its fields; a new field is a new schema that depends on the old. What a store
  declares is under `anfs/item` and `anfs/document` (`states:`, `default_state:`, `moves:`, `tags:`,
  `validates:`: QUIRE.md's "A store's model", moved from the `quire.yml` of format 4); a `fields:`
  there is a **[lint: schemas]** error, left out.
- **[lint: schemas]** a schema named that no source here has, one it depends on, a cycle, or a kind
  two schemas of the set declare, is an error; a `store.yml` with no `schemas:` (one with no
  `format:`, written by hand) reads the core and anfs/unit, report, release, context and adr. **[lint: migrate]** a `quire.yml` left is an error naming `dsm migrate --to 5`.
- **[lint: doc-type]** a record of a kind that a schema of the catalog declares and no schema of
  the store's does is a warning naming `dsm schema add` (the record kept, indexed); writing one
  (`dsm record create`, `dsm document create`) is refused, naming it.
- The index keeps each schema's path and content hash; a change of the set or of a schema builds
  it again (dsm's README, The index).

### 2.7 Feature catalogs

A unit MAY keep a **feature catalog**: what the product is to do, one table row per feature, read
by a person as one page. It is the unit's product document as much as its backlog: a row is the
record of a feature until the feature needs more than a row, and then it becomes an item (one
file, 2.3) that the row names. Any project may keep one; none has to.

- **Where**: the section `## Features` of `units/<unit>.md` (its `###` headings name its areas),
  else the file `units/<unit>.features.md` (OKF `type: note`; read whole, its `##` and `###`
  headings the areas). Both: the section is read, and **[lint: features]** warns.
- **Its rows** are those of each Markdown table there whose header has a `P` (or `Priority`) column
  and a `Feature` column; other tables (a survey's, a gem table) and other columns (`Where`, a
  survey's notes) are the document's own and are not read. The columns read, by header:

  | Column | What |
  |---|---|
  | `P` | the priority, `P0`-`P4` (`P1` is `priority: 1`; the project says what each means, 2.6); `✓` when the feature is done (`P1 ✓`); `Deferred` for not now, kept (2.8) |
  | `Feature` | its name, one line |
  | `What` | what it does, one or two sentences (MAY) |
  | `Item` | the item it became: its id, or a link to its file (MAY; empty until it is scheduled) |
  | `Area` | its product area, when the table holds several (MAY; else the heading above the table) |
  | `Slug` | its slug, when the name's is not wanted (MAY: a name changed, a slug kept) |
  | `Ref` | where it was surveyed from, as words (MAY: `Twenty, HubSpot`; features only, never code) |

- **Row order is the build order**: the first row of the unit's catalog is built first. No `rank:`
  key; to change the order, move the row. Priority (how much it matters) and order (when it is
  built) are apart; dependencies between scheduled rows are their items' `blocked_by_ids`.
- **A row's id is its slug**, `<unit>#<slug>`: the `Slug` cell, else the feature's name as an
  item's file name makes it (lowercase words of a-z and 0-9 joined by `-`, at most 40 characters):
  `crm#filters-sort-search`. It is valid wherever an item's id is read: `dsm item show
  crm#filters-sort-search`, and the trailer `Dsm-Item: crm#filters-sort-search` (7), so work on
  a row needs no item file. A feature renamed keeps its slug with a `Slug` cell.
- **A row becomes an item** when it needs more than a row (a spec, a plan, a log, `needs`):
  `dsm item create --from <unit>#<slug>` writes a plan item (its title the feature, its Spec the row's What,
  its unit, `priority`, area tag, `deferred`, state `done` for a ✓ row, and `name: <word>` (when
  it is active, 2.4) and names it in the row's `Item` cell, so trailers already written with the
  row's slug count for it (7).
- **[lint: features]**: an item a row names exists (error), is named by no other row (error) and
  belongs to the catalog's unit (warning); a done item's row shows `✓`, and a `✓` row's item is
  done; a row's priority is its item's; a `Deferred` row's item is tagged `deferred` (warnings);
  a slug is unique in its unit and plain (errors); a `P` cell is one of the forms above, and an
  `Area` cell an area the unit declares when it declares any (warnings).
- `dsm document list --kind feature [<unit>]` is the catalog as one table (`ITEM UNIT RANK PRIORITY STATE PROGRESS
  FEATURE AREA`, `--json` every column); `dsm item show <unit>` lists it; the ui's Items pages show a unit's
  catalog.
- **Read once, by wim**: the catalog is wim's to parse. The store engine reads none: what dsm needs
  of a row (the item a trailer's `<unit>#<slug>` counts for, in `dsm git history` and `dsm list`)
  it asks of the units' tool by their declaration (`rows: [feature, list, --json]`, the kinds
  register's), once per store version; with no tool to ask, a row's slug counts as itself.

```markdown
## Features

### Records

| P | Feature | What | Item | Where |
|---|---|---|---|---|
| P1 ✓ | Contacts | People and companies, merged by email | [cnfs-7k3q](../items/cnfs-7k3q-contacts.md) | crm |
| P1 | Filters, sort, search | Every list filtered, sorted and searched alike | | partitia |
| Deferred | Duplicate merge | Two records made one, by hand | | |
```

### 2.8 Tags with a meaning

`tags` is OKF's field (2.1): free words, on any document. dsm reads three namespaces; every
other tag is the project's own.

| Tag | On | Means | Checked |
|---|---|---|---|
| `area/<x>` | a unit: the product areas it has; an item: the area it is in | a grouping inside a unit (records, pipeline) | **[lint: tags]** an item's `area/<x>` is one its unit declares (warning) |
| `ref/<x>` | an item | where it was surveyed from (`ref/twenty`, `ref/hubspot`): provenance, features only | no |
| `deferred` | an item | not now, kept: a `draft` put off on purpose (not `dropped`) | **[lint: tags]** on an item that is not `draft` (warning) |

`dsm item list --tags area/records` filters by them; the ui's filter bar offers each.

### 2.9 Documents (format 2.1)

Everything in a source is either **work** (a unit or an item: it has a state, and progress from
git) or a **document** (it has a type and, where it matters, a status, a date and relations). A
store that declares its format (2.1 and later, every store 3 now: `.anfs/store.yml`, 2.6) is
checked by the rules below marked **[lint]**.

**A document** is a `.md` file of the source that is not a unit's or an item's own file and is a
document of Quire's (format 3.2: `type: document` and its `kind:`, a kind of Quire's document type,
`quire show document`; its fields, their values, its lifecycle and its kind's capabilities are
Quire's, read by dsm through core's reflection library): its kind is its front matter's `kind`,
else the one its place gives it (the table's Where), so one scan finds every document wherever it
lives. One written before Quire 3 (`type: <kind>`) is read as its kind, with a warning, until
`dsm migrate --to 3.2` moves the store's (11). Its path, relative to the source, is its identity (no ids:
OKF); it is moved with `git mv`, and **[lint: link]** finds every link it broke. A file in an
attachment's directory, or in the directory beside a document of the same name (`notes/x/` beside
`notes/x.md`), is part of that one, never a document of its own.

#### 2.9.1 The kinds

| Class | `kind` | What | Where | |
|---|---|---|---|---|
| decision | `adr` | a decision that crosses units, layers or projects (MADR 4) | `adr/` (`docs.adr`) | standalone; a unit's own decisions stay `### D<n>.` (3) |
| norm | `standard` | a living rule developers follow: a convention, a contract, a style | `standards/` (`docs.standard`) | standalone, owned by its `unit_id` |
| norm | `guide` | a developers' explanation: how something works inside, how the project is developed | in `records/`; once `guides/` suggested | standalone |
| snapshot | `research` | an evaluation, a survey, a comparison, an inventory: things outside, options | `<id>-<slug>.research.md`; a unit's `<unit>.research-<topic>.md` | **attached** |
| snapshot | `review` | an assessment of something of ours: a review, an audit, a critique | `<id>-<slug>.review.md` (`.critique.md`, `.audit-<x>.md`); `<unit>.review-<topic>-<date>.md` | **attached** |
| snapshot | `findings` | what a piece of work turned up: residue, a bug hunt's results | `<id>-<slug>.findings.md` (`.inventory.md`, `.residue.md`) | attached |
| record | `release` | a release's record: its window, its gate, every step's outcome (vrm's: anfs/vrm, written through `dsm document create --from`; Quire 3's `type: document, kind: release`, read as its kind) | `releases/` | standalone, generated |
| record | `context` | a space's context: the facts of its window and their digest, its summary (`dsm context gather`'s: the schema anfs/context; `type: document, kind: context`, read as its kind) | `context/` | standalone, generated |
| record | `log` | what happened, newest first (2.5) | `.log.md`, `-log.md` | attached; no front matter (OKF) |
| record | `transcript` | raw evidence (sessions, interviews) | an attachment directory | attached; untyped files inside |
| loose | `note` | a working note, a legacy proposal or plan, anything not yet one of the above | `notes/` | standalone |
| norm | `glossary` | the developers' words: one per concept, what it is, the words to avoid, where it was settled (2.13) | `GLOSSARY.md` at the root, one a store | standalone, living |
| project | `roadmap`, `deliverable` | 5 | `ROADMAP*.md`, `DELIVERABLE.md` | |

- **A snapshot attaches to its work**: research (an evaluation, a survey) and a review are an
  attachment of the item (or unit) they serve, typed by their front matter or, without it, by their
  part name (the Where column). `dsm document create --attach research|review|findings <id>` writes one.
- **A proposal is not a type**: it is a plan item with `needs: person`; its long form is the item's
  `.research.md`, its decisions land in the item's log, then in a unit's `D<n>` or an ADR. A legacy
  standalone proposal is `kind: note` with `tags: [proposal]`.
- The kinds and their behaviours are Quire's document type's (its capabilities: `attached`, the
  snapshots; `generated`, a tool's records; `frozen`, an accepted ADR; `raw`, a log and a
  transcript, kept as written and never checked): a kind not Quire's is an error; a project adds
  its own in `docs.types` (2.6), its fields its own.

#### 2.9.2 Front matter

| Field | On | Rule |
|---|---|---|
| `type` | every document | `document` (Quire's document type) |
| `kind` | every document | 2.9.1's, or the project's; a document's place gives it when absent (an attachment's part name, a home) |
| `title` | standalone | SHOULD; else its `#` heading, else its file name |
| `description` | every typed document | SHOULD: one sentence. For research, a review or findings, **what it concluded**: the line the ui lists |
| `created_at` | adr, research, review, findings, release, context | required on these: when it was decided or written, a datetime, quoted. A living document's "updated" is derived from git, never written |
| `status` | adr: `proposed`, `accepted`, `rejected`, `deprecated`, `superseded` (MADR); standard, guide, note (and roadmap, deliverable): `draft`, `stable`, `deprecated` (OKF; absent is stable); the project's words (`docs.status`) | a snapshot has none: its item's `state` is its lifecycle |
| `unit_id` | any | the unit it belongs to; a standard's **owner**. An attachment's is its item's or its unit's (derived) |
| `item_ids` | standalone | the items it concerns or came from (ids; a name resolves) |
| `decision_ids` | standard, guide | what justifies it: ADR paths (`adr/anfs-001-x.md`) and unit decisions (`units/records.md#d20`) |
| `superseded_ids` | adr, standard | the documents it replaces, on the newer one (paths from the source's root) |
| `superseded_by` | adr, standard | MAY: OKF's (one path, on the older one; meaningful with `deprecated`), derived from the newer one's `superseded_ids` when absent, never required (an accepted ADR stays untouched), kept when written |
| `decision_makers` | adr | MADR's `decision-makers`, snake_cased: actors |
| `generated`, `verified`, `tags` | any | 2.1 |
| `x-<name>` | any | the project's own, never checked (OKF's extension prefix; OKF v0.3 SHOULDs `x-<producer>-<name>`, which is one of these: a key shared with other tools SHOULD name its producer, `x-anfs-<name>`) |
| a release's own | release | Quire's kind release's, written by vrm (its version, tag, window, parts, gate, artifacts, steps), never checked here: [lint: field] leaves a release's keys alone (`vrm validate` checks them by Quire's rules) |
| a context's own | context | anfs/context's, written by `dsm context gather` (its space, store, window, digest, summary, facts), never checked here: [lint: field] leaves a context's keys alone (the schema's rules check them) |

**Relations are written on one side and derived on the other**, as `blocked_by_ids` and `blocks`. A
document writes `unit_id`, `item_ids`, `decision_ids` and `superseded_ids`; dsm derives for every unit and item its
**documents** (those naming it, its attachments, and a unit's items' documents), for an ADR or a
unit's decision **the standards it justifies**, for a superseded document **its successor**, and
for every document **what links to it** (the relative links [lint: link] reads). Items get no new
field: an item that follows a standard links it in prose, and the backlink makes the relation
visible both ways.

#### 2.9.3 Layout

Only the types that are normative and looked up by kind have a home that lint enforces: `adr/`
holds ADRs only and an ADR lives there; `standards/` holds standards only and a standard lives
there (`docs.adr`, `docs.standard` name others). Every other type lives with its work (an
attachment) or wherever the project puts it (`notes/`, `guides/`, the root): the type in its front
matter is what dsm and the ui read. There is no single `docs/` directory.

#### 2.9.4 Lifecycles

| Type | Lifecycle | Edits |
|---|---|---|
| adr | proposed → accepted or rejected; accepted → deprecated or superseded (a newer ADR's `superseded_ids`) | **its body frozen once accepted**: only `status` (and the front matter) may change; a correction is a new ADR that supersedes it |
| standard | draft → stable → deprecated (`superseded_ids` on its replacement) | **living**: edited in place, each change a commit with the trailer of the item that changed it, so `git log` is its history. A change of substance is a unit's `D<n>` or an ADR, named in `decision_ids` |
| guide | draft → stable → deprecated | living |
| glossary | living | edited in place the moment a term is settled, in the commit of the item that settled it (its trailer), so `git log` is the history of the words |
| research, review, findings | none of their own: written once, dated, then read-only | a correction is a log entry on the item, or a second dated review |
| release | generated, never edited | |
| context | generated; written again only for its summary (`dsm context update --summary`) | |
| log | appended, newest first | |
| note | free | |

A standard SHOULD open with one line naming who it is for ("For developers of anfs's web apps").
Agents find standards by `dsm document list --kind standard`.

#### 2.9.5 Checks (2.1)

- A document's own rules are Quire's, by reflection over its kind (core's
  `anfs_quire_record_rules`): its `type` and `kind` (**[lint: doc-type]**, errors), the fields its
  kind requires (**[lint: doc-required]**, errors: `created_at` on a dated kind, the adr,
  research, review, findings, release and context), each value by its field's schema and its
  kind's lifecycle (**[lint: enum]**, errors: `status`, or the project's words, `docs.status`; a
  title of at most 100 characters), a field its kind has not or Quire does not declare (**[lint:
  field]**, warnings: a status on a snapshot). A document written before Quire 3 (`type: <kind>`)
  is a **[lint: doc-type]** warning (an error in a store at 3.2).
- **[lint: doc-type]** where it lives: `adr/` holds only the kind `adr` and an `adr` lives there,
  `standards/` only `standard` and a `standard` lives there (errors); an attachment's kind agrees
  with its part name when both are known (warning).
- **[lint: doc-required]** a title or a `#` heading on a standalone document; `created_at` on a
  standalone document of a dated kind with no front matter (warnings).
- **[lint: ref]** `unit_id`, `item_ids`, `decision_ids`, `superseded_ids` and `superseded_by` resolve (errors):
  a unit, an item (or an old name), a file of the source, a unit's `### D<n>.` (as the units' tool
  gives them, `decisions:`, wim's `list --kind decision --json`: the store engine parses no unit's
  decisions; with no tool to ask, the unit's file existing is enough).
- **[lint: frozen]** an accepted ADR's body (below its front matter, its Status, Date and Deciders
  lines aside) changed since it was accepted, counted from the commit that declared 2.1 (warning).
- **[lint: superseded]** an ADR with `status: superseded` is named by some document's `superseded_ids`;
  a standard another's `superseded_ids` names is `deprecated` (warnings).
- **[lint: untyped]** a `.md` under `notes/`, `adr/`, `standards/`, `guides/`, `releases/` or `context/` (a
  README or index.md aside) with no front matter (warning).
- A log or a transcript (Quire's `raw` capability) is kept as written and is not checked.

#### 2.9.6 The command line, and the ui

- `dsm document list [--kind k] [--unit u] [--status s] [--tags x]`: `DOCUMENT KIND DATE STATUS UNIT TITLE`
  (DATE the day of `created_at`); logs and transcripts only when `--kind` names them (or `--all`).
  `--json`'s keys are the fields' names (`unit_id`); it adds `created_at`, `description`,
  `item_ids`, `attached_to`, `attached_kind`, `decision_ids`, `superseded_ids`, `superseded_by`,
  `justifies`, `linked_from`, `updated` (git), `generated`, `verified`, `tags`, `typed`, `frozen`,
  `file`. A list's flag is the word of a reference's key: `--unit` filters `unit_id`.
- `dsm decision list`: every ADR, newest first; `dsm document list --kind decision`: every unit's decision (its
  `### D<n>.`, and a list numbered under `## Decisions` before format 2), newest first.
- `dsm show <path>`: a document, its fields and both directions of every relation; `dsm show`
  and `dsm item show` of an item or a unit list its `documents`.
- `dsm document create --kind adr|standard|guide|glossary|note "<title>"` writes the front matter
  (`type: document`, its `kind`) at the kind's home; an ADR gets the next `<prefix>-NNN` (or the project's `docs.adr.pattern` numbering),
  one past the highest of the store's ADRs (each one's number its file name's, else its title's or
  first heading's, "ADR 0008: ..."; never another kind's file name)
  and `status: proposed`; the glossary is `GLOSSARY.md` at the root, its shape's first lines (2.13). `dsm document create --attach research|review|findings <id>` writes a
  typed attachment of an item: its skeleton, or with `--from` the document given, its front matter
  merged (type, created_at, the description); `-n`, `--replace` and `--commit` as a document's.
- The ui's Documents pages: `/docs`, every document, filtered by type, status,
  unit, tags and date, the description its second line; `/docs/decisions`; a document's page with
  its relations both ways; an item's typed attachments; a unit's documents.

#### 2.9.7 Links to the ui

When `ANFS_DSM_UI_URL` is set (dsm's settings: the anfs ui's base URL on this machine), dsm prints a
record's page in the ui: `dsm record create` (so `dsm item create`), `doc create` and `doc create
--attach` after the path, `dsm show <ref> --url` alone, and every `--json` of `list`, `show`, `doc
list`, `record create` (and wim's `list`, its units' too, and `show`) as `url` (null when the setting is
empty). The mapping, the ui's routes (its `path` declarations, `item_path`, `unit_path`, `doc_path`;
the CLI's `_fmt_url`, format.sh: change them together):

| Record | Page |
|---|---|
| item `<id>` (its own file too) | `/<place>/items/<id>` |
| unit `<unit>` (`units/<unit>.md`); a catalog's row `<unit>#<slug>`: its unit's | `/<place>/units/<unit>` |
| any other document, by its path in the source | `/<place>/docs/<path>` |
| notice `<id>` | `/<place>/register/<id>` |

`<place>` is the path of the space whose document store the project is (anfs-r569a: its id,
`acme` for the root space's, `acme/technical` for a child space's: the ui reads
`/<org>/<space path>/<resource>`, and knows the store from the path), with no query: no link
names a store. A project of no space is at its organisation's, the first segment of its wsm
repository id (`<space>/<path>`: `acme/docs` is `/acme`); a project whose source is no wsm
repository is at `admin` (the ui's Admin, every organisation's stores; `_fmt_ui_base`). A space
has one store: one that ever declares several would need its store in the path, which is not
built. A link is always the one dsm prints, never built by hand.

### 2.10 Questions: `records/<id>.qa.yml`

A question for the person about an item is a record beside it, not prose in it and not a chat
message (anfs-nvjor): asked with `dsm ask`, answered in the ui's answer panel on the item's
page or with `dsm answer` (the one write path; the ui's is it), waited on with `dsm wait`.
The item's prose refers to its questions by id (Q1, Q2); the document never holds form state.

The sidecar `items/<id>.qa.yml` is YAML that only dsm writes (a header comment says so), its
own lifecycle beside the item's file (an answer does not change the item):

```yaml
type: qa
record_id: anfs-7k3q           # the record it is beside: an item's id, or a notice's (2.12)
rounds:                        # one per dsm ask, oldest first; round: its place, from 1
  - round: 1
    asked_by: <harness>        # ANFS_ACTOR (else human:<user>)
    session_id: <id>           # ANFS_ACTOR's session (none: no session_id)
    asked_at: "2026-12-19T14:00:00+08:00"
    questions:
      - id: Q1                 # Q<n>, unique in the file, numbered on across rounds, never reused
        prompt: Ship it behind a flag?    # markdown
        kind: bool             # bool | select | multi | text
        options: [a, b]        # select and multi only: two or more, unique, no commas
        state: answered        # open | answered | discuss | withdrawn
        value: true            # bool true/false; select an option; multi a list of options (in
                               # their order; [] none); text a string. Absent while open
        note: "..."            # free text, any state
        answered_by: human:rj  # who answered, sent it to discuss, or withdrew it
        answered_at: "2026-12-19T15:02:11+08:00"
```

A key with no value is left out. `discuss` sends the question back to a conversation (the asker
takes it up there; a value may stand); `withdrawn` is the asker's taking it back. Each ask and each
answer is one commit of the sidecar alone, with `Dsm-Item: <id>`; after the commit, an event in
the source's space (anfs event, `io.anfs.question.asked`: data `round`, `questions`;
`io.anfs.question.answered`: data `question`, `state`, `round`; the subject the item's id). Git is
the truth; the event is only what wakes a waiter. What can be rebuilt from git may be indexed
(anfs-adru2); a half-typed answer is the browser's, never the file's.

- `dsm ask <id> --question TEXT [--type t] [--options a,b]`, or `--from FILE` (a list of
  `{prompt, kind, options}`, or `{questions: [...]}`): a round; prints the ids and the item's link.
- `dsm answer <id> <Q> [value] [--note TEXT] [--discuss | --withdraw]`: the value checked
  against the question (multi a comma list, `-` none; a value starting with `-` after `--`).
- `dsm wait <id> [--answered all|any] [--timeout S]`: for the questions open when it starts;
  exit 0 when all (or any) are no longer open, 1 at the timeout; woken by the item's
  `question.*` events, any `source.pulled`, and the file changing. Built to run in the background.
- `dsm question list [id] [--state s,...]`: `QUESTION ITEM STATE TYPE ANSWER PROMPT`, the oldest asked
  first; `--json` a row per question (record_id, title, item_state, unit, url, file, round, id,
  prompt, kind, options, state, value, note, asked_by, session_id, asked_at, answered_by,
  answered_at).
- The ui: the answer panel beside the item's document (a form per question, saved one at a time),
  and the inbox `/questions` (every project's open questions; the rail's count, Home).

**[lint: qa]** the file is YAML, `type: qa`, `record_id:` its file's id and an item; `rounds` a list,
each with its `round`, `asked_by`, `asked_at` and questions; each question has an id
`Q<n>` unique in the file, a prompt, a kind and a state of the sets above, options exactly as its
type needs; open has no value, answered has one, and anything not open has `answered_by` and
`answered_at`; a value is of its kind (an option, a list of options, true/false, a string).

### 2.11 References across stores (format 2.2)

A reference names a record of any document store on the machine (2.6: dsm store list), as a
foreign key across databases names a row: a store and an id (anfs-ici0c, "References across
stores"). There are no wiki-style links or embeds: front matter, ids in prose, and plain Markdown
links.

- **The canonical form** is a map, `{store_id: <store id>, record_id: <item id or doc path>}`: the store's id
  is its `store.yml`'s `id:` (the one that names its index; its wsm repository id, `rws/docs`, is read too),
  the id an item's id, a unit's id, or a document's path from the store's root. It is what a key
  holding a reference to another store takes (a notice's `document`, 2.12).
- **`refs:`** is the list of an item's, a unit's or a document's references, in front matter. An
  entry is the map, `<store id>:<id>` (the same, one string), or an id alone (found through the
  stores, as in prose):

  ```yaml
  refs:
    - {store_id: j5ftceiysh, record_id: rws-b1b1}   # canonical
    - store_id: j5ftceiysh                          # the same map, as a block
      record_id: notes/pricing.md
    - j5ftceiysh:rws-x1y2                   # the same, one string
    - k3j5x9q2ab                            # the store that has it
  ```

- **In prose**, an id alone (`k3j5x9q2ab`, `lgat-x1y2`) is a reference when a store has it: it
  resolves through every store on the machine, this store first, then those above, then the others.
  A bare word is read as an id only when it cannot be a word of English: the engine's ten
  characters with a digit and a letter among them (`k3j5x9q2ab`, never `background`), or an old
  `<prefix>-<hash>` whose prefix is a store's on the machine (`lgat-x1y2`, never `self-hosted`);
  the index keeps each as a link whichever store has it, and reads the links again when the
  machine's prefixes change, so a store cloned later finds its backlinks. An id of the engine's
  with no digit in it is a reference in prose when qualified or linked. When two stores have it (an id given before, a prefix two stores shared), the id is
  qualified, `<store id>:<id>` (`j5ftceiysh:rws-x1y2`), or linked. A word that only looks like an
  id (no store has it, a path, inside a fenced block) is no reference.
- **A Markdown link** to an item's file (`[x](../items/rws-x1y2-slug.md)`, a relative path; into
  another store's clone too) is a reference to that item.
- **Backlinks are computed, never written**: dsm's index of each store (anfs-adru2) records the
  references its files make (the `links` table: path, line, via `refs` / `prose` / `link`,
  `store_id` as written, `target_id`), and a reader ATTACHes every store's index to find what names
  a record. `refs` is a list of references, so it keeps its name: one reference alone would be a
  `<singular>_id` field, a list of them across stores is this array of maps (anfs-gzh5w Q7).
- `dsm show <id>` reads an id of any store on the machine (through the stores' indexes: the
  stores above first, then the others) and `<store id>:<id>`; an id found in two stores warns and names the
  other. Its `refs` (what the record names: `id, type, store, store_id, repo, path, title, state,
  via, resolved, ambiguous, url`) and `backlinks` (what names it, from every store: `id, type,
  store, store_id, repo, path, title, state, via, url`), the ui's item page its References section.

**[lint: xref]** a `refs:` entry is a reference (error) and resolves: its store is here (else a
warning: it may be cloned elsewhere) and has the id (error); a bare entry is a store's (error);
an entry holding a name or an address instead of the id (error); a qualified id in prose resolves
(as an entry does); a bare id two stores have is a warning (qualify it). `refs` is a field of items, units and documents ([lint: field]).

### 2.12 The register: notices (format 2.3)

What the organisation is expected to know is announced, not promoted into a shared store: a space
posts a **notice** to the **register**, read in order like the Federal Register, and what of it
is **in force** is what a newcomer reads first (anfs-ici0c, "Announcements instead of promotion",
"The register"; anfs-zil8n).

- **Where.** A space's register is its space.yml's `dsm.stores.register`, found up the tree
  (none declared anywhere: the top's document store). The register is a document store dsm reads
  (`dsm store list`); its notices are files of its own, `records/<id>.yml`, ids the store engine's
  (2.4), written only by `dsm notice`. A store that is no register has no notice.
- **Who asks.** Every `dsm notice` command acts for an asking space: `--space`, else the space of
  `--store`'s store, else the space the current directory is in. It is the poster, the responder,
  and the one a list is read for (its role, its status, what it may see).
- **Self-contained.** A notice says what it means without its document: a title and a summary
  (markdown) enough to act on, who owes what and by when; `document` points at the canonical one,
  `{store_id, record_id}` (2.11), for those who can read that store.

```yaml
# A notice of the register (FORMAT.md 2.12). Written by dsm notice ...: not by hand.
type: notice
id: q7f2m0x4ka                 # the store engine's (2.4); the file is records/<id>.yml
title: Brand guideline v2
summary: Use the new logo from 1 February.   # markdown
poster_id: org/marketing       # the posting space (Accountable)
posted_at: "2027-01-05T20:00:00+08:00"
posted_by: human:rj            # ANFS_ACTOR, else human:<user>
state: proposed                # as written: proposed | final | withdrawn
document: {store_id: m1m2m3m4m5, record_id: mkt-br4n}  # MAY: the canonical document (2.11)
audience: all                  # all (the default), or a list of spaces
responsible_ids: [org/tech]    # RACI, each role a list of spaces, a space in one role only: must act
                               # (an item of theirs whose refs: names the notice)
accountable_ids: [org/marketing]   # the poster
consulted_ids: [org/product]   # must respond
informed_ids: []               # told; nothing owed
comments_due_on: "2027-01-20"  # MAY: a proposal's comment period, through that day
superseded_id: org-a1b2        # MAY: the notice this one replaces
expires_on: "2027-12-31"       # MAY: in force through that day
final_at: "..."                # when a proposal was made final (dsm notice finalize)
withdrawn_at: "..."            # withdrawn only: when, who, the space, why
withdrawn_by: human:rj
withdrawn_space_id: org/marketing
withdrawn_reason: "..."
```

- **States.** Written: `proposed` (`--comment-by` or `--proposed`), `final` (the default, or
  `dsm notice finalize`), `withdrawn` (`dsm notice withdraw`). Read: `superseded` (a final
  notice names it in `superseded_id`; a withdrawn or proposed successor does not, so withdrawing v2
  puts v1 back in force), `expired` (the day after `expires_on`). Withdrawn wins over superseded,
  superseded over expired.
- **In force**: the state is final (not withdrawn, superseded or expired) and the notice is visible
  to the asking space: the audience is all, it is the poster, or it, a space above it or a space
  below it is named in the audience or the RACI.
- **Responses** are a Q&A sidecar (2.10's shape), `records/<id>.qa.yml` (`record_id:` the notice's
  id), written at posting when the notice names Responsible or Consulted spaces: one `bool`
  question per such space, with `space_id` and `role` (keys of its own beside 2.10's). `dsm notice respond`
  answers the asking space's question (or `--question Q<n>`): `--ack yes|no`, `--comment TEXT` (the
  note), `--discuss`; the ui's answer panel on the notice's page is it. A response is one commit of
  the sidecar with `Dsm-Item: <notice id>`.
- **Each addressed space's status is computed, never kept**: Responsible `done` (an item naming
  the notice in its `refs:`, in that space's document store, is done), `acting` (one is draft or
  ready), `commented` (a note, or sent to discuss), `acknowledged`, else `pending`; Consulted
  `commented`, `acknowledged`, `pending`; Informed and Accountable none. The items are the index's
  `links` (2.11), every store's ATTACHed: who has not acted is a space with no such row.
- **Who may post.** Anyone may inform: any space may post to the whole organisation, and name
  spaces Informed. Naming a space Responsible or Consulted needs authority over it: the poster
  is that space or above it, or the space's space.yml, or one above it, grants the poster (or a
  space above the poster) `dsm.notices.demand: [<space>...]`, or `[all]`. Otherwise the
  post is refused, naming the spaces. Making final and withdrawing are the poster's, or a
  space's above it. A final notice is held while its comment period is open and a Consulted space
  has not responded.
- **Commits and events.** Each write is one commit in the register (the notice and, at posting, its
  sidecar) with `Dsm-Item: <notice id>`; then an event in the register's space (anfs event:
  `notice.posted`, `notice.responded`, `notice.final`, `notice.withdrawn`; the subject the id).
- The command line: `dsm notice post|list|show|respond|final|withdraw` (`dsm help
  notices`). `list` is the register as posted, oldest first (`NOTICE STATE DATE POSTED_BY ROLE
  STATUS TITLE`; `--in-force`); `show` one notice, its statuses, its responses and what names it.
  A session brief (a workflow layer's) names `dsm notice list --in-force`; the orient skill reads
  it first. `dsm search` finds notices (type `notice`); `dsm show <id>` and `refs:` resolve them
  (2.11). The ui: the Register page (`/register`), a notice's page with its RACI and the answer
  panel, the rail's count and Home's "Notices for you".

**[lint: notice]** a notice is `records/<id>.yml`, its responses `<id>.qa.yml`; a notice is YAML, `type:
notice`, `id:` its file's and of the id's grammar (2.4), with `title`, `summary`, `poster_id` (a space
id), `posted_at` and a written `state`; `audience` all or spaces; the four roles'
`responsible_ids`, `accountable_ids`, `consulted_ids` and `informed_ids` each a list of spaces,
`accountable_ids` the poster; `comments_due_on` and `expires_on` dates; `superseded_id` a notice of
this register, not itself; `document` a `{store_id, record_id}` that resolves (a store not here: a
warning); a withdrawn notice has `withdrawn_at`. A sidecar belongs to a notice and is 2.10's shape
(`[lint: qa]`'s checks, `record_id:` the notice).

### 2.13 Glossaries (format 2.5)

A store's words are written down for the people who read them, one glossary per audience, each
term in one of them only:

- **The developers' glossary** is the store's `GLOSSARY.md`, at its root (type `glossary`, one a
  store): the words of the store's own work, its internals and its format, each with where it was
  settled and its old names. A word a consumer meets is not defined here: it links the consumers'
  glossary.
- **The consumers' glossary** is a page of the user docs of a repository the store counts (its
  tree, 2.6): `docs/concepts/glossary.md`, or the path the store's `glossary.consumers` names. The
  words a person using what the store's space makes meets in its docs, its commands and its ui;
  no history, no item ids (a consumers' page has none).
- A store with no user docs yet keeps one glossary, `GLOSSARY.md`, and moves its consumers'
  terms out when it has them. A child space's store holds only the terms that differ from its
  organisation's, read on top of them (2.6, read up the tree).

The shape, the same in both (upstream: Matt Pocock's `domain-modeling`, MIT):

```md
# Glossary

For <who reads it>: one or two lines.

## <a group of terms>

### <term>

<What it is, in one or two sentences: never what it does, never how it is built.>

- Avoid: <the words not to use for it, comma-separated>
- Old names: <what it was called, developers' only>
- Decided: <where it was settled: an item's id, units/<unit>.md#d<n>, an ADR; developers' only>
- See: <the page that explains it, a link>
```

- One word per concept, the others under `Avoid`. Only the project's own words, never general
  programming ones. A glossary and nothing else: the why stays in the decision it names.
- A term is settled by a person: an agent proposes it (a question, 2.10) and writes it once it is
  answered, in the commit of the item that settled it.
- **[lint: glossary]** in each glossary: a term is defined once (error), and in one glossary only
  (error); it has a definition (error) of at most two sentences (warning) and nothing but its
  fields after it (warning); an avoided word is never a term of either glossary (error); a
  `Decided` link, path or id of the store resolves (error: a unit's `### D<n>.` too), a `See` link
  resolves from the glossary's directory (error); a consumers' term has no `Decided` and no `Old
  names` (warning). Fenced code is not read.
- **[lint: vocabulary]** a word either glossary avoids (whole words, any case, a plural `s`
  too), in an open item, a unit, a standard or a guide of the store, or a page of a consumers'
  docs (the directory its glossary is in, `docs/` for the default path): outside code, links,
  quotes, quoted blocks and front matter. Done and dropped items are history, as for [retired]: the
  items and their states are the items' tool's (`list:`, wim's `list --json`), their categories its
  type's (2.4); with no tool to ask, every item is read.
  Its severity is `glossary.vocabulary` (2.6): `warning` by default, `info` (an `ok` row, listed
  by `dsm validate -a` and in `--json`, never an exit) or `off`.

## 3. Decisions

- In a unit, under `## Decisions`: `### D<n>. <title>`, n allocated as the highest + 1 and never
  reused, then a first line `*Decided YYYY-MM-DD by <actor>[ with <actor>][; supersedes D<m>].*`.
  **[lint: decisions]** the numbers are unique and increase; a superseded D<m> exists. Link one as
  `units/records.md#d20`, or by its id (a part's, under its heading: `<!-- id: <id> -->`, 2.4; the
  units' tool gives it as `part_id`). Decisions numbered in a list before format 2 stay as they
  are, their id at their line's end (`1. **Title** ... <!-- id: <id> -->`).
- An ADR when a decision crosses units, layers or projects: `records/<id>-<prefix>-NNN-<slug>.md`,
  MADR 4, a document of kind `adr` (2.9: its front matter, its lifecycle, frozen once accepted).
  `dsm document create --kind adr` numbers it. A project whose ADRs are numbered otherwise
  (`<id>-0008-sessions.md`, cited as "ADR 0008") says so: `docs.adr.pattern` in its `store.yml` (2.6).
- `dsm decision list` lists the ADRs and `dsm document list --kind decision` the units' decisions, each newest
  first.

## 4. Markers: exactly three

A marker is bold text ending in a colon at the start of a line or a list item, in an item or a
unit. These three, and nothing else:

| Marker | Meaning | Agrees with |
|---|---|---|
| `**Needs the person:**` | a step only the person can take, then the step | `needs: person` on an item that is not done **[lint: needs]**, both ways |
| `**Waiting on:**` | a wait on something outside the store's items, in words (a person, a release, another team) | an item it names is in `blocked_by_ids` **[lint: waiting]**: an item waited on is a field, not words |
| `**Decided:**` | a one-line decision in a log or an item | a unit's decision uses 3 instead |

- **[lint: marker]** any other `**Label:**` at a line's start in an item or a unit (warning).
- **[lint: retired]** in an item that is not `done` or `dropped`: `**Done**`, `**Done:**`, and
  struck-through text `~~...~~` (warning). Done is `state`. A done item's body is history and is
  not checked.

## 5. ROADMAP and DELIVERABLE

- `ROADMAP.md`: the order. `## Now`, `## Next`, `## Later`, each a list whose entries begin with a
  link to an item or a unit and give one line of why. No done lines, no commit hashes.
- `DELIVERABLE.md`: the milestone table: `#` (`M<n>`), `Milestone`, `Done when`, `Units`,
  `Status` (the person's assessment, in words). A report may show the derived status beside
  it. Its milestones are epics (2.2) written by hand: they fold into epics when the epic's
  record is built (anfs-e1zqi), and DELIVERABLE.md goes.

## 6. Compatibility (adapters come later, per tool, when one is adopted)

Format 2 holds the data of the tools below, so `dsm export|import <tool>` is a mapping when a
tool is adopted (an item of anfs's docs, kind idea). None is built.

**The decision** (anfs-ha6fp, 2026-12-19, the person): compatibility is a rule of the format, not
code. No adapter is built until a project here adopts one of these tools (a unit's decision 17;
anfs-941c and anfs-9lut stay ideas): Backlog.md broke its format the day it was reviewed (2.0) and
beads' JSON changes shape at 2.0, so an adapter now is maintenance with no user. If one is ever
wanted, **beads export comes first**: beads syncs Linear, GitHub, GitLab, Jira, Notion and Azure
DevOps both ways itself, so one export reaches all of them. **Linear is watched only**: no direct
integration (it is an agent platform of its own now: Linear Code, Workbench, Documents). What a
tool adds is checked against this table when a project brings it.

| Format 2 | beads (1.4) | spec-kit (1.5) | Backlog.md (2.0) | Linear | OKF (0.3) |
|---|---|---|---|---|---|
| a source | a `.beads` database (a rig) | a repo's `.specify/` and `specs/` | a project's `backlog/` (a workspace holds several: a store each) | a team | a bundle |
| unit | a label | | a label | Project | a directory of concepts |
| epic, child epic (2.2: no record yet) | an epic (`parent-child`) | | a milestone (`backlog/milestones/m-<n> - <title>.md`) | initiative | |
| item, its id `anfs-7k3q` | issue, the same id (`<prefix>-<base36 hash>`) | `specs/NNN-feature/` (a plan item) | `backlog/tasks/` task (`BACK-<n>`, a counter: ours as its id) | Issue (the id as external id) | a concept file; its path is its id |
| `kind` plan, bug, idea, task | `issue_type` feature, bug, feature + label `idea`, task; theirs `story` a plan, `spike` an idea, `decision` a document, `gate`, `message`, `molecule` skipped | a plan is a feature | `type` | issue type or label | `type: item` |
| `state` draft, ready, done, dropped | `status` deferred, open, closed, closed + label `dropped`; `in_progress`, `blocked`, `pinned`, `hooked` read as progress or ignored | `**Status**: Draft` in spec.md | `status` To Do (draft: `backlog/drafts/`), To Do, Done (`backlog/completed/`), archived (`backlog/archive/`: dropped) | Backlog, Todo, Done, Canceled | `status` draft, stable, -, deprecated |
| progress (7) | `in_progress` while active | | In Progress; `workflow_history`, `field_updated_at`, `modified_files` (ours from git: dropped on import) | started (from activity) | |
| `blocked_by_ids` | `blocks` dependencies (its other edge types, `related`, `discovered-from`, `supersedes`, ..., lost one way); `external:<project>:<capability>` across rigs | phase order in tasks.md | `dependencies` | blocked-by relations | links |
| blocked, the ready queue (7.1, derived) | `bd ready`, `bd blocked`, `bd graph` (its layers) | | `--ready`, `task flow` (step: our depth; `downstreamCount`: our unblocks) | the blocked flag | |
| `needs: person` | `assignee` the person, or a `human` gate | | `assignee`; its "Waiting for you" inbox | assignee (the agent as delegate) | |
| `priority`, `tags` (no assignee: format 3) | `priority` 0-4, `assignee` (claims: `--claim`, leases with `--ttl`), `labels` | P1, P2 of a user story | `priority` high/medium/low, `assignee` (`--take-over`), `labels` | priority, assignee, labels | `tags` |
| `refs` (2.11) | | | `references` | | links |
| `created_at`, `closed_at` | `created_at`, `closed_at` | `**Created**` | `created_date`, `updated_date` | created, completed | none (`generated.at` is the last change) |
| `## Spec` | `description`, `acceptance_criteria` | `spec.md` | `## Description`, `## Acceptance Criteria` (between `<!-- SECTION:...:BEGIN -->` markers) | description | the body |
| `## Plan` | `design` | `plan.md`, `research.md`, `data-model.md`, `contracts/` | `## Implementation Plan` | description | |
| `## Tasks` | child issues `anfs-7k3q.1` | `tasks.md` (`T001 [P] [US1]`) | `## Definition of Done`, `subtasks` | sub-issues | |
| `## Log`, `.log.md` | comments, `notes` | | `## Implementation Notes`, `## Final Summary`, `## Comments` | comments | `log.md` (date headings) |
| questions (2.10: `items/<id>.qa.yml`) | a `human` gate | `clarify` (in chat) | `## Questions & answers` in the body (text: ours of `bool`, `select`, `multi` go back as text); `promote-answer` (an answer to an ADR) | elicitation | |
| a unit's `### D<n>.`, `adr/` | `decision` issues | | `backlog/decisions/` (Context, Decision, Consequences, Alternatives) | project documents | concepts |
| notes/ | | | `backlog/docs/` | Documents | concepts |
| AGENTS.md, the project's principles | | `.specify/memory/constitution.md` | AGENTS.md's and CLAUDE.md's managed block (`backlog agent-instructions`) | | |
| DELIVERABLE milestones (epics, 2.2) | `milestone` issues | | milestones | initiatives, milestones | |
| `generated`, `verified` | | | | | the same fields |
| front matter's own keys | | | | | `x-<producer>-<name>` (2.9.2; ours bare: 6.1) |

What changed since 2026-12-15 (anfs-ha6fp's research, read 2026-12-19): **Backlog.md 2.0** (a
breaking release) dropped its MCP server for the CLI and `agent-instructions`, made a project a
folder of a multi-repo workspace (the old `project:` field a label), added `completed/` beside
`archive/`, `references`, `modified_files`, `type`, `workflow_history`, `field_updated_at`, the
SECTION markers, a Q&A inbox (`task ask`, `answer`, `promote-answer`), Dependency Flow and
`--ready`, and JSON schema 2. **beads 1.4** added claim leases, a JSON envelope (the default at
2.0), two-way sync with six trackers, and the statuses and types above. **Spec Kit 1.5**'s files
are unchanged; it reaches trackers through extensions (Linear and Jira mirrors). **GitHub** issue
dependencies are generally available (`blockedBy`, `blocking`). **OKF** is still v0.3.

Sources: beads, [README](https://github.com/gastownhall/beads),
[docs/core-concepts](https://github.com/gastownhall/beads/tree/main/docs/core-concepts) and its
CHANGELOG (1.4.0, 2026-12-10); spec-kit, [README](https://github.com/github/spec-kit) and its
[templates](https://github.com/github/spec-kit/tree/main/templates) (1.5.1); Backlog.md,
[README](https://github.com/MrLesk/Backlog.md), MIGRATING-TO-2.0.md,
[serializer.ts](https://github.com/MrLesk/Backlog.md/blob/main/src/markdown/serializer.ts),
[structured-sections.ts](https://github.com/MrLesk/Backlog.md/blob/main/src/markdown/structured-sections.ts)
and src/core/task-flow.ts (2.0.0); GitHub,
[issue dependencies](https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/creating-issue-dependencies);
OKF v0.3 ([SPEC.md](https://github.com/open-knowledge-format/open-knowledge-format/blob/main/SPEC.md)).
Read 2026-12-15, again 2026-12-19 (anfs-io/docs `items/anfs-ha6fp-*.research.md`).

### 6.1 Departures from OKF

A format 3 store is a conformant OKF v0.3 bundle (every front matter a YAML map; `index.md` and
`log.md` in their shapes, 1, 2.5), and it keeps OKF's meaning where OKF has a field: `type`,
`generated: {by, at}` with `at` the last meaningful change, `verified: [{by, at}]`, `status`,
`superseded_by`, `tags` and the `x-` prefix, by OKF's names and shapes (the standard's first rule;
the OKF evaluation, anfs-gzh5w's research). What departs, on purpose, each read by an OKF consumer
as OKF's rules say:

- **An ADR's status** is MADR's (`accepted`, `proposed`, `superseded`), outside OKF's vocabulary:
  an OKF consumer reads an accepted ADR as not current knowledge.
- **An item's `state`** (`draft`, `ready`, `done`, `dropped`) is work, not OKF's `status`: a done
  or dropped item reads as current knowledge to OKF.
- **Our own keys are bare** (`unit_id`, `blocked_by_ids`, `kind`, `state`, `needs`, `name`), not
  `x-anfs-<name>` as OKF SHOULDs: they are the format's, and extension keys to OKF.
- **`decision_makers`** is MADR 4's `decision-makers`, snake_cased by the standard.
- **No per-directory `index.md`**: only the root's (1), the store's lists being dsm's and wim's
  commands and the ui (a committed generated index is a collision hot spot).
- **Actors** in older files are bare `claude-code`, without OKF's `<producer>/<version>`; they
  stay as history, and new ones take OKF's form (2.1).

## 7. Progress, derived

| What | From |
|---|---|
| *merged* | commits with the trailer `Dsm-Item: <id>` on a code repo's default branch, or listed for it in the store's commits' map |
| *active* | a local branch whose name holds the id (`anfs-7k3q-cloud-init`, `work/anfs-7k3q`), or trailered commits on a branch not merged into the default |
| *done* | `state: done`; **[lint: unmerged]** error when its trailered commits are on a branch not merged into the default ("done but not merged") |
| a unit's progress | its items, counted by state and by derived progress |
| waits on the person | `needs: person` on an item that is not done or dropped, with its marker's line |

- **The code repos** are the item's `repo_names` (by label: a clone's directory name), else the store's
  repos: its space's tree, its `source:` entries too (2.6), never the store itself. Progress is read from
  them only: the commit that writes an item's own file (which carries its trailer) is never its
  progress, nor is a branch of the source (anfs-ay5g).
- **Trailers** on every commit of an item, in every repo, the docs included: `Dsm-Item: <id>`.
  A catalog's row is named by its slug, `Dsm-Item: <unit>#<slug>` (2.7): it counts for the
  row's item when the row names one, else for the row. Branch
  names are not read for slugs: a topic branch carries several rows; the trailers say which.
  Write them in one block at the end of the message (`git commit --trailer`), where git reads
  them. dsm reads a trailer in any *trailer paragraph*: a paragraph after the subject whose
  every line is `Key: value` (a line starting with a blank continues the one above), so a
  `Dsm-Item:` set apart from `Co-Authored-By:` by a blank line still counts, and one in a
  sentence or a paragraph of prose never does (`lib/anfs/tools/dsm/trailers.awk`). `dsm git check
  commit-msg` (the hook runner calls it) refuses a commit whose `Dsm-Item:` is in a paragraph
  above the last, in a repo a store counts, and warns of one with none. The index keeps every
  trailer of each commit (key, value, whether in the last paragraph): `dsm git history ls
  --trailer KEY[=VALUE]` reads them.
- **The commits' map**, `commits-map.tsv` beside `store.yml`: the commits made before dsm, under the old trailer
  (`Chorus-Item:`), each named once for its item, so they keep counting. `dsm migrate` writes it:
  two `#` header lines, then `<full sha>` TAB `<ref>` a line, sorted, one line per commit and ref;
  never edited by hand. dsm reads only `Dsm-Item:` and the map. Running `dsm migrate` again adds
  the commits made since with the old trailer (by a host not updated yet) and changes nothing else.
- Commits from before format 2 carry no trailer. A report groups them by an id in the message
  or an item's path; such a group is `inferred: true`.

### 7.1 Blocked, the ready queue, the graph (format 2.4), derived

Like progress, what `blocked_by_ids` means for an item is derived at every read and never written
(anfs-rbv2c; beads' `bd ready`, Backlog.md's `--ready` and Flow). `state: ready` stays intent
("specified, may start"); whether it *can* start is this.

- **Open** is a state of the open or active category (`draft`, `ready`; a store's own by its
  `quire.yml`). A `blocked_by_ids` entry is **satisfied** when the item it names is in a state of
  the done or dropped category (`done`, `dropped`). An entry that names no item, a bare id found in several stores, and an
  entry of a store not on this machine are **never satisfied** (unknown is not done).
- **`blocks`**: the inverse, the items whose `blocked_by_ids` names it. **`blocked`**: an open
  item with an unsatisfied entry. Which entries are open is a filter of `blocked_by_ids` by their
  states (`dsm item show` says each entry's), never a field of its own.
- **`depth`** (an open item's): the longest chain of open items before it; 0 when none (it can
  start, if ready); an unsatisfied entry of another store, or a missing one, counts as one step.
  **`unblocks_count`** (an open item's): how many open items of its store wait on it, directly or through
  others. A closed item has neither. Nothing is weighed by duration: dsm has no estimates.
- **Another store's entry** is read from that store's clone (2.11's resolution): `<store id>:<id>`,
  or an id another store alone has; `dsm item update <id> blocked_by_ids=...` writes it so, and
  refuses one that names nothing here or is ambiguous.
- `dsm item list` and `dsm item show --json` have `blocked_by_ids`, `blocks`, `blocked`, `depth`,
  `unblocks_count`; `dsm item list --blocked-by <id>` the items it blocks; `dsm item list --unblocked` is the
  ready queue (ready and not blocked, by priority, then unblocks, then the
  oldest); `dsm item graph show [<id>|--unit u] [--format mermaid]` the graph as layers
  (layer 0 can start; a layer's items may run side by side) or a Mermaid flowchart; the ui's List,
  Board (a Blocked column: Ready is what can start), an item's and a unit's pages.

**[lint: cycle]** a loop of `blocked_by_ids` edges among the store's items, whatever their states (error,
once per loop, on its first item); `dsm item update` refuses to write one. **[lint: blocked-by]** a `done`
item whose `blocked_by_ids` holds an entry not satisfied (warning: it was closed before what it waited on).
**[lint: ref]** an entry of another store: its store not on this machine, or the id in several
stores, is a warning (it reads as blocked); an id no store has is an error.

## 8. Links

**[lint: link]** a relative Markdown link (`[x](path)`) and a backticked path that starts with
`items/` or `units/`, in any document of the source but the reports (`reports/`) and `MIGRATION.md`, resolves to
a file or directory (an `#anchor` and a trailing `/` are allowed). Link an item by its path; its
id is the stable part, so a title change that renames the slug is a rename the linter refuses.

## 9. Working

- Commit only your paths: `git add -- <new files>` then `git commit --only -m "..." -- <paths>`;
  never `-a`, never a commit of the whole index.
- An item's state, kind and fields change through wim where it can: `dsm item update <id>
  state=<state> [--note]` (`closed_at` and a `## Log` line; typed `dsm item set` too), `dsm item update <id>
  priority|unit_id|blocked_by_ids|name|tags=<value>` (a field by its name; several in one), `dsm item update <id> kind=plan` (a plan, its
  sections added; `<unit>#<slug>`: a catalog's row made an item), `dsm item update <id> verified=true` (the person's
  review), each one commit of the item (and the units whose list changed) with its trailer.
- New work, a finding or a bug is a new item: `dsm item create --kind idea --unit <unit> "<title>"`
  allocates the id. Never append to another agent's item to add work.
- A shared file (a unit's decisions, ROADMAP) is changed in one small commit, at once.
- `dsm validate` and `dsm validate` before committing docs; `dsm document render` after adding or
  closing items.

## 10. Checks (`dsm validate`, `dsm validate`)

`dsm validate [dir]` (`dsm validate`, the validate group's default: the current project's
source, `--store` or `--space`'s). A row per finding, the validate group's: `THING RULE STATUS
DETAIL`, THING the file; `--json` an array of `{thing, rule, status, detail, file, line, field,
fix, tool}`. STATUS is `fail` for an error, `warn` for a warning, `ok` for an `info` and for a
clean store's one row (its format and counts). On a terminal the rows not ok (`-a`: every one),
the counts and `next:`. Exit 0 with no fail, 1 with one (`--strict`: a warn too). The rules:
`frontmatter`, `type`, `id`,
`required`, `enum`, `field`, `title`, `ref`, `attachment`, `path`, `renamed`, `needs`, `waiting`,
`marker`, `retired`, `link`, `name` (2.4), `reserved` (1), `xref` (2.11), `cycle` and `blocked-by` (7.1), `decisions`, `items-list`, `project` (`.anfs/store.yml`, 2.6), `migrate` (2.6), `adr`
(2.6), `features` (2.7), `tags` (2.8), `qa` (2.10), `notice` (2.12), `glossary` and `vocabulary`
(2.13), `unmerged` (the last only when the source is a store dsm finds: it reads the store's
repos); `info` is a severity a store may give a rule (2.13's vocabulary): an `ok` row;
in a 2.1 source, `doc-type`, `doc-required`, `frozen`, `superseded` and `untyped`, and `enum`,
`ref` and `field` over documents too (2.9.5). The work's rules are `dsm validate`'s (`dsm validate
[dir]`, the same rows and exits): each item's and unit's fields, `needs`, `waiting`, `cycle` and
`blocked-by`, `decisions`, `items-list`, `features`, `tags` and `unmerged`; `dsm validate` checks the
store's, the rest (its files, front matter, ids, names, links, refs, renames, documents, the
questions, the register, the glossaries, the settings).

`dsm item validate` and `dsm unit validate` (`[ref...]`, `--staged`: pre-commit's) check each
record's own rules alone, those no other file is needed for: `frontmatter`, `type`, `id` (its
pattern, its file's name), `required`, `title`, `enum` (kind, state), `field`. A commit of items or
units is refused on a fail among them (core's pre-commit); the rest are the store's.

## 11. Changes

- **5**, 2027-01-02 (beret 1z8u88k7lm): a store's schemas are its `store.yml`'s `schemas:`
  (2.6.1): the catalog's schemas by address, each with what the store adds to it; `quire.yml` is
  gone, its `item:` and `document:` under `schemas: anfs/item` and `anfs/document`, never a field
  (beret Q13: a store's `fields:` is an error; a field is a schema's). A store of
  format 4 is refused by every reader, naming `dsm migrate --to 5`, which moves it once, one commit
  of its `store.yml` (and its `quire.yml`, removed; the store clean; `--item` its trailer):
  `schemas:` from the kinds its records hold (each kind's schema in the catalog; `anfs/unit`
  when it holds units), a `quire.yml` holding `words:` or `fields:` refused, `format: "5"`. `dsm store create` makes a store
  in format 5 with `schemas: {anfs/unit: {}}` (and `--schemas`').
- **4**, 2027-01-02 (spigot 43zj1tmiuo, judge anfs-836z7): a store is a directory with `store.yml`
  at its root, its id (`id:`, was `.anfs/id`) and every setting (was `.anfs/store.yml`);
  `commits-map.tsv` beside it. Every record, item or document, is `records/<id>-<slug>.md`, its
  attachments beside it, its type and kind in its front matter (the kinds' directories, `items/`,
  `units/`, `reports/`, `adr/`, `standards/`, `guides/`, `notes/`, `releases/`, `context/`,
  `notices/`, are gone); a notice is `records/<id>.yml`, questions `records/<id>.qa.yml`. A typed
  file outside `records/` fails validate but the root's glossary, roadmap and deliverable. A
  directory with its own `store.yml` is a child store (1.1). The kinds register's `quire:` says
  which tool keeps a record. A store still in `.anfs/` is read for `dsm migrate` alone.
  The index's schema is 20: its records' tables are generated from the schemas (a table per type and per kind, every
  field a column, lists and maps in child tables, `x_keys`; no front matter kept as JSON;
  `created_at` and `updated_at` from git: dsm's README, The index).
  The index's schema is 21 (1o6wghg85q): every record of a kind the store's schemas declare is in
  `records` and its tables, a document too (dsm's README, The index).
  `dsm migrate --to 4` moves a 3.2 store once, one commit (its tree clean; `--item` its trailer):
  3.3's ids (below: a unit's, a standalone document's, a decision's), every record and its
  attachments and questions to `records/` (a file that starts with its id keeps its name, else
  `<id>-<slug>`), a notice to `records/<id>.yml`, `.anfs/id` and `.anfs/store.yml` made `store.yml`
  (`id:` first; `docs.<kind>.dir` dropped), `.anfs/commits-map.tsv` made `commits-map.tsv`, every
  reference rewritten (a Markdown link its new relative path, a path in prose or front matter its
  new path, a link to an emptied kind's directory `records/`; a title kept as written), and each
  moved record lacking `created_at:` given its first commit's date; `format: "4"`. A 3.1 store is
  moved to 3.2 first (`--to 3.2`). `dsm store create <space> [<repo>]` makes a store in format 4.
- **3.3**, 2027-01-01 (thistle anfs-mdzl4; spigot Q5: no store is written in it, its migration
  folded into `--to 4`'s): ids are opaque, the store engine's for every record
  (2.4): ten of `0-9a-z`, no prefix, unique across the stores, a record's store found through the
  stores' indexes (the prefix lookup is gone); one given before stays valid, never rewritten. A
  name is unique in its store across types; an address (`<org>/<space>/<type>/<name>`) is taken
  wherever an id is. Units, standalone documents and units' decisions get ids for the first time:
  a new unit is `units/<id>-<slug>.md` (`dsm record create --type units --name <name>`), a new
  standard, guide or note `<home>/<id>-<slug>.md` with `id:` and `name:` (an ADR, the glossary, a
  roadmap and a deliverable keep their files' names, and get `id:` and `name:`). `dsm migrate --to
  3.3` moves a 3.2 store once: each unit `id:` and `name:` (its old id), its file and attachments
  `units/<id>-<name>...`; each standalone document `id:` and `name:`, a standard's, a guide's and a
  note's file (and its directory) `<id>-<name>`; each decision its id's line; every reference to
  them the id (a Markdown link its new path); `format: "3.3"`, one commit. Until then a unit with
  no id is read by its name, said (an ok row; an error at 3.3). The index's schema is 19 (a document's
  `doc_id` and `name`); a bare id in prose (2.11's shapes) is a link whichever store has it.

- **3.2**, 2026-12-31 (okra anfs-blxeo; yardstick anfs-6blnc): a document is Quire's document
  (`type: document`, `kind: <its kind>`; Quire 3, cove anfs-cfjg3), its kinds, fields, lifecycles
  and capabilities read by dsm through core's reflection library (`lib/anfs/quire.sh`), none listed
  in dsm; Quire's document type gains the kinds `log` and `transcript` (the `raw` capability) and
  `created_at` required on its dated kinds. The commands say kind: `dsm document list --kind`, `dsm document
  create --kind`, `KIND` and `--json`'s `kind` (and a document's `documents` entries' `kind`;
  `dsm show <path>`'s `type` is `document`). `dsm record create` writes a kind's records with
  Quire's type and kind (a unit's `type: document`, `kind: unit`). `dsm migrate --to 3.2` moves a
  3.1 store's documents once (their `type: <kind>` line made `type: document`, `kind: <kind>`,
  nothing else), `format: "3.2"`, one commit; until then a document not moved is read as its kind,
  a warning (an error at 3.2). A store's units are wim's to move (`dsm migrate`).
- **3.1**, 2026-12-31 (garden anfs-ithec): a document of Quire 3's document type (`type: document`,
  `kind: <kind>`) is a document of its kind's type here (2.9.2's `type`): listed, shown, checked and
  written (`dsm document create --type <kind> --from`) as one. vrm writes a release's record so
  (`kind: release`); `vrm migrate` moves a store's written before (`type: release`), one commit. A
  store with no release record is unchanged.

- **3.1**, 2026-12-30 (sagebrush anfs-89xei): the store engine reads the declared places and
  fields (1): its record directories from the kinds register, a record's state, closing time and
  unit by its kind's `roles:`, a store by its `.anfs/store.yml`; the id grammar given out by `dsm
  index --json` too, wim and rsm reading it. `dsm migrate --to 3` is gone (every store is at 3.1): a
  store below 3 is refused, no migration named. No store changes.

- **3.1**, 2026-12-30 (walnut anfs-wzp7s; padlock anfs-60e8g Q2, Q8): a name is its item's for
  ever, open or closed, never reused (it was the active items' alone, reused once closed); once the
  words are spent, two joined by `-`, then three. The kind's `alias:` declares only its fields (no
  `unless:`, no `latest:`); dsm gives a word to an empty name field alone. A store's names two
  items had were renamed by hand (`dsm item update <id> name=`); a store with none is unchanged.
- **3.1**, 2026-12-30 (scholar anfs-9w5zq, cowboy anfs-stvz8): a report is no document: it is a
  record of rsm's kind `reports` (Quire's report type, `quire show report`), `reports/<id>-<slug>.md`,
  its id the store's (`dsm record create --type reports`), its fields rsm's, flat; the document
  type `report` is gone. A record of a kind dsm keeps outside `units/` and `items/` (its files:
  the kinds register's) is no document. A store's reports were moved by hand (scholar's
  migration); a store with none is unchanged.
- **3.1**, 2026-12-29 (anfs-2zt2u, hawk; seaside anfs-2ie2u Q4 and Q13): one word for the relation
  between items, in the data, the schema, the models, the SDK, the commands and the ui: **blocked
  by** and its inverse **blocks**. Renamed: an item's `after_ids` `blocked_by_ids`; the marker
  `**Blocked by:**` `**Waiting on:**` (4: a wait on something outside the items, in words), and
  its rule `blocked` `waiting`; `[lint: after]` `[lint: blocked-by]`. The derived list of the open
  entries (`--json`'s `blocked_by_ids` before 3.1) is gone: which are open is a filter by their
  states (7.1). The commands: `dsm item create --blocked-by`, `dsm item update <id> blocked_by_ids=`, `wim
  list --blocked-by` (was `--after-item`; `--after` stays the page's cursor). `dsm migrate --to
  3.1` moves a format 3 store once, by the name map's 3.1 rows (`format/names3.tsv`): the key, and
  the marker at a line's or a list item's start outside fenced code (the one body change a
  migration makes); `format: "3.1"`, one commit. A store below 3.1 is refused by every reader, the
  error naming its migration. An entry of another store stays `<store id>:<id>` in
  `blocked_by_ids` until its entries are split into the external field, `external_blocked_by`
  (seaside's Step A); no store had one. The field is declared since hearth (anfs-vpwr0: Quire's
  schema, 2.3's row), read by no tool yet.

- **3**, 2026-12-29 (anfs-gzh5w, acorn): one naming standard for front matter and dsm's index,
  Rails' conventions with OKF's fields as OKF names them (the docs store's `standards/naming.md`).
  Renamed: an item's `unit` `unit_id`, `after` `after_ids`, `created` and `closed` `created_at` and
  `closed_at` (datetimes now, quoted ISO 8601 with an offset), `repos` `repo_names`, `alias` (a list)
  `name` (one word); a document's `date` `created_at`, `unit` `unit_id`, `items` `item_ids`,
  `decisions` `decision_ids`, `supersedes` `superseded_ids`, `decision-makers` `decision_makers`;
  a reference's `{store, id}` `{store_id, record_id}` (its string form still read); a qa file's
  `item` `record_id`, a round's `asked_by: {harness, session}` `asked_by` and `session_id`, a
  question's `type` `kind`; a notice's `poster` `poster_id`, `raci` the four `<role>_ids`,
  `comment_by` `comments_due_on`, `supersedes` `superseded_id`, `expires` `expires_on`,
  `withdrawn` its four `withdrawn_*`, a response's `space` `space_id`. Dropped, kept in git only:
  an item's `report`, `issue`, `assignee` and `v1_status`, a unit's `milestones` and `v1_status`,
  the old names an item's `alias` held. Kept as OKF's: `type`, `generated`, `verified`, `tags`,
  `status`, `superseded_by`, `x-`. New: a root `index.md` (1), `[lint: reserved]`, `[lint: name]`
  (was `alias`), departures from OKF said (6.1). The commands' `--json` keys take the fields' names
  (`name`, `unit_id`, `after_ids`, `created_at`, `blocked_by_ids`, `unblocks_count`) and a list's
  NAME column; dsm's index is schema 18 on the same standard (`internal_metadata`,
  `record_changes`). `dsm migrate --to 3` moves a store once: it rewrites the front matter of
  every record, document, attachment, `.qa.yml` and notice by the one name map
  (`format/names3.tsv`, which the history indexer also reads), takes `created_at` and `closed_at`
  from git (the commit that added the file; the first that set it done or dropped), 14:00 local
  on the recorded day where git has none (its log counts them), rewrites `repo_names`' old labels to
  today's (`core` `kernel`, `stack` `extensions`), writes a root `index.md` when there is none, sets
  `format: "3"` and makes one commit per store; bodies stay byte for byte; a second run finds
  nothing and says so. A store below 3 is refused by every reader, the error naming `dsm migrate
  --to 3`: never a silent wrong read, never a reader of both names.

- **2.6**, 2026-12-24 (anfs-w6ker): aliases (2.4): `aka:` is `alias:`, the one field of an item's
  names, its word among them; every active item a word of dsm's list, unique among the active
  items, reused once closed; taken wherever an id is; `dsm list`'s ALIAS, `--json`'s `alias` and
  `aliases`, `dsm update alias=`, `dsm create --alias`, `[lint: alias]`. `aka:` is not read (an
  unknown field): `dsm migrate --to 2.6` ports it and gives the words (format: 2.6).

- **2.5**, 2026-12-24 (anfs-98gdy: space.yml by package): a space's stores and notices are its
  space.yml's `dsm:` block, `dsm: {stores: {docs, register}, notices: {demand}}` (was the
  top-level `stores:` and `notices:`; `wsm migrate` moves them), read through `wsm ls --json`'s
  `sections.dsm`. Nothing in a store changes.
- **2.5**, 2026-12-24 (anfs-860hm: dsm keeps the store, other tools use its commands): an item's
  `report:` is read as one of its `aka` (`dsm show r-...`, `dsm list --aka`); a new report's item
  has its id in `aka` only. The documents rsm, vrm and cxm write (`report`, `release`, `context`)
  are written through `dsm document create --type <t> --from -`, their front matter theirs as before;
  anfs bug's item through `dsm create --body - --aka <id> --commit`, its close and notes through
  `dsm update` and `dsm log create`. Nothing in a store changes.
- **2.5**, 2026-12-23 (anfs-ix0ql): glossaries (2.13): the builders' `GLOSSARY.md` (type
  `glossary`, `dsm document create --type glossary`), the consumers' in a repository of the tree
  (`glossary.consumers`), `[lint: glossary]`, `[lint: vocabulary]` (`glossary.vocabulary`; the
  `info` severity, `dsm lint --info`). Additive: a store without a glossary is unchanged.
- **2.5**, 2026-12-23 (anfs/cxm, anfs-rcld0): a space's context (type `context`, `context/`) is a
  document cxm writes; its fields beyond 2.9.2's are cxm's, and `[lint: field]` leaves them alone.
  Nothing in a store changes.
- **2.5**, 2026-12-21 (anfs/vrm, anfs-s1gc3): a release's record (type `release`, `releases/`) is a
  document vrm writes; its fields beyond 2.9.2's are vrm's, and `[lint: field]` leaves them alone.
  Nothing in a store changes.
- **2.5**, 2026-12-21 (anfs/rsm, anfs-esvxe): a report's (type `report`) fields beyond 2.9.2's are
  the fields of the tool that wrote it (rsm), and `[lint: field]` leaves them alone. Nothing in a
  store changes.
- **2.5**, 2026-12-20 (dsm 0.1.0, anfs-hgiui, anfs-4ysxi): the records are dsm's (anfs/dsm). A
  store's own settings are `.anfs/store.yml` (`prefix`, `format`, `planned`, `priorities`,
  `docs`), beside `.anfs/id`; the old settings file is read only until then, and `[lint: migrate]`
  says so. `format:` there replaces the README's format line. The trailer is `Dsm-Item:`; commits
  under the old trailer count through `.anfs/commits-map.tsv` (7). A unit's generated list sits
  between `dsm:items` comments (the old ones are read and rewritten by `dsm unit render`). Progress
  counts the tree and `stores.also` (2.6), which replaces the guard's list for it. A register-only
  store: a register with `notices/` and no items (2.6, 2.12). A store does one thing: run `dsm
  migrate <clone>` and commit what it writes (`.anfs/store.yml`, the map, the units' markers, and
  `stores.also` in its space's space.yml where the space has none).

- **2.4**, 2026-12-20 (before dsm: chorus 0.33.0, anfs-hgiui, anfs-pvkbg): a space.yml's own keys (2.6): the
  stores in `stores: {docs, register}` by repository name, the guard in `guard: {level, except,
  also}`, `notices:` at the top; a store's items count its tree and `guard.also`, the guard covers
  them but `guard.except`. The old shape (`role:`, `policy:`) is read for a while, linted (`wsm
  migrate`). `--project` is `--store`. Nothing in a source changes.

- **2.4**, 2026-12-19 (chorus 0.31.0, anfs-rbv2c): what `after` derives (7.1): `blocked`,
  `blocked_by`, `depth`, `unblocks`; `chorus next`, `chorus graph`, `list --unblocked`; `after`
  across stores (2.11's references; one not on this machine reads as blocked); `[lint: cycle]` and
  `[lint: after]`; FORMAT 6 refreshed for Backlog.md 2.0, beads 1.4, Spec Kit 1.5, GitHub issue
  dependencies and OKF's `x-<producer>-<name>`, and the decision: no adapter until a project
  adopts a tool, beads export first, Linear watched. Additive.

- **2.3**, 2026-12-19 (chorus 0.29.0, anfs-zil8n): the register (2.12): notices in
  `notices/<id>.yml` of the store a space's `register` role resolves to, their responses in
  `notices/<id>.qa.yml` (2.10's shape, a question per Responsible and Consulted space), RACI,
  computed states (superseded, expired) and statuses, in force, who may post
  (`policy.notices.demand`); `chorus notice`; `[lint: notice]`. Additive.

- **2.2**, 2026-12-19 (chorus 0.28.0, anfs-ivt4w): references across stores (2.11): the
  `{store, id}` shape, `refs:`, ids in prose resolved by prefix through every store on the machine
  (qualified, `<store id>:<id>`, when a prefix is several stores'), links to items' files;
  backlinks from the index (`links`); `chorus show` of any store's id, its `refs` and `backlinks`;
  `[lint: xref]`; a store whose prefix another has is named `<prefix>.<space>` (2.6). Additive.

- **2.1**, 2026-12-19 (chorus 0.27.0, anfs-hw0r8): read up the tree (2.6): the stores above a
  store (its parent spaces' docs) are read with it (`list --up`, `search`, `show` of their ids).
  Nothing in a source changes.

- **2.1**, 2026-12-19 (chorus 0.26.0, anfs-49apq): a source is a document store, a space's
  `role: docs` (2.6), found through wsm; what it governs is its space's tree and `policy.governs`,
  its guard `policy.guard`; `chorus.yml` keeps `prefix`, `report`, `planned`, `priorities`,
  `docs`; its id `.anfs/id`. `name`, `level` and `repos` are read for a while, linted; `chorus
  project` is `chorus store`.

- **2.1**, 2026-12-19 (chorus 0.24.0, anfs-nvjor): questions beside an item (2.10):
  `items/<id>.qa.yml`, `chorus ask`, `answer`, `wait`, `questions`, the `question.asked` and
  `question.answered` events, `[lint: qa]`. Additive: a source without a sidecar is unchanged.

- **2.1**, 2026-12-18 (chorus 0.20.0, anfs-xvz2x): links to the ui (2.9.7): `CHORUS_UI_URL`,
  `chorus show --url`, `url` in `--json`. Nothing in a source changes.
- **2.1**, 2026-12-18 (chorus 0.19.0, anfs-v19zc): documents (2.9): one class beside work, typed in
  front matter (`adr`, `standard`, `guide`, `research`, `review`, `findings`, `report`, `log`,
  `transcript`, `note`, `roadmap`, `deliverable`, and a project's own), `description`, `date`,
  `status` by type, relations (`unit`, `items`, `decisions`, `supersedes`) with their inverses
  derived; `standards/` a home; `chorus.yml`'s `docs:` (`adr:` its alias); `[lint: doc-type]`,
  `[lint: doc-required]`, `[lint: frozen]`, `[lint: superseded]`, `[lint: untyped]`; `chorus docs`,
  `chorus decisions`, `chorus show <path>`, `chorus new doc`, `chorus new item --attach`, `chorus
  migrate --to 2.1`; chorus report writes its front matter. Additive: opt in with `chorus-format:
  2.1`.
- **2**, 2026-12-16 (chorus 0.14.0, anfs-krnm): feature catalogs (2.7), rows addressed by slug
  (`<unit>#<slug>`, a trailer too), `chorus features`, `chorus promote <unit>#<slug>`; tags with a
  meaning (2.8: `area/`, `ref/`, `deferred`); `chorus.yml`'s `planned`, `priorities` and `adr`
  (2.6); `chorus verify`; `[lint: features]`, `[lint: tags]`, `[lint: adr]`. Converting a project
  that plans otherwise: chorus's CONVERTING.md.
- **2**, 2026-12-16: the project is defined by the source's `chorus.yml` (2.6), its repos by id;
  `[lint: project]`.
- **2** (2026-12-15): items replace plans' directories and BACKLOG.md; `state` replaces status
  sentences; progress from git; random ids; three markers; `chorus lint`; GitHub issue forms
  (6.1).
- **1**: `units/<unit>/NN-name/plan.md` and `log.md`, BACKLOG.md, status written by hand.
