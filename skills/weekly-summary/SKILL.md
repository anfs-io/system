---
name: weekly-summary
description: "Write a space's weekly summary for its owner: what it did in its window as outcomes in plain words, from the facts dsm gathers (dsm fact list), checked (anfs report check) and written as a report record (anfs/report) through dsm. Use when a routine's step runs it (the weekly-summary routine) or the person asks for a weekly summary of a space; not for an agent's digest (the digest skill) or release notes (release-notes)."
---

# Weekly summary

One report of a space over a window, written as a record of its document store: kind `report`,
the schema `anfs/report` (this skill's `skill.yml` `schemas:`, added to a space's store when the
skill is installed there). The facts are gathered with no AI by dsm; you write the narrative;
the checks hold it to the facts; dsm writes the record. Never write a store's file yourself.

## The reader and the sections

The reader is the space's owner: accountable for the space, not necessarily in its tools. Plain
language, no internals: they do not need the tools, repositories, commands, files, commits,
versions or item ids, and must not need them. Say what each change means for the people the
space's work is for, as outcomes. A product people know by name may be named; a tool or command
of the space may not (no `code`, no paths, no hosts or addresses, no version numbers, no commit
hashes, no item ids). A check refuses the report otherwise. An entry that wants the internals
(a technical owner) gives `checks: [trace]`.

**Sections, in order** (leave out one with nothing in it):

- `## Highlights`: bullets, each a bold sentence saying the outcome, then one or two plain
  sentences on why it matters or what it enables. Most important first; at most seven.
- `## Decisions`: what was decided, as the owner would put it.
- `## Risks and blockers`: what could go wrong or is waiting, including what waits on the owner,
  and what the findings say is not as claimed, in plain words.
- `## Next`: one or two sentences, from the open items' own words.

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

Run by a routine (`agm routine run weekly-summary`), the facts are the file its `facts` step wrote, given
as this step's input `facts`; do not gather them again. By hand, when the person asks for one:

```sh
dsm fact list --entry weekly-summary --definition anfs/weekly-summary --title "Weekly summary" \
  --since-first 7d --appendix counts --json > facts.json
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

4. Check it: `anfs report check draft.md --facts facts.json --checks trace,internals`. Each finding
   is a line to fix in `body.md`; put the draft together again and check until it passes.
5. Write it: `dsm document create --kind report --from draft.md --json` (`--commit` only when the
   routine or the person says so). Print its JSON result as your last line: the routine records
   the report's id and path from it.

Its settings (`skill.yml` `settings:`) are this skill's defaults, which a routine's steps give
again: reads `space`, checks `trace,internals`, since `7d`, appendix `counts`.
