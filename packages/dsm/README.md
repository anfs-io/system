# dsm — document store manager

A space's plans, backlog, decisions and documents, kept as Markdown in a git repository and read
by people and agents alike.

A **docs store** is the repository a space's `space.yml` names in `dsm.stores.docs`. It holds
**units** (`units/<unit>.md`: an area of work, its decisions, its feature catalog), **items**
(`items/<id>-<slug>.md`: one file per piece of work, plan, bug, idea or task) and **documents**
(ADRs, standards, guides, research, notes), each typed in its front matter. Whether an item is
being worked on or merged is never written by hand: dsm reads it from git, from the trailer
`Dsm-Item: <id>` on the commits in the space's repositories. The rules are
[FORMAT.md](FORMAT.md) (format 2.5); `dsm validate` checks them.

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
| `dsm list [--unit u] [--state s] [--kind k] [--tags t] [--after-item id] [--up] [--unblocked] [--limit n] [--after cursor\|--offset n]` | The items of the store you are in: `ITEM ALIAS KIND STATE PROGRESS UNIT TITLE` (ALIAS: the word it is said by, FORMAT.md 2.4); `--json` every field, with what git and `after` derive. The filters are the index's WHERE (bound values); all rows unless `--limit`, then `--after` the page's `next_cursor` or `--offset` n, the limit and offset in the query too (`--json`: `{rows, total, offset, next_cursor}`; anfs-2osq0, anfs-gptfs) |
| `dsm show <id\|alias\|unit\|path> [--url]` | One item (by its id or an alias: `falcon`), unit or document: its fields, its progress, its documents, what it names and what names it |
| `dsm doc list [--type t] [--unit u] [--status s]` | The store's documents: `DOCUMENT TYPE DATE STATUS UNIT TITLE` |
| `dsm decision list` | Every ADR and every unit's decision, newest first |
| `dsm feature list [<unit>]` | A unit's feature catalog, one row per feature in build order |
| `dsm unit list \| sync` | The units; `sync` rewrites each unit's generated list of its items |
| `dsm create --kind k --unit u "<title>"` | A new item with a fresh id and, when active, an alias: a word of core's list (`lib/anfs/words`) no active item has (`--alias`: its own; `--attach research\|review\|findings <id>`: a typed attachment) |
| `dsm doc create --type adr\|standard\|guide\|note "<title>"` | A new document at its type's home |
| `dsm update <id> <field>=<value>... [--note]` (typed `set`) | An item's fields, one commit with its trailer: `state=` draft, ready, done or dropped (`closed:`, a log line), `priority=`, `assignee=`, `unit=`, `after=`, `tags=`, `alias=` |
| `dsm promote <id\|unit#slug>` | An idea made a plan; a catalog's row made an item |
| `dsm verify <id>` | The person's review of an item (refused for an agent) |
| `dsm list --unblocked` | What can start now: ready and not blocked, the first first |
| `dsm graph show [<id>\|--unit u] [--format mermaid]` | The dependency graph of `after`, as layers or a Mermaid flowchart |
| `dsm search <words>` | Look for words in every store you see: `MATCH TYPE STORE SNIPPET`; every match unless `--limit`, paged as `dsm list` |
| `dsm count --repo <id>... [--limit n]` | What waits on the person in many stores, in one call: per store the items waiting, the open questions and the notices owed, each a count (`count(*)` on its index) and its first rows, with the store's version (`src_head`, then a hash of what differs from it and of the repos' branches) and `indexed_at`; the ui's rail and Home read it (anfs-tfja3) |
| `dsm index [stats]` | Bring the store's index current; `stats`, what it holds |
| `dsm ask <id> --question TEXT [--type t]` | Ask the person questions about an item, answered beside it in the ui |
| `dsm answer <id> <Q> [value]` | Answer one (the ui's answer panel writes through this too) |
| `dsm wait <id> [--answered all\|any] [--timeout S]` | Wait until an item's questions are answered |
| `dsm question list [id] [--state s]` | The open (or any) questions of the store or an item |
| `dsm notice post\|list\|show\|respond\|final\|withdraw` | The register's notices: what the organisation is expected to know (FORMAT.md 2.12) |
| `dsm store list \| show \| spaces` | The stores found here (`STORE SPACE KIND SOURCE REPOS`); one store; each installed space's docs store and register |
| `dsm store path [store]`, `dsm store cd [store]` | A store's directory (its clone, `SOURCE`): the store by its name (`anfs`) or a space (`cnfs/technical`: the store it reads), none the current directory's; `cd` changes into it through dsm's shell function (`sh/20-tools/dsm.sh`, core's `_anfs_cd`) |
| `dsm validate [store] [dir] [-a] [--strict]` | Check a store against the format, the validate group's rows: `THING RULE STATUS DETAIL` (THING the file; `file`, `line` in `--json`), an error `fail`, a warning `warn`, an info (a rule the store made info) `ok`, shown with `-a`; exit 0, 1 on a fail (`--strict`: a warn too); the glossaries' shape and the words they avoid |
| `dsm validate item\|unit [ref...] [--staged]` | Each item's or unit's own rules (front matter, type, id, title, kind, state, objective, fields), none of the store's: what core's pre-commit runs on the records a commit changes |
| `dsm migrate [dir]` | Move a store onto dsm's files (below); `--to 2.1`, documents typed by front matter; `--to 2.6`, items' `aka:` made `alias:` and every active item an alias |
| `dsm config list \| set NAME=value` | dsm's settings |

