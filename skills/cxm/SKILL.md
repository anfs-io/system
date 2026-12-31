---
name: cxm
description: Read and keep a space's context with cxm - CONTEXT.md beside its space.yml, the records in its document store (Quire's kind context), cxm show --json's facts, and the summary at the top (cxm summary update). Use when starting work in a space that has a CONTEXT.md, when asked what a space is or what is going on in it, when giving a space a context (cxm create, its space.yml's context:), or when woken by context.gathered to write a space's summary; not for the space's rules, which are its AGENTS.md, written by people.
---

# A space's context (cxm)

cxm keeps a space's context: what it is, what is active, what was decided lately, what it is
made of. It gathers the facts with no AI and writes them as a record in the space's document store,
`context/<YYYY-MM-DD>THHMM-<space>.md` (Quire's `type: document, kind: context`: its fields
Quire's, checked before it is written; `cxm record validate` checks them after), only when they
changed; it renders `CONTEXT.md` from the latest record, beside the space's `space.yml` in its
source.
The summary at the top is the one part that needs judgement: an agent's, or a person's.

`AGENTS.md` is the space's rules, written by people; it points to `CONTEXT.md`. Never edit
`CONTEXT.md` or a record by hand: the next run replaces it.

## Reading a space

1. `CONTEXT.md` first (`cxm path <space>`): short, current, the place to start.
2. `cxm show <space> --json` for the facts behind it: `facts.store` (open items by state, what
   waits on the person, the newest open, done, dropped and added in the window, decisions),
   `facts.activity` (commits per repo and per item), `facts.composition` (languages, manifests,
   topics: `Anchor.toml` means solana and anchor), `facts.reports` (the latest of each rsm
   entry), `window`, `summary`.
3. What the facts point to, through dsm and wim (`dsm show <id>`, `wim show <id>`), only as deep as the task needs.

`cxm record list <space>` lists the records, oldest first; the one before the latest says what
changed.

## Giving a space a context

`cxm create <space> --schedule "daily 06:00" --commit` adds `context:` to its space.yml (`cxm help
contexts` has every setting); add the line it prints to the space's AGENTS.md (people write that
file: propose it, do not write it unasked). `cxm validate <space>` says whether each
setting is one cxm reads (a fail row a problem). `cxm gather <space>` runs it now; anfsd runs the
schedule (`cxm gather --due -a --commit`, every 15 minutes, gathering only what is due).

## Writing the summary

When woken by `context.gathered` with `changed: true` (a rule's run, or a person asking):

- Read `cxm show <space> --json`, then only what the facts point to.
- At most six sentences, plain words, no headings or lists (the counted sections are cxm's):
  what the space is for, what moved in the window, what is in the way (what waits on the
  person), what matters next.
- Every name, id and number from the facts or what they point to; never invent a decision.
- Leave out what the counted sections already say in full (the list of items, the languages).
- Nothing worth saying changed: write nothing.
- Hand it over on stdin, the space named:

      cxm summary update - <space> <<'SUMMARY'
      ...
      SUMMARY

  cxm commits the record in the store and renders CONTEXT.md. `cxm summary show <space>` says
  whose the summary is (`agent:<actor>`, the session that wrote it, else `human:<user>`).

## What cxm is not

- Not the rules: a missing rule is an item for the person (wim create), never an edit of
  AGENTS.md.
- Not a report: rsm writes reports for a reader; cxm reads the latest of each as a fact.
- Not recommendations yet (skills to install, terms for a glossary): deferred (anfs-rcld0).
