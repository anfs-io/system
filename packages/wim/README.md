# wim — work item manager

A space's work: its **items** (`records/<id>-<slug>.md`, type item: one file per piece of work, plan, bug, idea
or task), its **units** (`records/<id>-<slug>.md`, kind unit: a part of the project, its decisions, its feature catalog),
the blocked-by graph between items (`blocked_by_ids`) and what git says of each (its progress). wim keeps the items'
and units' fields; their files are kept in a space's document store by dsm (wim's kinds declare
`store: dsm`), so wim names no path and reads or writes no file of its own: it calls dsm's
commands (`dsm record list|show|create|update|commit|resolve`, `dsm git branch list`, `dsm store
show`). Whether an item is being worked on or merged is never written by hand: dsm reads it from
git, from the trailer `Dsm-Item: <id>` on the commits in the space's repositories. The rules are
dsm's [FORMAT.md](../dsm/FORMAT.md) (items 2.2, units 2.3, names 2.4, catalogs 2.7, the graph
7.1); `wim validate` checks the work's, `dsm validate` the store's.

## Install

```bash
ppm install anfs/wim
```

It depends on dsm (and sqlite3, through it).

## Commands

| Command | What it does |
| --- | --- |
| `wim list [--unit u] [--state s] [--kind k] [--tags t] [--blocked-by id] [--up] [--unblocked] [--limit n] [--after cursor\|--offset n]` | The records of the store you are in, its items unless `--kind` names a kind of Quire's document wim keeps (`unit`, `feature`, `decision`: below), each with its kind's columns. The items: `ITEM NAME KIND STATE PROGRESS UNIT TITLE`; `--json` every field (FORMAT.md 3.1's names: `unit_id`, `blocked_by_ids`, `created_at`), with what git and `blocked_by_ids` derive (`blocks`, `blocked`, `depth`, `unblocks_count`; which entries are open is a filter, `wim show` saying each one's state); all rows unless `--limit`, then `--after` the page's `next_cursor` or `--offset` n |
| `wim show <id\|name\|unit\|unit#slug\|path> [--url]` | One item (by its id or its name: `falcon`), unit or catalog row: its fields, its progress, its documents, what it names and what names it |
| `wim create --kind k --unit u "<title>"` | A new item with a fresh id and, when active, a name: a word of core's list no item has had, never reused (`--name`: its own); `--kind epic` an epic (no unit: it crosses them), `--field epic_id=<epic>` its epic |
| `wim update <id> <field>=<value>... [--note] [--if <version>]` (typed `set`) | An item's fields (any of Quire's item schema its kind has, checked by it), one commit with its trailer (`--if`: only if the item is at the `version` its show or list gave, else 75 and nothing written; a refused value names its field, under `--json` `{error, field, code}`): `state=` draft, ready, done or dropped (`closed_at:`, a log line), `priority=`, `unit_id=`, `blocked_by_ids=`, `needs=`, `tags=`, `name=`, `kind=` (by the new kind's rules; a kind with sections, a plan, gets the Spec, Plan and Tasks it lacks), `verified=true` or `=<actor>` (the person's review, a `{by, at}` entry; refused for an agent, 77: `x-quire-writer: person`), `title=` (its file renamed by the store's place), `epic_id=` (an epic, by id or name), `parent_id=` (its own kind, never a cycle; a subtask with no epic_id inherits its parent's); an epic's `state=done` is derived, refused; what the store's `quire.yml` validates is refused (1) |
| `wim log create <item> <text> [--more <file>] [--trailer <text>]...` | A line in the item's log, under today's entry; one commit, `Dsm-Item:` and each `--trailer` (`wim.log.create`) |
| `wim create --from <unit>#<slug>` | A catalog's row made an item (a plan unless `--kind`), the row's Item cell naming it |
| `wim list --unblocked` | What can start now: ready and not blocked, the first first |
| `wim graph show [<id>\|--unit u\|--all] [--format mermaid]` | The blocked-by graph (`blocked_by_ids`), as layers or a Mermaid flowchart; `--all` every open item (an edge or none); `--json`'s `ready_next_ids` (the open items whose only open entry it is), `in_scope`, `recommended` (`wim list --unblocked`'s head among the rows in scope, the text's Next line) and `reason` (elk, anfs-m8uj0, Q2, Q3) |
| `wim stats show [--unit u] [--since <n>d\|<date>\|<time>\|all] [--until <date>\|<time>]` | What the items say now (open by state, waiting, questions, blocked, ready now, active) and over a window (14d by default): its ISO weeks, the items created, done and dropped, lead time, work-in-progress age, answer time, the top 10 unblockers; created and closed when a commit made them (dsm's `record_changes`), done and dropped the item type's categories. One SQL query over the index; `--json` SQLite's object (`stats.schema.json` its keys' schemas). dsm's facts read it (dsm fact list; elk Q8, Q15, Q16 c) |
| `wim type show [item\|document] [--store s]` | A document type of the store: Quire's (`quire show item\|document`, anfs/quire) as the store applies it, read through core's reflection library (`lib/anfs/quire.sh`); `--json` its object whole, the schema with `x-quire-association` (the SDK's models read it). wim's kinds, states, lifecycles, capabilities and fields come from it |
| `wim list --kind unit` | The units (`type: document, kind: unit`): `UNIT STATE ITEMS OPEN DONE OBJECTIVE`; `wim show <unit>` the whole of one |
| `wim list --kind feature [--unit u]` | The units' feature catalogs, one row per feature in build order |
| `wim list --kind decision` | The units' decisions, newest first (the ADRs: `dsm document list --kind adr`) |
| `wim render [-n]` | Rewrite each unit's generated list of its items (its kind's `index` capability) |
| `wim migrate [-n] [--item id]` | Move the store's units to Quire 3 (`type: unit` written `type: document, kind: unit`), once, one commit |
| `wim count --store <store>...` | The items waiting on the person in many stores, in one call, each a count and its first rows, with the store's version (the ui's rail and Home; the questions and notices: `dsm count`) |
| `wim validate [dir] [-a] [--strict]` | The store's work against the format: each item's and unit's own rules, the units' lists, the catalogs, tags, `blocked_by_ids` (refs, cycles), the decisions, `needs:`, done items whose commits are not merged: `THING RULE STATUS DETAIL`; exit 1 on a fail (`--strict`: a warn too). The store's own rules (files, ids, aliases, links, refs, documents, the register, the glossaries) are `dsm validate`'s |
| `wim item\|unit validate [ref...] [--staged]` | Each item's or unit's own rules (front matter, type, id, title, kind, state, objective, fields): what core's pre-commit runs on the records a commit changes |

