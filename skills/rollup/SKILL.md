---
name: rollup
description: "Write a parent space's rollup over the reports of the spaces below it, for its owner, from the facts dsm gathers of them (dsm fact list --reads subspaces), checked (anfs report check) and written as a report record (anfs/report) through dsm. Use when a routine's step runs it (the rollup routine, which several spaces may name) or the person asks for a rollup of a space's subspaces; not for one space's own summary (weekly-summary)."
---

# Rollup

One report of a space over a window, written as a record of its document store: kind `report`,
the schema `anfs/report` (this skill's `skill.yml` `schemas:`, added to a space's store when the
skill is installed there). The facts are gathered with no AI by dsm; you write the narrative;
the checks hold it to the facts; dsm writes the record. Never write a store's file yourself.

## The reader and the sections

The reader is the parent space's owner, who sees the spaces below it only through their reports.
The facts' `subspaces` hold each space below and the reports it wrote in the window: their
fields (the window, the counts, the findings, the scores) and their body. Do not repeat the
process those reports ran: read them, and say what they add up to. A space below with no report
in the window is a finding (`silent`); say so plainly.

**Sections, in order** (leave out one with nothing in it):

- `## Across the spaces`: two or three sentences: what moved, where, and the overall state.
- `## By space`: one bullet per space below, its name in bold: what its report says was done,
  what it says is waiting, and its findings' counts when it has any.
- `## Needs you`: what waits on the owner across the spaces, most urgent first.
- `## Next`: one or two sentences.

## Rules

1. **State nothing the facts do not support.** No guess, no filler, no praise. When the facts are
   thin, the report is short. When a fact is unclear, leave it out or say what is not known.
2. **Every commit, version and item you name is in the facts**, written as there (a commit by its
   short hash, a version as `1.2.3`, an item by its id). The trace check refuses it otherwise.
3. Group by what was achieved, not by repository; the most important first.
4. Commits on branches not merged are work in progress, not done.
5. What waits on the owner comes from the facts' `waits` (the records' own words) and from what
   the commits and documents say is left for them; do not invent steps.
6. The findings are the reconcile's (`reconcile.findings`): the appendix lists them. Do not repeat
   them; say what they mean for the reader when it matters (a claim with no evidence is not done).
7. Plain Markdown: `##` headings, short paragraphs, bullets; no tables, no closing summary, no
   sign-off.

## How it is written

Run by a routine (`agm routine run rollup`), the facts are the file its `facts` step wrote, given
as this step's input `facts`; do not gather them again. By hand, when the person asks for one:

```sh
dsm fact list --entry rollup --definition anfs/rollup --title "Rollup" --reads subspaces \
  --since-first 7d --appendix findings --json > facts.json
```

The window starts where the last report of the entry ended (no gap, no overlap), else
`--since-first` before now; `--since` and `--until` give it instead. `nothing: true` in the facts:
nothing was done, write no report and say so.

1. Read the facts (`jq . facts.json`): `reconcile` (claims, findings, scores), `groups` (commits
   by item), `versions`, `docs`, `waits`, `subspaces` (a rollup's).
2. Write the body (the sections above) to `body.md`.
3. Put the draft together, its front matter the facts' `report` (the fields `anfs/report`
   declares, counted by dsm: never change them), then the facts' `heading`, your body and the
   facts' `appendix`:

   ```sh
   { echo ---; jq '.report' facts.json | yq -p json -o yaml -P; echo ---; echo
     jq -r '.heading' facts.json; echo; cat body.md; echo; jq -r '.appendix' facts.json; } > draft.md
   ```

4. Check it: `anfs report check draft.md --facts facts.json --checks trace`. Each finding
   is a line to fix in `body.md`; put the draft together again and check until it passes.
5. Write it: `dsm document create --kind report --from draft.md --json` (`--commit` only when the
   routine or the person says so). Print its JSON result as your last line: the routine records
   the report's id and path from it.

Its settings (`skill.yml` `settings:`) are this skill's defaults, which a routine's steps give
again: reads `subspaces`, checks `trace`, since `7d`, appendix `findings`.
