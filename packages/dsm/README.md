# dsm — document store manager

A space's records and documents, kept as Markdown in a git repository and read by people and
agents alike. dsm keeps the store: the records' files, ids and names, documents, questions, the
register, search and the store's rules, and the work in it (beret, 1z8u88k7lm): the items and
units with their fields, workflow, log, progress and graph, one engine over the schemas'
capabilities (`commands/item*.sh`, `capabilities/*.sh`: workflow, log, sections, rollup, progress,
graph, index, part; no kind's name in the code).

A **document store** is the repository a space's `space.yml` names in `dsm.stores.docs`. It holds
**units** (`records/<id>-<slug>.md`, kind unit: a part of the project, its decisions, its feature catalog), **items**
(`records/<id>-<slug>.md`, type item: one file per piece of work, plan, bug, idea or task) and **documents**
(ADRs, standards, guides, research, notes), each typed in its front matter. Whether an item is
being worked on or merged is never written by hand: dsm reads it from git, from the trailer
`Dsm-Item: <id>` on the commits in the space's repositories. The rules are
[FORMAT.md](FORMAT.md) (format 2.5); `dsm validate` checks the store's, `dsm validate` the
work's.

dsm finds the stores on your machine through wsm: nothing is registered, and every host gets the
same stores from `git pull`. A store can read the stores above it (its parent spaces' docs), and
an item can name an item of any store (`<store id>:<id>`, or by its prefix).

## Install

```bash
ppm install anfs/dsm
```

sqlite3 (3.38 or later, with FTS5 and JSON) is required for the index; ppm installs it on Debian
and Fedora, and macOS has one. ripgrep (`rg`) is optional: `dsm search --grep`, and search with
the index off, use it.

## Commands

| Command | What it does |
| --- | --- |
| `dsm list [dir] [--kind k] [--where key=values...] [--keys k] [--up] [--at rev]` | The records of the types dsm keeps (every kind declared `store: dsm`: the items and units among them): `RECORD TYPE ALIAS TITLE`; `--json` every field, with what git says of each (`dsm record list`). The work's list, with its progress and what `after:` derives, is `dsm item list` |
| `dsm show <id\|name\|path> [--url]` | One record (by its id or its name: `falcon`) or document: its fields, its files, its documents, what it names and what names it (`dsm record show`); an item's progress and graph: `dsm item show` |
| `dsm document list [--kind k] [--unit u] [--status s]` | The store's documents: `DOCUMENT KIND DATE STATUS UNIT TITLE` |
| `dsm attachment show <path>` | One file of a record's attachment or a document's directory (an image a document links), inside the store only: its media type by its extension, its size (at most `ANFS_DSM_ATTACHMENT_MAX`), its bytes base64 in `--json` |
| `dsm decision list` | The ADRs, newest first (the units' decisions, `### D<n>.`: `dsm document list --kind decision`) |
| `dsm document create --kind adr\|standard\|guide\|glossary\|note "<title>"` | A new document (`type: document`, its kind: one of the store's schemas'; another schema's kind refused, naming `dsm schema add`) at its kind's home |
| `dsm document create --attach research\|review\|findings <id> ["<description>"]` | An attachment of a record, beside it (`<id>-<slug>.<kind>.md`); `--from <file>` writes the document given, its front matter merged; `-n`, `--replace`, `--commit` as a document's |
| `dsm record create\|update\|commit\|resolve` | The store layer a tool writes its records through (the item engine's too): a record placed, given its id and name by its kind's declaration; its front matter's values (`KEY=VALUE`, a list or map as JSON or YAML, written in dsm's one form, a reference a `{store_id, record_id}` map) and its body set; records committed with their `Dsm-Item:` trailers; references resolved across stores |
| `dsm item list [--unit u] [--state s] [--kind k] [--needs person] [--unblocked] [--blocked-by id] [--up]` | The items: `ITEM NAME KIND STATE PROGRESS UNIT TITLE` (progress from git; `--up` the stores above) |
| `dsm item show <id\|name>` | One item: its fields, progress, commits, documents, what blocks it and what it blocks |
| `dsm item create --kind k [--unit u] [--blocked-by id] [--from <unit>#<slug>] "<title>"` | A new item, one commit; its name given, its ui link printed |
| `dsm item update <id> <field>=<value>... [--note]` (typed `dsm item set`) | Fields changed in one commit; a state only by a move the store declares (store.yml `schemas:` `anfs/item` `moves:`), done refused while its commits are on an unmerged branch, `closed_at` set, a Log line |
| `dsm item close <id> [--drop] [--note]` | The item to its workflow's done state (`--drop`: dropped) |
| `dsm item log create <id> "<line>" [--more file]`, `dsm item graph show [id]`, `dsm item stats show` | An item's log line (one commit); the item graph; the store's statistics |
| `dsm document update <ref> <field>=<value>...`, `dsm document render` | A document's fields (a kind's own workflow: an ADR's status, a unit's state) in one commit; the units' generated lists of items |
| `dsm item validate`, `dsm unit validate [--staged]` | The work's own rules (the hook runner's on a commit of items or units); `dsm validate` runs them with the store's |
| `dsm search <words>` | Look for words in every store you see: `MATCH TYPE STORE SNIPPET`; every match unless `--limit` |
| `dsm count --store <store>... [--limit n]` | What waits on the person in many stores, in one call: per store the open questions and the notices owed, each a count (`count(*)` on its index) and its first rows, with the store's version (`src_head`, then a hash of what differs from it and of the repos' branches) and `indexed_at`; the ui's rail and Home read it (anfs-tfja3). The items waiting are `dsm count`'s |
| `dsm index [stats]` | Bring the store's index current; `stats`, what it holds |
| `dsm index validate [dir]` | The index against the store's files and schemas: every record of the schemas' kinds in it, no row without its file, each row's blob its file's (read only) |
| `dsm ask <id> --question TEXT [--kind k]` | Ask the person questions about a record, answered beside it in the ui (`dsm record ask`) |
| `dsm answer <id> <Q> [value]` | Answer one (the ui's answer panel writes through this too) |
| `dsm wait <id> [--answered all\|any] [--timeout S]` | Wait until a record's questions are answered |
| `dsm question list [id] [--state s]`, `dsm question show` | The open (or any) questions of the store or a record; one question |
| `dsm notice post\|list\|show\|respond\|finalize\|withdraw` | The register's notices: what the organisation is expected to know (FORMAT.md 2.12) |
| `dsm store list \| show` | The stores found here (`STORE SPACE KIND SOURCE REPOS`); one store |
| `dsm store path [store]`, `dsm store cd [store]` | A store's directory (its clone, `SOURCE`): the store by its name (`anfs`) or a space (`cnfs/technical`: the store it reads), none the current directory's; `cd` changes into it through the shell function core's shell init gives dsm (`_anfs_cd`) |
| `dsm validate [store] [dir] [-a] [--strict]` | Check a store against the format's store rules (its format, its records' files, ids, names and references, renames in git, the documents, the questions, the register, the glossaries, the settings), the validate group's rows: `THING RULE STATUS DETAIL` (THING the file; `file`, `line` in `--json`), an error `fail`, a warning `warn`, an info (a rule the store made info) `ok`, shown with `-a`; exit 0, 1 on a fail (`--strict`: a warn too). What an item's or a unit's fields mean is `dsm validate`'s |
| `dsm migrate [dir] --to 3.1 [-n] [--commit] [--item id]` | A format 3 store's `after_ids` `blocked_by_ids`, its `**Blocked by:**` markers `**Waiting on:**` (the name map's 3.1 rows, `format/names3.tsv`); one commit; a second run does nothing (`--to 3` is gone: anfs-89xei) |
| `dsm migrate [dir] --to 4 [-n] [--item id]` | A 3.2 store in format 4 (spigot 43zj1tmiuo Q5; FORMAT.md 11): `store.yml` at its root, every record in `records/<id>-<slug>.md` with its attachments, ids where a record had none, `created_at` where it had none (its first commit's), every reference and link rewritten; one commit (the tree clean), nothing written when a step fails; a 3.1 store goes `--to 3.2` first |
| `dsm migrate [dir] --to 5 [-n] [--item id]` | A 4 store in format 5 (beret 1z8u88k7lm; FORMAT.md 2.6.1, 11): its `store.yml`'s `schemas:` from the kinds its records hold (`anfs/unit` when it holds units), a `quire.yml`'s `item:` and `document:` moved under `schemas: anfs/item`, `anfs/document` and the file removed; one commit (the store clean) |
| `dsm schema list [--store s] \| show <address> [--kind k] [--store s] \| resolve <address>...` | The catalog's schemas (the `schemas` kind: `schemas/<name>/schema.yml` and `schema.json` in a source), a store's set (`--store`: each ok or missing, core, listed or depends), one schema's kinds and fields merged down what it builds on, the closure of addresses in dependency order (core's `anfs_resolve`: a cycle refused) |
| `dsm schema create <name> --source <org>/<label> [--on address] [-n]`, `dsm schema validate [schema...]` | A schema's two files in a source, built on `--on` (default `anfs/document`); a schema's head, behaviours, JSON and store declarations checked (the validate group's rows) |
| `dsm schema add <store> <address>... \| remove <store> <address> [--item id] [-n]` | A store's `store.yml` `schemas:` written (sorted, comments kept), that file one commit; `remove` refused while records of its kinds remain |
| `dsm store create <space> [<repo>] [--url URL] [--prefix p] [--license l] [--schemas a,b] [--item id] [-n]` | Make a space's document store (format 5, `schemas:` `anfs/unit` and `--schemas'`): its repository (default `store`, its remote the space's source's host and owner, `store-<id>`; nothing is sent) through `wsm repo create`, `store.yml`, `index.md` (OKF, its `license`), `GLOSSARY.md` and `records/` in one commit, then the space's `dsm` block names it (`wsm section set`); a repository the space has, with no store, made one in place |
| `dsm config list \| set NAME=value` | dsm's settings |

Every command has `--help`; `dsm help <topic>` (`stores`, `documents`, `notices`) explains the
ideas. Most take `--json`, and `--store <store>` (any of a store's names: its id, its wsm repository
id, its label) or `--space` to address a store from anywhere.

## The store's files

```
<store>/
  store.yml                its id and settings: id, prefix, format, planned, priorities, docs
  commits-map.tsv          commits from before dsm, to their items (read, never written now)
  GLOSSARY.md              the developers' glossary (FORMAT.md 2.13): one word per concept
  records/                 every record, item or document: <id>-<slug>.md, its type and kind in
                           its front matter, its attachments beside it (FORMAT.md 1)
```

```yaml
# store.yml
id: vl3fvukzbv        # the store's id: its index's name, its references across stores
format: "4"
prefix: anfs          # its items' ids are anfs-<hash>, and it is named anfs
glossary:             # optional (FORMAT.md 2.13)
  vocabulary: info    # an avoided word in open work: warning (default), info or off
```

**Glossaries** (FORMAT.md 2.13): one per audience, each term in one only. The developers' is the
store's `GLOSSARY.md` (`dsm document create --kind glossary`); the consumers' is a page of the user docs
of a repository in the store's tree, `docs/concepts/glossary.md` (or `glossary.consumers`). `dsm
validate` checks their shape (`glossary`: one or two sentences a term, `- Avoid:`, `- Old names:`,
`- Decided:`, `- See:`, a term defined once, in one glossary, no avoided word a term) and warns
when an open item, a unit, a standard, a guide or a consumers' page uses a word they avoid
(`vocabulary`).

## A space's stores

```yaml
# space.yml

# dsm: the space's document store, its register, the notices it takes
dsm:
  stores:
    docs: docs        # the space's document store, a repository of the space by name
    register: docs    # where its notices go (default: the parent space's, else the top's docs)
  notices:
    demand: [acme/marketing]   # optional: the spaces it may name Responsible or Consulted
```

A store's items count the commits of every repository of its space (and of child spaces with no
docs of their own), a source the space works on among them: a repositories entry `{source:
<org>/<label>}` (wsm's), counted from its link in the space and from its own path alike. A space
with no `dsm.stores.docs` reads its parent's. The block's schema is `section.schema.yml`
(`wsm validate` checks it); `dsm section show` gives `wsm create` its default and questions.

Put a commit's trailers in one block at the end (`git commit --trailer "Dsm-Item: <id>"
--trailer ...`): dsm reads a `Dsm-Item:` in any paragraph of only `Key: value` lines, but git
reads only the last, and `dsm git check commit-msg` (the hook runner's) refuses one above it in
a repo a store counts. `dsm git history ls [ITEM]` lists the commits of the store's repos and
the items each names (core's git group, dsm's own); `--trailer KEY[=VALUE]` finds them by any
trailer (`Claude-Session=...`, `Co-Authored-By`) through the index, which keeps them all, and
`dsm git history show <commit>` names a commit's items. (`dsm item log create` is not git's: it writes a line
in an item's log.)

A register can be a store of its own with no items: a repository with `store.yml`, its
notices `records/<id>.yml`. `dsm validate` checks only its notices.

## Settings

`~/.config/anfs/tools/dsm/dsm.env` documents them; set yours with `dsm config set NAME=value` (written to
`dsm.local.env` beside it).

| Setting | What |
| --- | --- |
| `ANFS_DSM_UI_URL` | The anfs ui's base URL: `dsm record create` (so `dsm item create`), `dsm document create` and `dsm show --url` print a record's page, `--json` carries it as `url` |
| `ANFS_DSM_ATTACHMENT_MAX` | The largest file `dsm attachment show` reads, in bytes (5242880): a larger one is refused |

`ANFS_ACTOR` and `ANFS_ACTOR` are set in an agent's shell by the layer that runs it: what the
agent writes is marked as generated by it, and the person's review (`dsm item update <id> verified=`) is
refused.

## The index

Each store has an SQLite index, `~/.cache/anfs/tools/dsm/<store id>.sqlite3`, rebuilt from the files and git
whenever they change (nothing in it is the truth: delete it and it is built again). It is the
only reader of a store's records (`list`, `show`, `search`, `validate`, the notices, the
references between stores); a past commit's (`--at`) are read from git. A source that is not a
git work tree's top has none: its reads fail, saying so (`dsm search --grep` still reads files). The stores found are cached in
`~/.cache/anfs/tools/dsm/stores.tsv`, found again when a source, a space or a store's settings change, or when
a space is installed or its store cloned after it was made.
Its records' tables are generated from the store's schemas (spigot, 43zj1tmiuo Q13; beret: its
`store.yml`'s `schemas:`, what it adds merged; FORMAT.md 2.6.1), no front matter kept as JSON: `records` (path, type, kind, id, name,
title, `created_at`: the front matter's, else the file's first commit; `updated_at`: the last
commit that changed it; blob and commit sha), a table per type (`items`, `documents`: every field
a column, as written; a list's `<field>_count`) and per kind for the fields the schema gives that
kind alone (`units`, `reports`, ...), a list's entries, a map's and a list of maps' in child tables
(`item_blocked_by(item_id, blocked_by_id, position)`, `document_items`, `item_tags(item_id,
value, position)`, `item_generated(item_id, key, value)`, `item_verified(item_id, position, key,
value)`), and `x_keys` (OKF's extension keys, kept, and any key the type does not declare, which
validate fails). The view `record_fields(path, fields)` gives each record's fields as one JSON
object (`dsm list --json`'s `fields`). A new kind or field is a table or a column, never code: the
index's version holds the hash of the store's schemas (each one's path and content hash, and what
the store adds), so a change of them builds it again; the tables' spec is kept in dsm's cache
under that hash (`schema-<hash>.json`, the composed set `schemas-<hash>.json`), so a read composes
nothing.
What is a record of the index is the store's schemas' (1o6wghg85q): every Markdown file whose
front matter's type and kind (its type's default kind when it says none) a schema of the store's
declares is in `records` and its tables, whichever tool writes it (an ADR, research, a note, a
release), on a rebuild and on a change; a document keeps its row in `docs` too (its fields as the
documents' list gives them, its front matter as yq reads it, `doc_links` its links), which
`dsm document list` reads alone, never the files or git's log. A file of a kind no schema of the
store's has (an item's log, `type: log`) is a row of `docs` alone. `dsm index validate` walks the
files and schemas on its own and compares them with the index, read only (0ny367akjt).
One process brings the index current at a time (`<store id>.sqlite3.lock`): the others wait up
to `ANFS_DSM_INDEX_WAIT` seconds (120), then read it as that one left it. It stays in rollback
(DELETE) journal mode, never WAL (dsmd opens it read-only, which cannot open a WAL database): a
reader's read delays a refresh's commit, under a 10 s busy wait, never fails it. A batch of
writes (`dsm record update --no-refresh`, `record commit --no-refresh`: `dsm migrate`'s) finds
its records in the index as it is and brings it current once after (`dsm index`).
`dsm list --json` is SQLite's JSON (`json_object`), filtered or not and with `--up`: bash only
passes it through (and asks the list's filters once per distinct value). `dsm show <ref>` answers
from it too: the record's own file, the documents the index says name it and its commits, never the
whole store, so a show takes the same time at 1k items as at 20k (anfs-9v6kv). What
`blocked_by_ids` derives (blocks, blocked, depth, unblocks, the graph) and an item's progress are wim's: its
SQL views over this index (wim's README, The views), which `dsm record list --sql <file|->` runs
for it, the index made current first, in SQLite's safe mode and read-only (no write, no file, no
`ATTACH`, no dot command; its own TEMP tables are its), store by store with `--up`, printed as
its statements print (a row's columns separated by US, a value's control characters as they
are). Its SQL reads `temp.dsm_params(key, value)`: `source` (the store's directory, with its `/`),
`store` (its name) and `url` (its ui links' base; empty without `ANFS_DSM_UI_URL`). What the same
SQL printed is kept beside the index (`<store id>.sql/`, under the index's generation and the
SQL's sum) while nothing changes the index: the next read prints it again without SQLite.
A package declares its tool's view so other readers run the same SQL (anfs-klmu0): `meta: {dsm:
{view: {sql: <its file in the package>, rows: <the view whose rows are its list's>}}}` (wim's:
`views.sql`, `wim_list_json`, columns `n`, `id`, `json`), named for the package; `kinds: {<kind>:
<view>}` adds the same SQL's view of another kind it keeps, named `<package>.<kind>` (wim's
`units: wim_unit_list_json`: `wim.units`, dsm document list --kind unit's rows; anfs-a58qo). `dsm view list`
gives the declared ones (`--json`: `tool`, `package`, `rows`, `file`, the SQL's path), and `dsm
record list --view <tool> --json` their rows as one array, store by store, in `n`'s order, run
as `--sql` runs a tool's SQL; `--where` and `--keys` apply over each row's JSON as over a
record's front matter, the same SQL (`--where id=a,b` the ids; `true` is `1`; `--keys` those
keys alone, in the order asked). The view's SQL has no other store: an entry of another store
reads as wim's would before it resolves it (dsm item list does, `wim_ext`). What each commit changed of
a record is `record_changes` (record, commit, field, old and new value, the commit's time): its
default branch's first-parent history of the records' files read once and then from the last
commit read on (`changes_head`), each top-level front matter field as the store's format names it
now (the 3 and 3.1 renames: `format/names3.tsv`), a file's appearance its every field from none, a
removal every field to none; a rename and a format's migration (the commit that moves
`.anfs/store.yml`'s format) record nothing. dsm item stats show counts when items were created and
closed from it (anfs-m8uj0 Q16 c). dsmd (anfs/dsmd) runs
the same declared SQL over its snapshot. `dsm validate` reads the references the files make and (from `<store id>.renames` beside
it, read on from the last validate's commit) the renames in git's history from there.

`bench/profile` (dev tooling, not installed) times the reads the same way after every change:
each read's total, its RPC round trip and where the time goes (startup, the store, the index,
loading, deriving, the query, formatting), the median of `-n` runs, one TSV line a run in
`$XDG_STATE_HOME/anfs/tools/dsm/profile.tsv`. Its header says how it measures.
`bench/run` is dsm's benchmark set for `vrm perf <release> --now` and the release's perf step (core's
`lib/anfs/bench.sh`): `bench/scale --ms` (each read timed by dsm's own `--time`, the best of the
runs) of show, list, list.page (`--limit 50`) and search at 1k, 5k and 20k items and validate at 1k and 5k, its stores kept
under `-d` and made again when the generator changes. Its dsmd set (`bench/dsmd`, anfs-klmu0),
with `ANFS_DSMD_BIN` only: the store engine's reads as dsmd answers them on the same stores (load,
the first read after it starts; list; list.type; question.list), each the wall clock of one `dsmd
call`, a dsmd of its own on its own socket in the store's HOME; wim's bench/run uses it for wim's
view (view.wim, view.wim.id).
`bench/scale` times them as a store grows: show, list, search and validate on a synthetic store of
1k, 5k and 20k items (`tests/synth.bash`: units, `blocked_by_ids`, documents, ~2 commits an item, a code
repo's trailers), each in a temp HOME, the median of `-r` runs.

## For tools built on dsm

A tool above dsm (a workflow: a guard, a session brief, reports) reads the records through dsm's
commands with `--json`, and writes them through its commands too (`dsm record create|update|commit`,
`dsm document create --from -`; wim is one, its items and units): never its files, and never its library.
It hands dsm values, not text (zinc, anfs-o3ny7): `dsm record create --type <t> KEY=VALUE...
--body-from -` and `dsm record update <id> KEY=VALUE... [--body-from -]`, dsm writing the front
matter (its key order, its quoting), so the write boundary is one, the engine's. The engine reads
no item's meaning itself (anfs-akuyt): what a state means (its category: open, active, done,
dropped) it asks the kind's tool, by the command the kind's declaration names (`type:`, wim's
`type show --json`), once per store version; with no tool to ask, the rules that need it
(validate's "an active item has a name", the glossary's open items, a notice's acting and done) are
not run. Nor does it parse a unit's feature catalog (anfs-1vgw0): the item a row's `<unit>#<slug>`
names it asks the units' tool by their declaration (`rows:`, wim's `list --kind feature --json`), the
same way and as often; and so the units' decisions a ref may name (`decisions:`, wim's `list --kind
decision --json`) and the items with their states the vocabulary check reads the open ones of (`list:`,
wim's `list --json`; anfs-l2a6f). It names no field or place of another's kind (sagebrush,
anfs-89xei): the record directories are the kinds register's, a record's state, closing time and
unit the fields its kind's `roles:` name, its name `alias:`'s; and the id grammar is given out once
(`id_pattern`, `dsm store show --json` and `dsm index --json`), for every tool that reads ids. So
are all the store's rules (`rules`: the id and name grammars, each record kind's place and the
pattern of its paths, their version; `dsm help stores`): a client applies them, never copies them,
and dsm reads the same (sagebrush Q5 d).
`~/.local/lib/anfs/tools/dsm` is dsm's own; core's library is the only one tools share (anfs-860hm, Q5:
commands only). Core's `tests/calls.sh` fails on a package that loads another's library.

## The records in the ui

`ui/` is a anfs/ui plugin (anfs/ui 0.37 or later): the document store's pages (Documents, Decisions,
Search, Questions, the Register, a document's page and the Document store section of a space's page).
The work's pages (Items, Board, Waiting on you, an item's and a unit's page) are wim's plugin's
(`packages/wim/ui`, split from this one: anfs-rp3dk; wim's README, The work in the ui), which
these pages link to by their paths. package.yml declares it (`meta: {ui: {plugin: ui}}`), so
installing dsm brings the pages (the ui loads `ui/` at its next start: `anfs ui restart`), and opens
dsm to `anfs rpc` (`meta: {rpc: true}`): its reads (`list`, `show`, `search`, `doc list`, `question
list`, `store list`, `notice show` and the like, each read by its verb: core's `lib/anfs/verbs`)
under either grant, every other command under the write grant only. The plugin reads and writes
through the ui's Ruby SDK, by typed method (`plugin.read { it.call("dsm.document.list", store: repo) }`; an action
answers `anfs.dsm.record.answer(...)` or `anfs.dsm.notice.respond(...)`); the Decisions page also
reads `dsm.item.list` with `kind: decision` (the units' decisions) through anfs rpc, the ADRs alone where wim is not
installed. Its routes are the Roda conventions' (the anfs space's `standards/roda-apps.md`): the
documents are a top-level resource of their own, documents' paths a Roda named matcher
(`:doc_path`) and every URL one of Roda's paths (`docs_path`, `decisions_path`, `doc_path`),
declared once in `ui/plugin.rb` (`matcher`, `path`). The paths below are the plugin's own; the ui
places them in Admin (`/admin/docs`, every organisation's stores) and, in an organisation, under
it (`/acme/docs`, its stores only; anfs-ky0g6).

| Page | Path | What |
|---|---|---|
| Search | `/docs/search?q=` | `dsm search` over the store and those above it: Ref, what was found (its title, the snippet under it, what matched marked), Type, Store; each linked to its page in its own store (a commit or an event has none); a sidebar of what it found (Type, Store when there are two, Kind, State, Unit), the words kept by Clear; the top bar's box sends its words here |
| Documents | `/docs` | `dsm document list`: a row per document (logs left out), its title and under it its description, then type, date, status, unit; newest first, paged; a select per filter (type, status, unit, tag, month: the choices the documents have) and a search over the title, description and path, in the URL |
| Decisions | `/docs/decisions` | `dsm decision list` (the ADRs) and `dsm document list --kind decision` (the units'), newest first: date, the decision (`<unit> D<n>`, ADR), status, unit, title (superseded by what); filtered by kind, status, unit, month; each opens where it is written (the ADR's page; the unit's page at `#d<n>`) |
| Document | `/docs/<path>` | `dsm show <path>`: type, status, date, the title and its description, superseded by what, then its text on the left and its relations on the right, both ways (unit, attached to, items, decisions, justifies, supersedes, superseded by, linked from, links to: each a link to its page) |
| A document's image | `/docs/<path>.<png\|jpg\|gif\|webp\|svg>` | `dsm attachment show <path>`: the image a document links by a relative path (its attachment's directory's), its bytes typed; an SVG sandboxed; what dsm refuses a 404 |
| Questions | `/questions` | every project's open questions (`dsm question list`, FORMAT.md 2.10), the oldest asked first, beside the shared filter sidebar (state: open by default, project, unit, item, type, asked by) and sortable by question, item, type, asker and age; each opens its item's page at its form (`#qa-Q1`). Its count is the rail's under Items, and the questions are a section of Home (the plugin's `attention`). It reads the files through dsm now; the index once anfs-adru2 lands |
| Register | `/register` | the register of the store's space (`dsm notice list --store`, FORMAT.md 2.12): a row per notice, newest first, its state, poster, the space's role and status, beside the shared filter sidebar (state, posted by, my role) and sortable by each column. A notice's page (`/register/<id>`) is what it says, each addressed space's role and status with its response and the items acting on it, what names it, and the answer panel (the responses, posted as `dsm notice respond`). Its count, what the stores' spaces owe a response or an action, is the rail's under Work, and the notices are a section of Home ("Notices for you") |
| Records | `/records` | every kind of the store's, drawn from its schemas (beret T047, `DsmUi::Records` on the SDK's models: a class per schema, every store's): a kind's list (`/records/<kind>`: its columns and facets from its fields, an enum a facet, the state's choices the store's states; the schema's `ui:` hints first: label, columns, facets, sort) and a record's page (`/records/<kind>/<id>`: its front matter, its body, its links each at its own page; a type's page, `/records/item/<id>`, is its kind's). A plugin's `record_view` or `record_list` of the schema is drawn in their place where the store has the schema |
| On a space's page | `/<org>`, `/<org>/<space path>` | anfs/ui 0.33's `space_section`, Document store (anfs-qen3r): the document store the space reads (`dsm store show --space`: this space's, or inherited from the space above that has it), its prefix and id, its register, its open items and how many wait on you, the notices in force for the space (`dsm notice list --space <space> --in-force`), and links to Items, Register and Search on that store. None for a space with no document store, here or above. A workflow above dsm adds its own section beside it |

Writes are offered only to a viewer who may act (the ui's `may_act?`: the machine running it,
unless `ANFS_UI_REMOTE_ACTIONS=1`); elsewhere the pages say "Read-only here". The bar of verbs shows
once a row is selected, never on a touch screen.

The project is a document store, dsm's `--store <wsm repository id>`. **In an organisation it is known
from the path** (anfs-r569a): the pages are a space's resources, `/<org>/<space path>/items` (the
root space's at `/<org>/items`, a child space's at `/anfs/technical/items`, a nested one's at
`/roteoh/clients/acme/items`), reading the store the space reads (`dsm store show --space`: its own,
or the one above it it uses, as its space.yml says); every link the pages build names no store: a
record of the page's store at the page's place, one of another store (an item of a store above)
at that store's space's path (`/anfs/items/<id>`; `DsmUi.carry`). There is no `?repo=` and no
setting of which store: a request that carries `?repo=` is answered as one without it, and a
write goes to the store of its path (the route gives the action its repo). One store a space: a
space that ever declares several would need its store in the path, which is not built. **In
Admin** (`/admin/items`, `/admin/docs`, `/admin/register`) the lists are every store's together
(each store's own records; a Store facet), each record linked to its own space's page
(`/anfs/items/<id>`, the space in an organisation the ui has); a record's page in Admin
(`/admin/items/<id>`, an older link) goes there, its store known by the id's prefix (a document's
or a unit's only when there is one store). A store whose space is in no organisation the ui has
keeps its pages in Admin. Its tests
(Minitest: `docs_test.rb`, `questions_test.rb`, `register_test.rb`, ...), with the ui's bundle and recorded
`dsm`/`wsm` JSON (`ui/test/fixtures`), each keyed by the read's method and params
(`["dsm.document.list", { "store" => repo }]`): `core/containers/ui/bin/plugin-test packages/dsm/ui` (the sidebar's JS is
anfs/ui's, tested there).


## Changes

- **0.53.0-dev.1**, 2026-12-31 (flannel, anfs-c340b; cnfs's report a5dc3147): one refresher at a
  time under `<store id>.sqlite3.lock` (`ANFS_DSM_INDEX_WAIT`, 120 s) where concurrent refreshers
  (dsmd's on each file event, a write's own) had raced the guard twice and failed; a full build
  copied in through the backup API (`.restore`); the index kept in rollback journal mode (a WAL
  one, left by the first cut of this fix, put back: dsmd's read-only connection cannot open it);
  `record update` and `record commit` take `--no-refresh` (a batch: the index as it is, brought
  current only when the record is not in it).

- **0.53.0-dev.1**, 2026-12-30 (anfs-89xei Q5 d): the store's rules, declared: `dsm store
  list|show --json` and `dsm index --json` give `rules` (each record kind's place and the pattern
  its paths match, the id and name grammars, the kind a bare id names, a version that moves with
  them; cached in `rules.json`), and `format` beside the facts; dsm's refs read an item's and a
  unit's path by the same places, the name lint by the same grammar (`dsm help stores`).

- **0.53.0-dev.1**, 2026-12-30 (anfs-89xei): dsm reads the declared places and fields: the record
  directories from the kinds register (`units/` and `items/` are wim's), a store by its
  `.anfs/store.yml`, a record's state, closing time and unit by its kind's `roles:` (search's rows,
  the question list's, completion's open names, the loader, refs); `dsm index --json` gives
  `id_pattern`; `dsm migrate --to 3` and its tests are gone (a store below 3 is refused, no
  migration named).

- **0.53.0-dev.1**, 2026-12-30 (anfs-m8uj0 Q16 c): the index fills `record_changes`, each field a
  commit changed, read on from `changes_head`; a rename and a format's migration none. Only the
  record files' blobs are read (an image in `items/`, its NULs, had thrown the count off and lost
  the next blob's record): an index filled before that is read again with `dsm index --rebuild`.

- **0.53.0-dev.1**, 2026-12-29 (anfs-2zt2u): FORMAT 3.1, blocked by: an item's `after_ids` is
  `blocked_by_ids`, the marker `**Blocked by:**` is `**Waiting on:**` (its rule `waiting`, and
  `[lint: blocked-by]` for `after`). `dsm migrate --to 3.1` moves a format 3 store (the map's 3.1
  rows: a key and a marker); a store below 3.1 is refused, naming its migration.
- **0.52.0-dev.1**, 2026-12-29 (anfs-gzh5w): FORMAT 3, the one naming standard (Rails
  conventions; `standards/naming.md`): front matter keys `<singular>_id(s)`, `<noun>_names`,
  `*_at` times, `*_on` dates, `*_count`; an item's `name` (one word) for its aliases; a reference
  `{store_id, record_id}`; the qa sidecars' `record_id`, `kind`, `session_id`; the notices'
  `poster_id`, `*_ids`, `comments_due_on`, `expires_on`, `superseded_id`. `dsm migrate --to 3`
  moves a store (`--to 2.1` is gone); a store below 3 is refused, naming it. The index is at
  schema 18 (its columns by the same rules, `record_changes`); the JSON follows the names.
- **0.52.0-dev.1**, 2026-12-26 (anfs-rp3dk): the work half is wim's (`packages/wim`): the items,
  units, features, the `after:` graph, an item's log, promote and verify, the units' decisions,
  the items waiting (`dsm count`) and the work's rules (`dsm validate`), with their ui pages
  (wim's plugin). dsm keeps the store: its noun is the record (`dsm list` and `dsm show` read any
  record; `dsm record create|update|commit|resolve`, methods `dsm.record.*`), documents (`dsm document
  create --attach` for `dsm create --attach`), the ADRs (`dsm decision list`), the questions
  (`dsm.record.ask|answer|wait|question.*`), the register, search, `dsm count` (the questions and
  notices) and `dsm validate` (the store's rules). `dsm migrate` keeps only `--to 2.1`: the
  migration from chorus and `--to 2.6` are gone. The files, `.anfs/store.yml` and the `Dsm-Item:`
  trailer are unchanged.
- **0.52.0-dev.1**, 2026-12-24 (anfs-gptfs): the REST grammar. The item is the implied noun
  (`dsm list` is `dsm.item.list`); `dsm update <id> <field>=<value>...` (typed `set`) replaces
  `state` and `set`; `create` (typed `new`) and `doc create` replace `new item` and `new doc`;
  `next` is `list --unblocked`; `counts` is `count`, `log` `log create`, `question` `question list`
  (and `question show`), `notice final` `notice finalize` (event `notice.finalized`), `unit sync`
  `unit render`, `graph` `graph show`, `doc`, `decision`, `feature` their `list`, `section`
  `section show`; `store spaces` goes (`store list --json`'s `spaces`); every alias but the
  verbs' short forms goes.
- **0.52.0-dev.1**, 2026-12-24 (anfs-g2buy): `dsm lint` is `dsm validate` (`validate store`,
  the validate group's default): the group's rows, `THING RULE STATUS DETAIL` (`file`, `line` in
  `--json`), an error `fail`, a warning `warn`, an info `ok` (`-a` shows it); exit 0 or 1
  (`--strict`), lint's exit 2, `--warn-ok` and `--info` gone. `dsm validate item|unit`: each
  record's own rules, which core's pre-commit runs on the items and units a commit changes. The
  bench's read `lint` is `validate` (`dsm validate` rows in `vrm perf`).
  (anfs-98gdy): a space's stores and notices are its space.yml's `dsm:` block (`dsm.stores`,
  `dsm.notices`), read from `wsm ls --json`'s `sections.dsm`; its schema is `section.schema.yml`
  (package.yml `meta.section`); `dsm section show` takes no key and gives the whole block.
- **0.51.0-dev.6**, 2026-12-24 (anfs-9v6kv): `dsm show <item>` from the index (the item, what
  names it, the graph around it), and `dsm lint` from it (references, unmerged commits, renames
  read on from the last lint), the same output; the front matter read with no loop in bash and
  no body read; `bench/scale` and `tests/synth.bash`; the index's schema 8 (`afters`, `ref_bad`,
  the documents' `unit` and `items`).
- **0.51.0-dev.5**, 2026-12-23 (anfs-ix0ql): glossaries (FORMAT.md 2.13): the type `glossary`
  (`GLOSSARY.md` at a store's root, `dsm document create --kind glossary`), the consumers' glossary of the
  tree (`glossary.consumers`), `[lint: glossary]` and `[lint: vocabulary]`
  (`glossary.vocabulary`); the `info` severity and `dsm lint --info`.
- **0.51.0-dev.4**, 2026-12-22 (anfs-lpqdz): `bench/profile`; `dsm list --json` with filters and
  with `--up` made by SQLite, as the unfiltered list was (the same bytes); the graph's blocked,
  depth and unblocks for the list go from SQLite through graph.sh's awk to SQL with no bash loop
  over the items.
- **0.2.0**, 2026-12-20: the records pages in the ui are dsm's (`ui/`, moved here from the workflow's
  plugin: the same URLs and rail entries; the space page's section is Records, the guard is the
  workflow's); the Documents page's filter box has the shared ×; `dsm migrate --commit --item <id>`.
- **0.1.0**, 2026-12-20: dsm, the records of a document store as their own tool: the format (2.5),
  the store finder, the index and search, questions, the register. `.anfs/store.yml`,
  `Dsm-Item:` and the commits' map; `stores.also`; a register-only store; `dsm migrate`.