Every command has `--help`. Most take `--json`, and `--store` (any of a store's names) or `--space` to
address a store from anywhere, as dsm's do.

## The views

wim's rules (what is open, `blocked`, `blocks`, `depth`, `unblocks_count`, an item's progress
from its commits' `Dsm-Item:` trailers, its branches, what waits on the person) are SQL views over
dsm's index (`views.sql`, anfs-sujq3), run by `dsm record list --sql` (read-only, SQLite's safe
mode, the index current first): `wim list`, `wim show <item>`, `wim graph show` and `wim count`
read their rows and JSON from them, with no load of the store and no git. A store whose items name
an entry of no item of it resolves those first (`dsm record resolve`) and gives the views the
answer; a store whose catalogs' rows are named by commits (`Dsm-Item: <unit>#<slug>`), and a read
`--at` a revision, are read by the load below.

## The cache

A read the views do not answer loads the store's items and units from dsm (`dsm record list`, every field and what git
says of them) and derives the graph and progress itself. What it loaded is kept in
`$XDG_CACHE_HOME/anfs/tools/wim` (`ANFS_WIM_CACHE_HOME`) under the store's version, the one `dsm index --json` and
`dsm record show --json` give (the store's commit and a hash of what differs from it and of its
repos' branches): the load as a script, the files' tree, the list's rows and each item's line
(what a show reads). A later read of the store at that version reads them instead of loading
again; a commit, an edit or a new file moves the version, and the next read loads the store.
Nothing in it is not read again from dsm: deleting it loses nothing.

## Benchmarks

`bench/run` (vrm's perf step) and `bench/scale`: wim's reads (show, list, list.page, validate)
timed on dsm's synthetic stores (`packages/dsm/tests/synth.bash`) of 1k, 5k and 20k items. With
`ANFS_DSMD_BIN`, its dsmd set too (dsm's `bench/dsmd`): wim's view as dsmd answers it,
`dsm.record.list {view: wim}` and one item's row. Dev tooling: not installed.

## The work in the ui

`ui/` is a anfs/ui plugin (split from dsm's, anfs-rp3dk): a Linear-like front end on a store's
items for people who don't work in chat, the ui's Work place: Items (List, Board, Waiting on you),
an item's and a unit's page, Home's "Waiting on you" and the Work section of a space's page.
package.yml declares it (`meta: {ui: {plugin: ui}}`) and opens wim to `anfs rpc` (`meta: {rpc:
true}`). It reads and writes through the ui's Ruby SDK, by typed method (`plugin.read {
it.wim.item.list(store: repo) }`; a write `anfs.wim.item.update(...)`), and dsm's methods for what is
dsm's (an item's questions, `dsm.question.list` and `dsm.record.answer`; the store,
`dsm.store.show`). Its routes are the Roda conventions' (`standards/roda-apps.md`): `:item_id`
and `:unit` matchers, `item_path`, `unit_path`, `items_path`; a write is `PATCH /items/:id`. The
store a page reads is its path's, as dsm's pages (dsm's README, The records in the ui).

| Page | Path | What |
|---|---|---|
| List | `/items` | a table, one line per item: ID, Title, State, Kind, Priority, Unit, Waiting on (you, else the assignee), Updated (closed, else created), each header sorting the whole filtered list on the server (below); not grouped unless the sidebar's Group asks (state, unit, area); done and dropped left out unless a state filter asks (this week's folded at the bottom after the last page, all of them a link away); on a phone two lines a row and a Sort select; 50 a page (`?page=`, `?per=` 1-200: below); the store's items and those of the stores above it (`wim list --up`, anfs-hw0r8), a Store facet when there are two, each item linked (and written) in its own store |
| Board | `/items/board` | the filtered items: active (derived from git: read only), ready (what can start), blocked (ready, but an item of its `blocked_by_ids` is open: wim list's derived `blocked`, read only, each card saying what it waits on, the entries not done or dropped; the column only when one is), draft, done (the latest 30); on a phone one column at a time (`?column=`, Ready by default). A blocked draft is marked on its card |
| Item | `/items/<id>` | its breadcrumb (Work › Items › its id: Items goes back to the list, board, Waiting on you or unit it was opened from, as it was), its id, state and unit, the title, what it needs from you (the whole ask, once), then the body's sections as Markdown on the left and its properties on the right (folded under the title on a phone); its documents (its typed attachments, the documents naming it: type, title, what it concluded); its commits folded to a line ("11 commits, all merged"), then its Log. Its properties say Blocked by, Blocks, Depth and Unblocks; its **Dependencies** (`wim graph show <id>`, anfs-rbv2c) are a Mermaid flowchart, both ways (anfs/ui's diagram), then the same as layers, each item linked (mermaid's strict security makes no node a link), none when it has no graph |
| Unit | `/units/<unit>` | its objective and state, its items (the List's component over the items of the unit: open ones, sorted and paged in its own address; a link to `/items?unit=<unit>`), its feature catalog in build order (`wim list --kind feature --unit <unit>`: #, P, feature and what, area, state, the item or the row's slug; what each priority means), its documents (its own, its items' attachments, those naming its items) and its file's text; the dependencies of its open items (`wim graph show --unit <unit>`, as on an item's page); `/items/units/<unit>` redirects here |
| Waiting on you | `/items/waiting` | every project's `needs: person` items not done or dropped, the longest waiting first, each with its whole ask; on a phone one at a time (`?at=`, Previous, Next); then the messages for the person (`agm message ls --to person`, by name: `agm.message.list`), each with a button per answer its kind takes (an approval's Approve and Refuse, unhandled work's Redispatch and Dismiss: `POST /items/waiting/messages/<id>/answers` with `answer=`, which runs `agm message answer <id> <answer> --via ui -y` as the ui's job, the write grant; the browser confirms first; enabled for a writer only; a refusal is the job's last line under them; anfs-mhofg). Its count is on the ui's Work place, and the items are the first section of Home (the plugin's `attention`); both count with the one `wim count` call for every store (anfs-tfja3), and a store's list is read again only when its version moved |

**The filter sidebar** (List and Board, the same filters; anfs-oyg9s): beside the list, anfs/ui's
`Views::FilterSidebar` (the one Activity has, used through the plugin interface: `Views::Items::Sidebar`
subclasses it, and its script is the ui's, `facets` and `filter-sidebar`, not a copy). A search over
id and title (`/`); every filter's choices as checkboxes, each with how many items it would show given
the other filters (a long list, units or tags, has a search of its own, in the page), the ticked left
out or shown only by the link beside its title (`not=<key>`); on the List **Group** (none, the
default, state, unit, area when an item has an `area/` tag: Linear's). The count and Clear are in the
page's header with the tabs, fixed above the sidebar and the list on a desktop. On a desktop the sidebar's « or the arrow at the table's top-left corner folds it away (the
arrow then brings it back), kept per browser for every page that has one; on a phone it is a sheet
the Filters button opens. Filtered here, over the one `wim list` read (`ui/lib/filters.rb`, anfs/ui's `Anfs::Facets`: the parse, match, counts and links Events' filters share), not by passing wim
its flags: the choices and counts need every item anyway, and one cached read serves every change.
The filters are declared once (state, kind, unit, priority, needs, blocked: yes or no for an open item, wim's derived `blocked`; assignee, tags), only declared
params are read and a value must be one of its filter's choices (from the items; `none`: no value),
so nothing else reaches a match or a link. **The URL is the view** (share it, bookmark it: saved
views): `?state=ready&state=draft&unit=ui&not=unit&q=rpc&group=unit&sort=updated&dir=desc` (repeated or comma lists;
`not=<key>` or wim's leading `^` negates; filters AND); which store is the path's, never the
query's. The sidebar is a GET form reloading the page's Turbo frame
with `data-turbo-action="advance"` (the address bar and Back follow); a box sends it as it is ticked,
the search after a pause, and the focus comes back after; without JS its Apply button sends it.

**Order** (anfs-6vcb): a header of the List is a link (the ui's `Views::SortHead`: `aria-sort` and an arrow on the sorted one) to `?sort=<column>&dir=asc|desc`, its first click A to Z (Updated's the newest first), the sorted one's the other way, from page 1; the whole filtered list is sorted (the ui's `Anfs::Sort` over `ui/lib/sorting.rb`'s columns) before it is paged, and grouped, within each group. State sorts as the board reads (active, ready, blocked, draft, done, dropped), Priority as a number (none last either way), Waiting on with you first, Updated by date; ties the latest changed first, then by id. The default is Priority, the most urgent first, and is left out of links. On a phone the headers are hidden and a Sort select (the column and the order) makes the same choice. Every item link carries the page it is on as `?back=` (the ui's `Anfs::Back`; `DsmUi.back` takes only an Items page), so the item's breadcrumb goes back to it as it was.

**Pages** (anfs-i1rk): the List shows 50 items a page with the ui's pager (`Anfs::Pager`, pagy's
maths; `Views::Pager`, ruby_ui's Pagination: core/containers/ui's README), `?page=2`, `?per=` 1 to
200, kept with the filters in every link and the sidebar's form (a changed filter starts at page 1).
What is paged is the filtered list in its order, and when grouped in its grouped order: the groups are within the page, a group's
header counts all of it, and one that began on the page before says "continued". The Board is not
paged (its columns; Done the latest 30). wim is read whole and paged here: `wim list` pages
(`--limit`, `--after`: anfs-2osq0), but the sidebar's counts and the groups need every item whole.

**The answer panel** (the item page, writing through dsm's methods; anfs-nvjor): on an item's
page, beside the document (above its properties in the side column; above the body on a phone), the
item's questions (`dsm question list <id>`, `dsm.question.list`), each a form of its own: a
checkbox for bool (unticked is No), a select, checkboxes for multi, a textarea for text, and a note.
Save is `POST /items/<id>/answers` (q, value, note; act answer or discuss), a job running
`dsm.record.answer` (`dsm answer <id> <Q> --store <store> [--note ...] [--discuss] -- <value>`: wim's
plugin's action `answer`, its `ui/lib/questions.rb`, a typed call of the ui's Ruby SDK): one commit,
then `question.answered`, which wakes the asker's `dsm wait`. A question saved is saved alone (the
rest stay open); answered ones say by whom and when and can be changed; Discuss sends one back to a
conversation. Read-only elsewhere.

Keys (`?` lists them): J/K move, Enter opens, `/` searches, F adds a filter, S sets the state (draft, ready, done,
dropped), P the priority (0-4), ⌘K every verb for the selection, ⌘. copies the id, ⌘⇧. the
branch name (`<id>-<slug>`, a branch dsm derives progress from), Esc goes back. A write is one
job (Activity) running `wim.item.update` (`wim update <id> state=<state> --store <store>`, or
`priority=<n>`): one commit, with the trailer; the page refreshes when it ends. The body is edited
in an editor, never here.

Its tests (Minitest: `items_test.rb`, `graph_test.rb`, `questions_test.rb`, ...), with the ui's
bundle and recorded `wim`/`dsm` JSON (`ui/test/fixtures`), each keyed by the read's method and
params: `core/containers/ui/bin/plugin-test packages/wim/ui`.

## Changes

- **0.53.0-dev.1**, 2026-12-31 (flannel, anfs-c340b; cnfs's report a5dc3147): `wim migrate` is a
  batch: each unit written with the index as it is (`dsm record update --no-refresh`), one that
  fails said and the rest moved; the index brought current once, after the commit (again, then
  rebuilt; its failure a warning, the move kept); a rerun commits the units an earlier run moved
  and left uncommitted (`type: document, kind: unit` written, `type: unit` at HEAD).

- **0.53.0-dev.1**, 2026-12-31 (cove, anfs-cfjg3; yardstick, anfs-6blnc Q1, Q2; crag Q14): wim on
  core's reflection library (`lib/anfs/quire.sh`): Quire's item and document types read at run
  time (kinds, fields, required ones, references, lifecycles, capabilities), no list of wim's own
  (the unit's states and fields, update's fields, the validates, the store's model). A unit is a
  document of kind unit (`type: document, kind: unit`): `wim migrate [-n]` moves a store's units
  once, and `validate` warns on one not moved. The per-type commands folded into the verbs and the
  kinds' capabilities, none kept: `unit list`, `feature list`, `decision list` are `wim list
  --kind unit|feature|decision` (each its kind's columns, `--table-kind` and `cli_table_as`; a decision's
  `kind` is `decision`, a feature's `file` its `path`, its `done` gone: its state says it);
  `unit show` is `wim show <unit>`; `unit render` is `wim render`; `item-type show` is `wim type
  show [item|document]` (`wim.type.show`); `promote <id>` is `wim update <id> kind=plan` (the
  sections capability adds what it lacks) and `promote <unit>#<slug>` `wim create --from`;
  `verify` is `wim update <id> verified=true|<actor>` (refused for an agent by the schema's
  `x-quire-writer: person`). `update` takes any field of the schema its kind has, checked by it.
- **0.53.0-dev.1**, 2026-12-31 (crag, anfs-e1zqi, Q2, Q5, Q10; cnfs's report f7878792): a subtask
  inherits its parent's epic (Quire's `x-quire-inherit: parent_id` on `epic_id`), derived and
  never written: `wim show` says `Epic: <id> (<name>: <title>; from its parent)`, the list's key
  `effective_epic_id` (its own or inherited) is what `--epic_id` matches, and a store's
  `validates` presence counts it; an own epic other than its parent's is a warning (`inherit`).
  An epic's rollup, the `rollup` capability Quire's `item.yml` declares on kind `epic` (`under:
  [epic_id, parent_id]`): its PROGRESS `n/m` (the items under it, through `epic_id`, inheritance
  and its child epics, done or dropped of all; `rollup_count`, `rollup_done_count`) in `wim show`
  and `wim list --kind epic`; its STATE done when they all are (derived: it satisfies what it
  blocks; `wim update <epic> state=done` refused, 1; one written done by hand a warning,
  `rollup`); nothing under it, not done. `wim update` takes `kind=` (the new kind's rules from
  the schema: a field it cannot have, its `parent_id`, the items naming it, a done it would
  derive: refused, naming them; a line in its log) and
  `title=` (its heading follows, its file renamed by the store's place, `records/<id>-<slug>.md`,
  in the same commit: dsm record update's).
- **0.53.0-dev.1**, 2026-12-31 (yardstick, anfs-6blnc, step 1; crag, anfs-e1zqi): epics. Kind
  `epic` (Quire's item type), `epic_id` (an epic, on a plan, bug, idea or task) and `parent_id`
  (an item of its own kind, never a cycle), checked by reflection over the schema's
  `x-quire-association` (`kind:`, `same_kind:`) and `x-quire-kinds` on `wim create --field`,
  `wim update <id> epic_id=<epic>` and `wim validate`; `wim list --epic_id <id|name>` (the keys
  `epic_id`, `parent_id`; `--columns=...,epic_id`); `wim show` of an epic lists its `items` and
  `children`, of an item its Epic and Parent; package.yml's `links:` gain both. A store's model:
  its `quire.yml`'s `item.validates` (presence, inclusion, format, length; `if:`/`unless:` a
  category), checked (a field Quire's schema lacks refused, naming it: `quire` rows), in `wim
  type show --json`'s `validates` (the SDK's models read it), applied by create and update
  (1, naming the field) and `wim validate` (`validates`, a fail per item that breaks a rule).
- **0.53.0-dev.1**, 2026-12-30 (anfs-89xei): the items' kind declares `roles:` (`{state: state,
  closed: closed_at, unit: unit_id}`) and the units' `{state: state}`, the fields dsm reads for what
  they are; wim's id grammar is dsm's (`id_pattern` of `dsm store show` or `dsm index --json`, asked
  once a run), never a copy.
- **0.53.0-dev.1**, 2026-12-30 (anfs-m8uj0, dill's phase 1): `wim graph show --all` and its
  `--json` keys `ready_next_ids`, `in_scope`, `recommended`, `reason` (its text ends with `Next:`);
  `wim stats show` (kind `stats`), what a store's items say now and over a window, from dsm's
  `record_changes`; its rows printed with no subshell each.
- **0.53.0-dev.1**, 2026-12-30 (anfs-s8q3a, anfs-m8uj0): wim's ui plugin holds no part of Quire:
  its states, closed states and priorities are each store's item type's (`WimUi::Workflow`);
  `/items/graph` and `/items/stats`, the plain pages, Graph and Stats under Items in the rail.

- **0.53.0-dev.1**, 2026-12-29 (anfs-2zt2u): blocked by, one word for the relation (FORMAT 3.1):
  `after_ids` is `blocked_by_ids` (`wim update <id> blocked_by_ids=`, `wim create --blocked-by`,
  `wim list --blocked-by`, which was `--after-item`; `--after` stays the page's cursor), `blocks`
  its inverse; the derived list of the open entries (`--json`'s old `blocked_by_ids`) is gone,
  which are open a filter by their states (`wim show` says each entry's; the ui filters by the
  states it has); the marker `**Waiting on:**` (`[lint: waiting]`), `[lint: blocked-by]` (was
  `after`); package.yml's `links: [blocked_by_ids]`. The ui: an item's After is gone (its Blocked
  by is every entry).
- **0.52.0-dev.1**, 2026-12-29 (anfs-gzh5w): FORMAT 3's names (the naming standard, Rails
  conventions): an item's `unit_id`, `after_ids`, `name` (one word; old names are gone),
  `created_at` and `closed_at` (times), `repo_names`; `assignee`, `report` and `issue` are gone.
  The JSON follows (`name`, `blocked_by_ids`, `unblocks_count`, `done_tasks_count`,
  `tasks_count`; `aliases` is gone), `--alias` is `--name`, `wim set` takes the fields' names
  (`unit_id=`, `after_ids=`, `name=`); `--unit` still filters. A store below format 3 is refused
  (its migration, `dsm migrate --to 3`, gone since anfs-89xei).
- **0.52.0-dev.1**, 2026-12-26 (anfs-rp3dk): wim, the work half of dsm as a tool of its own: the
  items, units, their graph and progress; the same commands, rows and JSON as dsm's (`wim list`
  is what `dsm list` was), its records' files kept by dsm.
