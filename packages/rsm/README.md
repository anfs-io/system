# rsm — report suite manager

A space's reports: what its document store claims was done, checked against what its repositories
show, written for a reader as a record in the store. A report is Quire's document of kind report
(`type: document, kind: report`; `quire show --kind report`, QUIRE.md in anfs/quire): its id the
store's, its name derived, its fields flat, read and checked through core's reflection library
(`lib/anfs/quire.sh`); rsm keeps the kind (`reports`, `reports/<id>-<slug>.md`) and its
behaviour (the reconcile, the narrative, the run), dsm its files.

Every report runs one process over a window, from where the last report of its entry ended to
now:

1. **Claim.** What the document store says happened: items done, dropped and added (wim stats
   show's for the window: wim counts, rsm reads; padlock, anfs-60e8g, Q14), decisions, documents,
   what waits on the owner.
2. **Evidence.** What the space's repos say: the commits of the window, grouped by their
   `Dsm-Item:` trailer, version bumps, branches not merged, events.
3. **Reconcile.** Each difference is a finding with one fix, weighted blocking or minor, and the
   scores are counted, never estimated.
4. **Write.** The narrative for the report's reader (a command you name; none: rsm writes the
   counted sections), checked against the facts, then the record, its fields for agents and the
   next report.

The stores, their repos and the spaces below are dsm's, and so are a store's documents and
records, which records a commit's trailers name, and a report's file; its items and units are
wim's; what a report is, Quire's: rsm asks their commands (`dsm store show`, `record list`,
`record create`, `record update`, `show --text`, `question`, `git history ls`; `wim list --at`,
`wim list --kind unit --at`; Quire's document type through `lib/anfs/quire.sh`; `depends: [dsm, wim,
quire]`), never their files
or wsm's layout (anfs-860hm: one tool keeps each kind).

## Install

```bash
ppm install anfs/rsm
```

## Commands

| Command | What it does |
| --- | --- |
| `rsm list [entry]` | The reports written in the store: `REPORT NAME ENTRY FINDINGS COVERAGE`, oldest first by their window's end (`--json`: the rows of its view, `views.sql`, as `dsm record list --view rsm` and dsmd give them) |
| `rsm show <report>` | One report, by its id or path: its fields as written and its name, derived |
| `rsm migrate [-n] [--commit] [--item id]` | Move the store's reports written before Quire 3 (`type: report`) to `type: document, kind: report`, nothing else changed (`dsm record update`); `rsm validate` warns of each not moved |
| `rsm definition list` | The report definitions in the sources: `DEFINITION AUDIENCE DESCRIPTION`, the definition its `<org>/<name>` (`--json`: `definition`, `audience`, `description`, `path`, `shadowed`) |
| `rsm definition show <definition>` | One definition's settings, its source and the sources it shadows |
| `rsm entry list` | The space's entries (`space.yml`'s `rsm.reports`): `ENTRY DEFINITION AUDIENCE READS LAST` |
| `rsm fact list <entry> [--since] [--until] [--repos a,b]` | The facts of the entry's window, gathered with no AI: claims, evidence, findings, scores (`--json`: what the narrative is given); `--repos` in the entry's `repos:` place (a name, or a clone's path: vrm's gate names a release's parts) |
| `rsm activity show [--since] [--until] [--repos a,b]` | What the space did in a window, with no entry and no reconcile: its repos' commits by trailer, versions, branches, the store's items and decisions, the events (`--json`: what other tools read; cxm does) |
| `rsm run <entry>... [-n] [-f] [--repos a,b] [--commit] [--notify]`; `rsm run --due [-a]` | Write the reports: a record each, `reports/<id>-<slug>.md` in the store (`dsm record create`: the id the store's) |
| `rsm validate [report...]` | A written report's narrative against its window's facts, gathered again (the store and its repos' history): its checks' findings (`trace.commit`, `trace.version`, `trace.item`, `internals`, `percent`), each a fail; none named: every report of the store; `rsm run` checks a draft with the same rules. The validate group's rows: `THING RULE STATUS DETAIL` |
| `rsm definition validate [definition...]` | The definitions' `report.md`: its front matter as rsm reads it (each setting, `since:` a time, `schedule:` one rsm runs), a key it does not read, a body; static, `--staged` at pre-commit |
| `rsm config list \| set NAME=value` | rsm's settings |

Every command is in the toolkit API (`rpc: true`: `rsm.report.list`, `rsm.report.show`,
`rsm.report.migrate`, ...; the reads by their verbs). anfsd answers `dsm.record.list {view:
rsm}` from dsmd's index, as wim's.

The store is `--store`'s (any of its names: its id, its wsm repository id, its label: `dsm store
list`) or `--space`'s, else the current directory's, else the only one. `rsm help reports` and `rsm help narrative` are the manual.

Exit codes: 0 done; 1 not found, or a report written with findings, or held by them (`waits:`);
64 usage; 69 unavailable (no dsm, no quire); 73 a report of the entry with the same end exists
(`-f` writes it again, its id and file kept).

## Report definitions

A source's `report-definitions/<name>/report.md`, one folder per definition (room beside it for a
rubric, examples, a judge's calibration later). The same name in two sources: the higher-priority
one is the definition (`rsm definition list --json`'s `shadowed`; `rsm definition show
<source>/<name>` reads a shadowed one). The front matter holds its settings, the body what the
narrative is told: the reader, the sections. A report names its definition as `<source>/<name>`
(`report_definition: anfs/release-notes`), a plain value.

```markdown
---
title: Weekly summary
description: "What a space did in its window, for its owner: outcomes in plain words"
reads: [space]
checks: [trace, internals]
since: 7d
appendix: counts
---