Every command has `--help`; `dsm help <topic>` (`stores`, `documents`, `notices`) explains the
ideas. Most take `--json` and `--store NAME` (a store by its prefix) or `--repo` / `--space` to
address a store from anywhere.

## The store's files

```
<store>/
  .anfs/id                 the store's id (wsm repo show --new <repo>, then commit it)
  .anfs/store.yml          its settings: prefix, format, planned, priorities, docs
  .anfs/commits-map.tsv    written by dsm migrate: older commits, to their items
  GLOSSARY.md              the developers' glossary (FORMAT.md 2.13): one word per concept
  units/  items/  adr/  standards/  notes/  guides/  notices/
```

```yaml
# .anfs/store.yml
format: 2.1
prefix: anfs          # its items' ids are anfs-<hash>, and it is named anfs
glossary:             # optional (FORMAT.md 2.13)
  vocabulary: info    # an avoided word in open work: warning (default), info or off
```

**Glossaries** (FORMAT.md 2.13): one per audience, each term in one only. The developers' is the
store's `GLOSSARY.md` (`dsm doc create --type glossary`); the consumers' is a page of the user docs
of a repository in the store's tree, `docs/concepts/glossary.md` (or `glossary.consumers`). `dsm
validate` checks their shape (`glossary`: one or two sentences a term, `- Avoid:`, `- Old names:`,
`- Decided:`, `- See:`, a term defined once, in one glossary, no avoided word a term) and warns
when an open item, a unit, a standard, a guide or a consumers' page uses a word they avoid
(`vocabulary`).

## A space's stores

```yaml
# space.yml

# dsm: the space's docs store, its register, the notices it takes
dsm:
  stores:
    docs: docs        # the space's docs store, a repository of the space by name
    register: docs    # where its notices go (default: the parent space's, else the top's docs)
  notices:
    demand: [acme/marketing]   # optional: the spaces it may name Responsible or Consulted
