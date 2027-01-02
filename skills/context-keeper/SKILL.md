---
name: context-keeper
description: "Keep a space's context: read CONTEXT.md and the facts behind it (dsm context show --json), and write the summary at its top (dsm context update --summary) when the facts changed, as the context routine's skill step or when the person asks. Use when starting work in a space that has a CONTEXT.md, when asked what a space is or what is going on in it, when a routine's step runs it (the context routine), or to give a space a context; not for the space's rules, which are its AGENTS.md, written by people."
---

# A space's context

A space's context says what it is, what is active, what was decided lately and what it is made
of. dsm gathers the facts with no AI (`dsm context gather`) and writes them as a record of its
document store, kind `context` of the schema `anfs/context` (this skill's `skill.yml`
`schemas:`, added to a space's store when the skill is installed there), only when they changed;
it renders `CONTEXT.md` from the latest record, beside the space's `space.yml` in its source
(`dsm context render`). The summary at the top is the one part that needs judgement: yours.

`AGENTS.md` is the space's rules, written by people; it points to `CONTEXT.md`. Never edit
`CONTEXT.md` or a context record by hand: the next run replaces it. Never write a store's files.

## Reading a space

1. `CONTEXT.md` first (beside `space.yml`; `dsm context show --json` gives its path as
   `context`): short, current, the place to start.
2. `dsm context show --json` for the facts behind it: `facts.store` (open items by state, what
   waits on the person, the newest open, done, dropped and added in the window, decisions),
   `facts.activity` (commits per repo and per item), `facts.composition` (languages, manifests,
   topics: `Anchor.toml` means solana and anchor), `facts.reports` (the latest report of each
   entry), `window`, `summary`.
3. What the facts point to, through dsm (`dsm show <id>`), only as deep as the task needs.

## Writing the summary

Run by a routine (`agm routine run context`), the gather step's output is this step's input
`gathered` (`{space, record, path, changed, digest, window}`); do not gather again. By hand,
when the person asks: `dsm context gather --json`.

- `changed: false`: nothing new. Write nothing, and say so.
- Read `dsm context show --json`, then only what the facts point to.
- At most six sentences, plain words, no headings or lists (the counted sections are dsm's):
  what the space is for, what moved in the window, what is in the way (what waits on the
  person), what matters next.
- Every name, id and number from the facts or what they point to; never invent a decision.
- Leave out what the counted sections already say in full (the list of items, the languages).
- Nothing worth saying changed: write nothing.
- Hand it over on stdin:

      dsm context update --summary - <<'SUMMARY'
      ...
      SUMMARY

  dsm rewrites the record and commits it in the store, the writer the session that wrote it
  (`agent:<actor>`, else `human:<user>`). The routine's next step renders `CONTEXT.md`; by
  hand, `dsm context render --commit`.

## Giving a space a context

A space names the routine `anfs/context` in its `space.yml` `agm.routines` (written with `wsm
section set`, never by hand), its schedule (default `daily 06:00`) and inputs (`since`, default
`14d`; `max_lines`, default `60`) its own. Propose the line for its AGENTS.md (people write that
file; do not write it unasked): Read CONTEXT.md, beside this file, for what is going on here.

## What the context is not

- Not the rules: a missing rule is an item for the person, never an edit of AGENTS.md.
- Not a report: the report skills (weekly-summary, digest) write reports for a reader; the
  context reads the latest of each as a fact.