The reader is the space's owner ... **Sections, in order:** ...
```

core ships four, generic (none names a role):

| Definition | Reads | Checks | For |
| --- | --- | --- | --- |
| `weekly-summary` | the space | trace, internals | the owner, outcomes in plain words (an entry's `checks: [trace]` lets the internals in) |
| `rollup` | the child spaces' reports | trace | the owner of a space with spaces below it |
| `release-notes` | the space | trace | the people who use what the space ships |
| `digest` | the space | trace | an agent starting work in the space |

### The resource standard

Of the six parts (core AGENTS.md, "Resources: the standard"): 1, one folder per resource
(`report.md` the marker), and 2, source priority, are rsm's now. Definitions are read where they
are, never installed, so 4 (install by address) and 5 (live links) have nothing to act on yet;
3 (`from:`) and 6 (a skill for writing one) are plan anfs-esvxe's next slices.

## A space's reports

`space.yml`'s `rsm:` block is rsm's (its schema `section.schema.yml`, which `wsm validate` checks;
anfs-98gdy), its `reports` the entries:

```yaml
# rsm: the reports the space runs
rsm:
  reports:
    - name: weekly              # the entry; its reports' entry: says it
      report: weekly-summary    # the definition (default: name)
      repos: [app, infra]       # of the space's repos (its tree, its source: entries too); default all
      waits: blocking
    - name: rollup
      subspaces: [acme/eng]     # the spaces below it reads (default: every one)
      subspace_report: weekly-summary
