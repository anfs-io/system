---
name: rsm-reports
description: Read and set up a space's reports with rsm - report definitions (a source's report-definitions/<name>/report.md), a space's entries (its space.yml's rsm.reports), the facts a report would state (rsm fact list, gathered with no AI), and the reports written as records of the document store (reports/<id>-<slug>.md, Quire's document of kind report). Use when asked what a space did over a time, whether its records match its repositories, which reports a space runs or what one would say, to read a report or its findings, to add an entry, or to write or check a report definition. Not for writing a report on your own initiative (only when the person asks), nor for a space's context (the cxm skill) or its items (the wim skill).
---

# Reports (rsm)

A **report** is what a space did over a window, checked against its repositories: a record of
its document store, written by rsm from a report definition. rsm gathers what the store claims
(items done, dropped, added, decisions, what waits on the owner) and what the repos show (the
window's commits by their `Dsm-Item:` trailer, versions, branches not merged), reconciles the two
into findings, counts the scores and writes the record. The store and its files are dsm's (the
`dsm` skill); what a report is, field by field, is Quire's document of kind report (`quire show
--kind report`). `rsm help
reports` and `rsm help narrative` are the manual; every command has `-h`.

## The rule: written when the person asks

`rsm run` writes a record in the store. Run it only when the person asks for a report, never on
your own initiative, and never `--commit` or `--notify` unasked. Reading is always fine: `rsm
list`, `rsm show`, `rsm entry list`, `rsm fact list`, `rsm activity show`, and `rsm run -n` (it
says the window, the report and the counts, and writes nothing).

## Report definitions

A definition is a resource of a source: `report-definitions/<name>/report.md`, one folder each.
Its front matter holds the settings, its body what the narrative's writer is told (the reader,
the sections, in order). The same name in two sources: the higher-priority source's wins. A
report names its definition as `<source>/<name>` (`anfs/weekly-summary`).

- `rsm definition list` (`DEFINITION AUDIENCE DESCRIPTION`; `--json` adds `path`, `shadowed`),
  `rsm definition show <definition>` (its settings, its source, what it shadows).
- core ships four, generic: `weekly-summary` (the owner, outcomes in plain words), `rollup` (the
  owner of a space with spaces below it), `release-notes` (the people who use what the space
  ships), `digest` (an agent starting work in the space, every item by its id).
- The settings, in a definition or again in an entry (the entry's win): `title`, `audience` (a
  seat's role, default `owner`), `reads` (`[space]`, `[subspaces]` or both), `checks` (`trace`,
  `internals`, `percent`), `waits` (`none`, `blocking`, `all`), `since` (the first window's start,
  default `7d`), `appendix` (`findings`, `counts`, `none`), `severity` (a check's weight:
  `{claim: minor}`), `repos`, `subspaces`, `subspace_report`, `schedule` (`daily 06:00`, `weekly
  mon 06:00`, `every 6h`). A key outside these is one rsm does not read.
- Writing one: copy the shape of core's (`rsm definition show digest` gives its path), put it in
  the source the person names, never in core for an opinionated one, then `rsm definition
  validate <definition>` and fix each fail.

## A space's entries

Which reports a space runs is its `space.yml`'s `rsm:` block (rsm's alone; its schema is the
package's `section.schema.yml`, which `wsm validate` checks):

```yaml
# rsm: the reports the space runs
rsm:
  reports:
    - name: weekly              # the entry; its reports' entry: says it
      report: weekly-summary    # the definition (default: the name)
      repos: [app]              # of the space's repos (default all)
      waits: blocking
```

`rsm entry list` (`ENTRY DEFINITION AUDIENCE READS LAST`) lists them and where each one's last
report ended. A name no entry has but a definition has runs that definition as it is (`rsm run
-n digest`). An entry is an edit of space.yml: propose it to the person; the space's source and
its guard decide where it is committed.

## Facts: what a report would state

- `rsm fact list <entry> [--since] [--until]`: the entry's window, its claims, evidence, findings
  and scores, with no AI (`--json`: what the narrative is given). The window starts where the
  entry's last report ended (`window_to_at`, each repo's commit in `window_to_commits`): no gap,
  no overlap. With none, the definition's `since`.
- `rsm activity show [--since] [--until] [--repos a,b]`: what the space did, with no entry and no
  reconcile (commits by trailer, versions, branches, items, decisions, events).

The findings, each with one fix: `claim` (an item done that no commit names beyond its own
record), `untrailered` (commits with no `Dsm-Item:`, one per repo), `unknown-item` (a trailer
naming no item of the store), `undocumented` (done, and no document changed), `silent` (a child
space with no report in the window), `narrative` (what the checks still found in the prose). The
scores are counted, never estimated: `claim_accuracy`, `coverage`, `docs_accuracy` (null: not
built yet), `misses_count` (what the last report missed).

A finding is a fact, not a judgement: answer one with its fix (attach the commits, reopen the
item, correct the trailer), never by editing a report.

## Reading reports

- `rsm list [entry]` (`REPORT NAME ENTRY FINDINGS COVERAGE`, oldest first; `--json` its view's
  rows, as `dsm list --view rsm` gives them), `rsm show <report>` (by id or path).
- A report is a record: `reports/<id>-<slug>.md` in the store, its id the store's, its name
  derived (its title and the day: `Weekly summary, 2026-12-15`), never stored. `dsm show <id>`
  reads it as any record, `--text` its file, `--url` its link for the person.
- It is `type: document, kind: report`; a store's written before Quire 3 (`type: report`) are
  moved once by `rsm migrate` (`rsm validate` warns of each).
- Its fields are flat (Quire's kind report, `wim type show document`): the window (`window_from_at`,
  `window_to_at`, their commits), the items (`done_item_ids`, `dropped_item_ids`,
  `added_item_ids`), the counts (`*_count`), `findings` (`check`, `severity`, `subject`, `detail`,
  `fix`), the scores, and a rollup's `child_report_ids`. Below its front matter: the narrative,
  then rsm's appendix.
- An item's reports are derived from `item_ids`, never stored: `dsm show <item>` shows what
  names it.
- `rsm validate [report...]` checks a written narrative against its window's facts, gathered
  again (`trace.commit`, `trace.version`, `trace.item`, `internals`, `percent`; each a fail).

Never edit a report's file: it is a snapshot. A wrong one is written again over the same window
(`rsm run <entry> --since ... --until ... -f`, its id and file kept), when the person asks.

## The narrative

`ANFS_RSM_NARRATIVE` (`rsm config list`) is the command that writes the prose: the prompt on
stdin, Markdown on stdout. Unset, rsm writes the counted sections only. rsm names no model or
agent; setting it is the person's (`rsm config set`), not yours.
