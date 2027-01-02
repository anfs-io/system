# Get reports of what your space did

So your space keeps its work in a document store ([Keep your work in a document store](dsm.md)), and you
want to be told, every week or so, what actually got done: not what the plans say, but what the
plans say checked against what the repositories show. A **report** does that: an agent writes it
from facts gathered with no AI, a check holds it to those facts, and it is kept in your store.

**At the end** your space has reports in its document store, one per run: what was done, decided,
dropped and added in the window, what waits on you, and the findings (an item marked done that
no commit backs, commits that name no item), with the scores counted, never estimated. A space
above others can have a report over theirs.

**What you need first:**

- A space with a document store whose commits carry `Dsm-Item: <id>`, as [Keep your work in a docs
  store](dsm.md) says.
- The report skill you want in the space (`psm.skills`: its `space.yml`), so its agent sessions
  can write it.

```mermaid
flowchart LR
  DOCS["the document store<br/>(claims)"] --> FACTS["dsm fact list<br/>(no AI)"]
  CODE["the space's repos<br/>(evidence)"] --> FACTS
  FACTS -->|"findings, scores"| SKILL["a report skill<br/>(an agent writes it)"]
  SKILL --> CHECK["anfs report check"]
  CHECK --> OUT["a report<br/>in the store"]
  R["space.yml<br/>agm.routines"] -.->|"on a schedule"| FACTS
```

## 1. Pick a report

Each kind of report is a skill, written for one reader. anfs ships four:

| Skill | For | Says |
| --- | --- | --- |
| `weekly-summary` | the space's owner | outcomes in plain words: no tools, paths or ids |
| `rollup` | the owner of a space with spaces below it | what the spaces' own reports add up to |
| `release-notes` | the people who use what the space ships | what changed for them |
| `digest` | an agent starting work in the space | done, decided, dropped and open, every item by its id |

A skill of the same name in a source of yours wins over anfs's ([Sources and the
catalog](../concepts/sources-and-the-catalog.md)).

## 2. See what it would say

```sh
dsm fact list --since 7d        # what a report of the week would state, with no AI
dsm fact reconcile --since 7d   # only the findings and the scores
```

The findings are facts, each with its fix: answer one by doing the fix (attach the commits, reopen
the item, correct the trailer), never by editing a report.

## 3. Have one written

Ask an agent in the space for it ("a weekly summary of this space"): it loads the skill, gathers
the facts, writes the report, checks it (`anfs report check`) and keeps it in the store. To have
one written on a schedule, the space runs the skill's **routine**, named in its `space.yml`:

```yaml
agm:
  routines:
    - routine: anfs/weekly-summary
      schedule: weekly mon 06:00
```

```sh
agm routine list                       # the routines your spaces run, when each last ran and runs next
agm routine run weekly-summary -n      # what one run would do, step by step; nothing run
```

Each report's window starts where the last one ended: no gap, no overlap.

## 4. Read them

```sh
dsm document list --kind report      # the reports written
dsm show <id>                   # one of them (--url: its page in the ui)
```

A report's fields hold the window, the counts, every finding with its fix, and the scores: claim
accuracy (items done that commits back), coverage (commits that name their item), misses (what
the last report should have caught). What a report is, field by field: `dsm schema show
anfs/report`.