```

A name with no entry, that a definition has, runs that definition as it is (`rsm run digest`).

| Setting | Default | What |
| --- | --- | --- |
| `title` | the name | the report's title |
| `audience` | `owner` | the seat it is for, a role: the space's owner when none is given |
| `reads` | `[space]` | `space` (the store's claims, its repos' evidence), `subspaces` (their reports, through dsm), or both |
| `checks` | `[trace]` | of the narrative: `trace` (every commit, version and item it names is in the facts), `internals` (no tool, path, address, host, commit, version or id), `percent` (no percentages) |
| `waits` | `none` | `none`: it goes out listing its findings; `blocking`: held while a blocking finding is open; `all`: while any is |
| `since` | `7d` | the first window's start, when the store has no report of the entry |
| `appendix` | `findings` | what rsm adds below the narrative: `findings` (each, with its fix), `counts`, `none` |
| `severity` | claim blocking, the rest minor | a finding's weight, by its check |
| `repos`, `subspaces`, `subspace_report` | all, all, any | an entry's narrowing |
| `schedule` | none | when the entry is due: `daily 06:00`, `weekly mon 06:00`, `every 6h` (lib/anfs/schedule.sh); `rsm run --due -a`, which anfsd runs every 15 minutes (rsm's `meta.schedule`), runs those due |

The repos are the space's (`repositories`, its `source:` entries too, as dsm finds them for the store) and
the store itself, never a guard's coverage.

Narrowed to code repos (`repos:` or `--repos` names them, and not the store), the report's items
are those repos' (anfs-5a2ey): an item is in it when a commit of one of them names it (its
`Dsm-Item:` trailer, whenever it was made, or a commit of the window), or its `repo_names` name one.
The others are left out of every fact: the claims and the reconcile, the items and their
evidence, the store's commits, documents, decisions and waits. So one repo of a store reports, and
releases, its own work, and no other item's title. Naming the store keeps every item.

## The reconcile

An item's id in a commit's message or a report's text is found by the store engine's grammar
(`id_pattern` of `dsm store show --json`: anfs-89xei), never a copy of it.

| Finding | When | Fix |
| --- | --- | --- |
| `claim` | an item done in the window, and no commit names it beyond its own record (a store commit that changes only items' files, their questions or the units is no evidence) | reopen it, or attach its commits |
| `untrailered` | commits of the window with no `Dsm-Item:` (one finding per repo) | attach them, or create the item |
| `unknown-item` | a trailer with the store's prefix naming no item | correct the trailer, or create the item |
| `undocumented` | an item done whose commits outside the store change no document (`*.md`, `docs/`, a README) | check the docs that describe it |
| `silent` | a child space with no report in the window (a rollup) | run its reports |
| `narrative` | what the checks still found in the narrative after its retries (minor) | write it again |

Evidence is any commit of a repo's branch, up to the window's end, whatever its date: work done
before an item was closed backs it (`dsm git history ls <item>`: the store's map of its commits from before
dsm count too).

Scores, counted: `claim_accuracy` (items done that commits back, over items done),
`coverage` (commits with a trailer, over all), `docs_accuracy` (null: the docs-checking step is
not built), `misses_count` (the last report's window reconciled again now: the findings it did
not list). A rollup adds up its child spaces' counts.

## The report

A record of the store, Quire's document of kind report (`quire show --kind report`; QUIRE.md, "The
report", has every field), each value checked by Quire before it is written: written by `dsm record create --type reports --from` (the store gives its id, its
file the kind's place, `reports/<id>-<slug>.md`, the slug its name's), read back through `dsm
record list --type reports` and `dsm show <id> --text`. Its fields are flat, named by the naming
standard (`_id`, `_ids`, `_at`, `_count`; no map of rsm's own: cowboy, anfs-stvz8), in the kind's
order:

```yaml
type: document
kind: report
id: acme-x7k2                          # the store's: no meaning in it
title: Weekly summary                  # its definition's title
description: "acme: 2 done, 3 commits, 2 findings (1 blocking)"
created_at: "2026-12-15T06:00:00+08:00"
generated: {by: rsm, at: "2026-12-15T06:00:00+08:00"}
item_ids: [acme-d0n1, acme-n0ev]       # done and dropped: an item's reports
report_definition: anfs/weekly-summary # <source>/<name>
entry: weekly-summary                  # the space's entry
space_id: acme
store_id: 2d3abb6b76                   # the store's id
audience: owner
window_from_at: "2026-12-15T00:00:00+08:00"
window_from_commits: {}
window_to_at: "2026-12-15T06:00:00+08:00"
window_to_commits: {app: ffa3ba4d6160, docs: 2c7cd8d42423}
done_item_ids: [acme-d0n1, acme-n0ev]
dropped_item_ids: []
added_item_ids: [acme-w41t]
decisions_count: 1
claims_count: 2
backed_count: 1
commits_count: 3
trailered_count: 2
blocking_count: 1
minor_count: 1
findings: [{check: claim, severity: blocking, subject: acme-n0ev, detail: ..., fix: ...}, ...]
missed_findings: []
claim_accuracy: 0.5
docs_accuracy: null
coverage: 0.67
misses_count: 0
docs_checked: []
child_report_ids: [...]                # a rollup's: each report it read, {store_id, record_id}
```

Its name is derived, never stored: its title and the day it was written (`Weekly summary,
2026-12-15`). Then the title, the Period line, the body and rsm's appendix. The next report of the
entry starts at `window_to_at`, from each repo's commit in `window_to_commits` (a repo read from
that commit to the window's end, so no commit is counted twice or missed; with none, by time).

## The narrative

`ANFS_RSM_NARRATIVE` is a shell command line, run with `sh -c` in an empty temporary directory: the
prompt on stdin (rsm's rules, `~/.local/lib/anfs/tools/rsm/prompt.md`; the definition's body; the entry's
last report as the example; the facts as JSON), the body (Markdown) on stdout, exit 0. Its
environment adds `RSM_REPORT`, `RSM_ENTRY`, `RSM_AUDIENCE`. rsm names no model or agent: a package
that has one sets the command. Unset, rsm writes the counted sections (done, dropped, added, what
waits on the owner).

## Settings

`~/.config/anfs/tools/rsm/rsm.env` documents them; `rsm config set NAME=value` writes `rsm.local.env`.

| Setting | Default | What |
| --- | --- | --- |
| `ANFS_RSM_NARRATIVE` | empty | the narrative command (above) |
| `ANFS_RSM_NARRATIVE_TIMEOUT` | 900 | seconds it may run |
| `ANFS_RSM_RETRIES` | 1 | more tries, with the checks' findings |
| `ANFS_RSM_PLAIN_WORDS` | `core stack system docs dev events setup ui base` | words the internals check lets a plain report use |

How a report is written, checked and held is its definition's and its entry's, never this
machine's.

## Tests

`bats packages/rsm/tests/<file>.bats </dev/null` (rsm, facts, run, rollup, validate): a temp
HOME, this checkout's anfs, dsm, wim and quire, rsm's kinds and view declared as ppm's install
declares them, the stubs of dsm's helper; the narrative is a stub, no model is called.

## Not yet

`from:` and `rsm add <address>` (the resource standard's engine), the rsm skill, the judge, and
the docs-checking step (`docs_accuracy`, `docs_checked`): plan anfs-esvxe's slices 2 to 4.
