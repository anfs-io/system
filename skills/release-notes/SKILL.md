---
name: release-notes
description: "Write a space's release notes for the people who use what it ships: what changed for them since the last notes, breaking changes first, from the facts dsm gathers (dsm fact list; a release's window and items with --release), checked (anfs report check) and written as a report record (anfs/report) through dsm. Use when a routine's step runs it (the release-notes routine, given a release) or the person asks for release notes; not for the release itself (vrm and the releases skill)."
---

# Release notes

One report of a space over a window, written as a record of its document store: kind `report`,
the schema `anfs/report` (this skill's `skill.yml` `schemas:`, added to a space's store when the
skill is installed there). The facts are gathered with no AI by dsm; you write the narrative;
the checks hold it to the facts; dsm writes the record. Never write a store's file yourself.

## The reader and the sections

The reader uses what the space ships and was not there while it was built. Write what changed for
them: what they can do now that they could not, what works differently, what they must do to
move. Breaking changes first, in bold, each with what to do. Name commands, settings and versions
as the facts have them; leave out work that changes nothing they can see (refactors, tests, the
space's own records). An item done with no evidence (a `claim` finding) is not shipped: leave it
out.

**Sections, in order** (leave out one with nothing in it):

- `## Breaking changes`: each a bold line saying what changed, then what to do.
- `## New`: what can be done now, one bullet each, the most useful first.
- `## Changed`: what works differently.
- `## Fixed`: what was broken and is not now.
- `## Versions`: the versions bumped in the window, one line each.

Given a release (the routine's `release` input, `<name> <version>`), its window and items are the
release record's: `dsm fact list --release <name> <version> ...` reads them through dsm (the
release's `window` and `item_ids`, `anfs/release`), in place of `--since` and `--until`.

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

Run by a routine (`agm routine run release-notes`), the facts are the file its `facts` step wrote, given
as this step's input `facts`; do not gather them again. By hand, when the person asks for one:

```sh
dsm fact list --entry release-notes --definition anfs/release-notes --title "Release notes" \
  --since-first 30d --appendix findings --json > facts.json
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
again: reads `space`, checks `trace`, since `30d`, appendix `findings`.