```

A store's items count the commits of every repository of its space (and of subspaces with no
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
`dsm git history show <commit>` names a commit's items. (`dsm log create` is not git's: it writes a line
in an item's log.)

A register can be a store of its own with no items: a repository with `.anfs/id`,
`.anfs/store.yml` and `notices/`. `dsm validate` checks only its notices.

## Settings

`~/.config/dsm/dsm.env` documents them; set yours with `dsm config set NAME=value` (written to
`dsm.local.env` beside it).

| Setting | What |
| --- | --- |
| `DSM_UI_URL` | The anfs ui's base URL: `dsm new` and `dsm show --url` print a record's page, `--json` carries it as `url` |

`DSM_AGENT` and `DSM_SESSION` are set in an agent's shell by the layer that runs it: what the
agent writes is marked as generated by it, and `dsm verify` is refused.

## The index

Each store has an SQLite index, `~/.cache/dsm/<store id>.sqlite3`, rebuilt from the files and git
whenever they change (nothing in it is the truth: delete it and it is built again). It is the
only reader of a store's records (`list`, `show`, `search`, `validate`, the graph, the notices, the
references between stores); a past commit's (`--at`) are read from git. A source that is not a
git work tree's top has none: its reads fail, saying so (`dsm search --grep` still reads files). The stores found are cached in
`~/.cache/dsm/stores.tsv`, found again when a source, a space or a store's settings change.
`dsm list --json` is SQLite's JSON (`json_object`), filtered or not and with `--up`: bash only
passes it through (and asks the list's filters once per distinct value). What `after:` derives
(blocked, blocked_by, depth, unblocks) is worked out for a page's rows alone (`--limit`, as
`dsm show` does for one item: their chains, not the store), so `dsm list --limit 50` at 20k
items takes under a second; a filter or a sort on one of them (`--unblocked`) derives every
item's first, then pages (anfs-2osq0).
`dsm show <item>` answers from it too: the item's own file, the documents the index says name it,
its commits and the part of the graph of `after:` around it, never the whole store, so a show
takes the same time at 1k items as at 20k (anfs-9v6kv). `dsm validate` reads the references the
files make, the commits not merged and (from `<store id>.renames` beside it, read on from the
last validate's commit) the renames in git's history from there.

`bench/profile` (dev tooling, not installed) times the reads the same way after every change:
each read's total, its RPC round trip and where the time goes (startup, the store, the index,
loading, deriving, the query, formatting), the median of `-n` runs, one TSV line a run in
`$XDG_STATE_HOME/dsm/profile.tsv`. Its header says how it measures.
`bench/run` is dsm's benchmark set for `vrm perf <release> --now` and the release's perf step (core's
`lib/anfs/bench.sh`): `bench/scale --ms` (each read timed by dsm's own `--time`, the best of the
runs) of show, list, list.page (`--limit 50`) and search at 1k, 5k and 20k items and validate at 1k and 5k, its stores kept
under `-d` and made again when the generator changes.
`bench/scale` times them as a store grows: show, list, search and validate on a synthetic store of
1k, 5k and 20k items (`tests/synth.bash`: units, `after:`, documents, ~2 commits an item, a code
repo's trailers), each in a temp HOME, the median of `-r` runs.

## Moving a store onto dsm

A store kept before dsm has its settings in the old file, `chorus.yml`, and its commits under
the old trailer, `Chorus-Item:`. dsm reads such a store, but `dsm validate` reports it as not migrated and its items'
progress is not counted until it is:

```bash
dsm migrate <spaces>/<space>/docs -n     # what it would do
dsm migrate <spaces>/<space>/docs --commit --item <id>   # each commit: Dsm-Item: <id>
dsm validate <spaces>/<space>/docs
```

It writes `.anfs/store.yml` from the old settings (its old `name`, `level` and `repos` go; keys
that are not dsm's stay in the old file), moves the README's format line into it, gives the units'
generated lists dsm's markers, and maps every commit of the store's tree with the old trailer to
its item in `.anfs/commits-map.tsv`. It refuses while the old `repos:` names a repo not in the
store's tree: name it in the space first (a source as `{source: <org>/<label>}`), or its progress
is lost. From then on, commits carry `Dsm-Item:`. Running it again maps what came with the old trailer since, from a host not updated
yet.

## For tools built on dsm

A tool above dsm (a workflow: a guard, a session brief, reports) reads the records through dsm's
commands with `--json`, and writes them through its commands too (`dsm doc create --from -`, `dsm
state`, `dsm log create`): never its files, and never its library. `~/.local/lib/dsm` is dsm's own; core's
library is the only one tools share (anfs-860hm, Q5: commands only). Core's `tests/calls.sh`
fails on a package that loads another's library.

## The records in the ui

`ui/` is a anfs/ui plugin (anfs/ui 0.37 or later): the records pages, a Linear-like front end on a
store's items for people who don't work in chat. package.yml declares it (`meta: {ui: {plugin:
ui}}`), so installing dsm brings the pages (pcm mounts `ui/` into the ui at its next `pcm up ui`),
and opens dsm to `anfs rpc` (`meta: {rpc: true}`): its reads (`list`, `show`, `search`, `feature
list`, `doc list`, `question list`, `store list`, `notice show` and the like, each read by its verb:
core's `lib/anfs/verbs`) under either grant, every other command under the write grant only. The
plugin reads and writes through the ui's Ruby SDK, by typed method (`plugin.read {
it.dsm.item.list(repo:) }`; an action answers `anfs.dsm.item.update(id:, assignment:
["state=done"], repo:)`). Its routes are the Roda conventions' (the anfs space's `standards/roda-apps.md`): a unit and the
documents are top-level resources of their own (the plugin's branches), ids, units and documents'
paths are Roda's named matchers (`:item_id`, `:unit`, `:doc_path`) and every URL one of Roda's
paths (`item_path`, `unit_path`, `items_path`, `docs_path`, `decisions_path`, `doc_path`), both
declared once in `ui/plugin.rb` (`matcher`, `path`); a write is `PATCH /items/:id`. The paths below are
the plugin's own; the ui places them in Admin (`/admin/items`, every organisation's stores) and,
in an organisation, under it (`/acme/items`, its stores only; anfs-ky0g6).

| Page | Path | What |
|---|---|---|
| List | `/items` | a table, one line per item: ID, Title, State, Kind, Priority, Unit, Waiting on (you, else the assignee), Updated (closed, else created), each header sorting the whole filtered list on the server (below); not grouped unless the sidebar's Group asks (state, unit, area); done and dropped left out unless a state filter asks (this week's folded at the bottom after the last page, all of them a link away); on a phone two lines a row and a Sort select; 50 a page (`?page=`, `?per=` 1-200: below); the store's items and those of the stores above it (`dsm list --up`, anfs-hw0r8), a Store facet when there are two, each item linked (and written) in its own store |
| Board | `/items/board` | the filtered items: active (derived from git: read only), ready (what can start), blocked (ready, but an item of its `after` is open: dsm list's derived `blocked`, read only, each card saying what it waits on; the column only when one is), draft, done (the latest 30); on a phone one column at a time (`?column=`, Ready by default). A blocked draft is marked on its card |
| Search | `/items/search?q=` | `dsm search` over the store and those above it: Ref, what was found (its title, the snippet under it, what matched marked), Type, Store; each linked to its page in its own store (a commit or an event has none); a sidebar of what it found (Type, Store when there are two, Kind, State, Unit), the words kept by Clear; the top bar's box sends its words here |
| Item | `/items/<id>` | its breadcrumb (Work › Items › its id: Items goes back to the list, board, Waiting on you or unit it was opened from, as it was), its id, state and unit, the title, what it needs from you (the whole ask, once), then the body's sections as Markdown on the left and its properties on the right (folded under the title on a phone); its documents (its typed attachments, the documents naming it: type, title, what it concluded); its commits folded to a line ("11 commits, all merged"), then its Log. Its properties say After, Blocked by (the open ones), Blocks, Depth and Unblocks; its **Dependencies** (`dsm graph show <id>`, anfs-rbv2c) are a Mermaid flowchart, both ways (anfs/ui's diagram), then the same as layers, each item linked (mermaid's strict security makes no node a link), none when it has no graph |
| Unit | `/units/<unit>` | its objective and state, its items (the List's component over the items of the unit: open ones, sorted and paged in its own address; a link to `/items?unit=<unit>`), its feature catalog in build order (`dsm feature list <unit>`: #, P, feature and what, area, state, the item or the row's slug; what each priority means), its documents (its own, its items' attachments, those naming its items) and its file's text; the dependencies of its open items (`dsm graph show --unit <unit>`, as on an item's page); `/items/units/<unit>` redirects here |
| Documents | `/docs` | `dsm doc list`: a row per document (logs left out), its title and under it its description, then type, date, status, unit; newest first, paged; a select per filter (type, status, unit, tag, month: the choices the documents have) and a search over the title, description and path, in the URL |
| Decisions | `/docs/decisions` | `dsm decision list`: every ADR and every unit's decision, newest first: date, the decision (`<unit> D<n>`, ADR), status, unit, title (superseded by what); filtered by kind, status, unit, month; each opens where it is written (the ADR's page; the unit's page at `#d<n>`) |
| Document | `/docs/<path>` | `dsm show <path>`: type, status, date, the title and its description, superseded by what, then its text on the left and its relations on the right, both ways (unit, attached to, items, decisions, justifies, supersedes, superseded by, linked from, links to: each a link to its page) |
| Questions | `/items/questions` | every project's open questions (`dsm question list`, FORMAT.md 2.10), the oldest asked first, beside the shared filter sidebar (state: open by default, project, unit, item, type, asked by) and sortable by question, item, type, asker and age; each opens its item's page at its form (`#qa-Q1`). Its count is the rail's under Items, and the questions are a section of Home (the plugin's `attention`). It reads the files through dsm now; the index once anfs-adru2 lands |
| Register | `/register` | the register of the store's space (`dsm notice list --repo`, FORMAT.md 2.12): a row per notice, newest first, its state, poster, the space's role and status, beside the shared filter sidebar (state, posted by, my role) and sortable by each column. A notice's page (`/register/<id>`) is what it says, each addressed space's role and status with its response and the items acting on it, what names it, and the answer panel (the responses, posted as `dsm notice respond`). Its count, what the stores' spaces owe a response or an action, is the rail's under Work, and the notices are a section of Home ("Notices for you") |
| On a space's page | `/<org>`, `/<org>/<space path>` | anfs/ui 0.33's `space_section`, Records (anfs-qen3r): the docs store the space reads (`dsm store show --space`: this space's, or inherited from the space above that has it), its prefix and id, its register, its open items and how many wait on you, the notices in force for the space (`dsm notice list --space <space> --in-force`), and links to Items, Register and Search on that store. None for a space with no docs store, here or above. A workflow above dsm adds its own section beside it |
| Waiting on you | `/items/waiting` | every project's `needs: person` items not done or dropped, the longest waiting first, each with its whole ask; on a phone one at a time (`?at=`, Previous, Next); then the messages for the person (`agm message ls --to person`, by name: `agm.message.list`). Its count is on the ui's Work place, and the items are the first section of Home (the plugin's `attention`); both count with the one `dsm count` call for every store (anfs-tfja3), and a store's list is read again only when its version moved |

**The filter sidebar** (List and Board, the same filters; anfs-oyg9s): beside the list, anfs/ui's
`Views::FilterSidebar` (the one Activity has, used through the plugin interface: `Views::Items::Sidebar`
subclasses it, and its script is the ui's, `facets` and `filter-sidebar`, not a copy). A search over
id and title (`/`); every filter's choices as checkboxes, each with how many items it would show given
the other filters (a long list, units or tags, has a search of its own, in the page), the ticked left
out or shown only by the link beside its title (`not=<key>`); on the List **Group** (none, the
default, state, unit, area when an item has an `area/` tag: Linear's). The count and Clear are in the
page's header with the tabs, fixed above the sidebar and the list on a desktop. On a desktop the sidebar's « or the arrow at the table's top-left corner folds it away (the
arrow then brings it back), kept per browser for every page that has one; on a phone it is a sheet
the Filters button opens. Filtered here, over the one `dsm list` read (`ui/lib/filters.rb`, anfs/ui's `Anfs::Facets`: the parse, match, counts and links Events' filters share), not by passing dsm
its flags: the choices and counts need every item anyway, and one cached read serves every change.
The filters are declared once (state, kind, unit, priority, needs, blocked: yes or no for an open item, dsm's derived `blocked`; assignee, tags), only declared
params are read and a value must be one of its filter's choices (from the items; `none`: no value),
so nothing else reaches a match or a link. **The URL is the view** (share it, bookmark it: saved
views): `?state=ready&state=draft&unit=ui&not=unit&q=rpc&group=unit&sort=updated&dir=desc` (repeated or comma lists;
`not=<key>` or dsm's leading `^` negates; filters AND); which store is the path's, never the
query's. The sidebar is a GET form reloading the page's Turbo frame
with `data-turbo-action="advance"` (the address bar and Back follow); a box sends it as it is ticked,
the search after a pause, and the focus comes back after; without JS its Apply button sends it.

**Order** (anfs-6vcb): a header of the List is a link (the ui's `Views::SortHead`: `aria-sort` and an arrow on the sorted one) to `?sort=<column>&dir=asc|desc`, its first click A to Z (Updated's the newest first), the sorted one's the other way, from page 1; the whole filtered list is sorted (the ui's `Anfs::Sort` over `ui/lib/sorting.rb`'s columns) before it is paged, and grouped, within each group. State sorts as the board reads (active, ready, blocked, draft, done, dropped), Priority as a number (none last either way), Waiting on with you first, Updated by date; ties the latest changed first, then by id. The default is Priority, the most urgent first, and is left out of links. On a phone the headers are hidden and a Sort select (the column and the order) makes the same choice. Every item link carries the page it is on as `?back=` (the ui's `Anfs::Back`; `DsmUi.back` takes only an Items page), so the item's breadcrumb goes back to it as it was.

**Pages** (anfs-i1rk): the List shows 50 items a page with the ui's pager (`Anfs::Pager`, pagy's
maths; `Views::Pager`, ruby_ui's Pagination: core/containers/ui's README), `?page=2`, `?per=` 1 to
200, kept with the filters in every link and the sidebar's form (a changed filter starts at page 1).
What is paged is the filtered list in its order, and when grouped in its grouped order: the groups are within the page, a group's
header counts all of it, and one that began on the page before says "continued". The Board is not
paged (its columns; Done the latest 30). dsm is read whole and paged here: `dsm list` pages
(`--limit`, `--after`: anfs-2osq0), but the sidebar's counts and the groups need every item whole.

**The answer panel** (anfs-nvjor): on an item's page, beside the document (above its properties
in the side column; above the body on a phone), the item's questions (`dsm question list <id>`), each
a form of its own: a checkbox for bool (unticked is No), a select, checkboxes for multi, a textarea
for text, and a note. Save is `POST /items/<id>/answers` (q, value, note; act answer or discuss), a
job running `dsm.answer` (`dsm answer <id> <Q> --repo <repo> [--note ...] [--discuss] -- <value>`:
the plugin's action `answer`, `ui/lib/questions.rb`, a typed call of the ui's Ruby SDK): one commit, then `question.answered`, which wakes the
asker's `dsm wait`. A question saved is saved alone (the rest stay open); answered ones say by
whom and when and can be changed; Discuss sends one back to a conversation. Read-only elsewhere.

Writes are offered only to a viewer who may act (the ui's `may_act?`: the machine running it,
unless `ANFS_UI_REMOTE_ACTIONS=1`); elsewhere the pages say "Read-only here". The bar of verbs shows
once a row is selected, never on a touch screen.

Keys (`?` lists them): J/K move, Enter opens, `/` searches, F adds a filter, S sets the state (draft, ready, done,
dropped), P the priority (0-4), ⌘K every verb for the selection, ⌘. copies the id, ⌘⇧. the
branch name (`<id>-<slug>`, a branch dsm derives progress from), Esc goes back. A write is one
job (Activity) running `dsm.item.update` (`dsm update <id> state=<state> --repo <repo>`, or
`priority=<n>`): one commit, with the trailer; the page refreshes when it ends. The body is edited
in an editor, never here.

The project is a docs store, dsm's `--repo <wsm repository id>`. **In an organisation it is known
from the path** (anfs-r569a): the pages are a space's resources, `/<org>/<space path>/items` (the
root space's at `/<org>/items`, a subspace's at `/anfs/technical/items`, a nested one's at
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
(Minitest: `items_test.rb`, `docs_test.rb`, `questions_test.rb`, ...), with the ui's bundle and recorded
`dsm`/`wsm` JSON (`ui/test/fixtures`), each keyed by the read's method and params
(`["dsm.item.list", { "repo" => repo }]`): `core/containers/ui/bin/plugin-test packages/dsm/ui` (the sidebar's JS is
anfs/ui's, tested there).

## Changes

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
  (`GLOSSARY.md` at a store's root, `dsm doc create --type glossary`), the consumers' glossary of the
  tree (`glossary.consumers`), `[lint: glossary]` and `[lint: vocabulary]`
  (`glossary.vocabulary`); the `info` severity and `dsm lint --info`.
- **0.51.0-dev.4**, 2026-12-22 (anfs-lpqdz): `bench/profile`; `dsm list --json` with filters and
  with `--up` made by SQLite, as the unfiltered list was (the same bytes); the graph's blocked,
  depth and unblocks for the list go from SQLite through graph.sh's awk to SQL with no bash loop
  over the items.
- **0.2.0**, 2026-12-20: the records pages in the ui are dsm's (`ui/`, moved here from the workflow's
  plugin: the same URLs and rail entries; the space page's section is Records, the guard is the
  workflow's); the Documents page's filter box has the shared ×; `dsm migrate --commit --item <id>`.
- **0.1.0**, 2026-12-20: dsm, the records of a docs store as their own tool: the format (2.5),
  the store finder, the index and search, questions, the register. `.anfs/store.yml`,
  `Dsm-Item:` and the commits' map; `stores.also`; a register-only store; `dsm migrate`.
