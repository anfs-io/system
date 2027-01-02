# Reports: the report skills, their routines, the facts and the checks

A **report** is what a space did over a window, checked against its repositories: a record of
its document store, a document of kind `report` (the schema `anfs/report`: `dsm schema show
anfs/report`). Three parts make one, each with one job:

- **The facts** are dsm's, gathered with no AI: `dsm fact list` (what the store claims, what the
  repos show, the reconcile of the two, and the report's draft front matter).
- **The narrative** is a report skill's: the agent writes it from the facts, for one reader.
- **The checks** are `anfs report check`'s: the narrative against the facts, exit 1 on a finding.

A **routine** puts the three in order and runs them on a schedule (`agm routine`, the `agm`
skill); by hand, a session follows the report skill's steps.

## The rule: written when the person asks

A report is a record of the store. Write one only when the person asks, or as a routine's step;
never on your own initiative, and never `--commit` unasked. Reading is always fine: `dsm fact
list`, `dsm fact reconcile`, `agm routine list`, `agm routine show`, `agm routine run -n` (the
plan, nothing run).

## The report skills

The kernel ships four, generic, each a skill with its reader, sections and voice in `SKILL.md`
and its settings in `skill.yml` (`schemas: [anfs/report]`, added to a space's store when the
skill is installed there):

| Skill | Reader | Routine |
| --- | --- | --- |
| `weekly-summary` | the owner: outcomes in plain words | `anfs/weekly-summary`, weekly |
| `digest` | an agent starting work in the space: every item by its id | `anfs/digest` |
| `rollup` | the owner of a space with spaces below it | `anfs/rollup` |
| `release-notes` | the people who use what the space ships | `anfs/release-notes`, manual, given a release |

Load the skill before writing its report: it says the sections and the steps (the facts, the
draft, the check, `dsm document create --kind report`). An opinionated report (a team's, a
product's) is a skill of its own in the source the person names, never in core: copy the shape
of one of the four (`psm show anfs/digest` gives its path), its `skill.yml` with `schemas:
[anfs/report]`, and a routine beside it when it runs on a schedule (`agm routine validate`).

## The routines a space runs

Which reports a space runs is its `space.yml`'s `agm.routines` (agm's block), each entry a
routine by its address with what the space changes (`schedule:`, `audience:`, `inputs:`),
written with `wsm section set`, never by hand:

```yaml
agm:
  routines:
    - routine: anfs/weekly-summary
      schedule: weekly mon 06:00
```

- `agm routine list [--space S|-a] [--tag reports]` (`ROUTINE SPACE ON LAST NEXT`), `agm routine
  show <name>` (the definition merged with the space's changes, its last runs).
- `agm routine run <name> [--input k=v] [-n]`: one run, its steps in order; the skill step is
  held while dispatch is paused. `agm routine run release-notes --input release='anfs 0.53.0'`
  writes a release's notes, its window and items the release record's.
- anfsd's clock runs what is due (`agm routine dispatch -a`, on the space's home host).
- A space.yml with an old `rsm:` block: `wsm validate` warns; `agm routine migrate -n` prints its
  entries as routines (the person runs the `wsm section set` it names).

## Facts: what a report would state

- `dsm fact list [--entry name] [--definition addr] [--since] [--until] [--release 'name
  version'] [--repos a,b] --json`: the window, its claims, evidence, the reconcile (findings and
  scores) and the draft (`report`: the front matter `anfs/report` declares, `heading`,
  `appendix`), with no AI. With `--entry`, the window starts where the entry's last report ended
  (`window_to_at`, each repo's commit in `window_to_commits`): no gap, no overlap; with none yet,
  `--since-first`. With no entry: what the space did (the context keeper reads it).
- `dsm fact reconcile [...] --json`: the reconcile alone; exit 1 on a finding `--fail-on` counts
  (`blocking`, the default; `all`; `none`). vrm's gate reads the facts' reconcile.

The findings, each with one fix: `claim` (an item done that no commit names beyond its own
record), `untrailered` (commits with no `Dsm-Item:`, one per repo), `unknown-item` (a trailer
naming no item of the store), `undocumented` (done, and no document changed), `silent` (a child
space with no report in the window). The scores are counted, never estimated: `claim_accuracy`,
`coverage`, `docs_accuracy` (null: not built yet), `misses_count` (what the last report missed).

A finding is a fact, not a judgement: answer one with its fix (attach the commits, reopen the
item, correct the trailer), never by editing a report.

## The checks

`anfs report check <draft> --facts facts.json --checks trace,internals,percent`: `trace` (every
commit, version and item the narrative names is in the facts), `internals` (no tool,
repository, command, path or id: a reader's report), `percent` (no percentages). A row a
finding, exit 1 with one; fix the narrative and check again until it passes. The skill's
`skill.yml` `checks:` says which.

## Reading reports

- `dsm document list --kind report`, `dsm show <id>` (any record: `--text` its file, `--url` its link
  for the person), `dsm search <words>`.
- Its fields are flat (`dsm schema show anfs/report`): the window (`window_from_at`,
  `window_to_at`, their commits), the items (`done_item_ids`, `dropped_item_ids`,
  `added_item_ids`), the counts (`*_count`), `findings` (`check`, `severity`, `subject`,
  `detail`, `fix`), the scores, a rollup's `child_report_ids`. Below its front matter: the
  narrative, then the appendix.
- An item's reports are derived from `item_ids`, never stored: `dsm show <item>` shows what
  names it.

Never edit a report's file: it is a snapshot. A wrong one is written again over the same window
(`dsm fact list --since ... --until ...`, the skill's steps, `dsm document create --kind report
--replace`), when the person asks.
