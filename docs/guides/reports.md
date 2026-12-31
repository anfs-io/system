# Get reports of what your space did

So your space keeps its work in a document store ([Keep your work in a document store](dsm.md)), and you
want to be told, every week or so, what actually got done: not what the plans say, but what the
plans say checked against what the repositories show. **rsm**, the report suite manager, writes
that report for you, from your records and your repos, and says where the two disagree.

**At the end** your space has reports in its document store, one per run: what was done, decided,
dropped and added in the window, what waits on you, and the findings (an item marked done that
no commit backs, commits that name no item), with the scores counted, never estimated. A space
above others can have a report over theirs.

**What you need first:**

- A space with a document store whose commits carry `Dsm-Item: <id>`, as [Keep your work in a docs
  store](dsm.md) says.
- `ppm install anfs/rsm`.

The full reference is rsm's [README](../../packages/rsm/README.md); `rsm help reports` and `rsm
help narrative` say the same at the prompt.

```mermaid
flowchart LR
  DEF["a report definition<br/>report-definitions/NAME/report.md"] --> RUN
  SP["space.yml<br/>reports:"] --> RUN["rsm run ENTRY"]
  DOCS["the document store<br/>(claims)"] --> RUN
  CODE["the space's repos<br/>(evidence)"] --> RUN
  RUN -->|"findings, scores,<br/>the narrative"| OUT["the store's reports/<br/>a record"]
```

## 1. Pick a report definition

A report definition is a resource in one of your sources (`report-definitions/<name>/report.md`):
what a report reads, how it is checked, and what the writer of its prose is told. anfs ships four:

| Definition | For | Says |
| --- | --- | --- |
| `weekly-summary` | the space's owner | outcomes in plain words: no tools, paths or ids |
| `rollup` | the owner of a space with spaces below it | what the spaces' own reports add up to |
| `release-notes` | the people who use what the space ships | what changed for them |
| `digest` | an agent starting work in the space | done, decided, dropped and open, every item by its id |

```sh
rsm definition list               # every definition, as source/name
rsm definition show weekly-summary # its settings
```

A definition of the same name in a source of yours wins over anfs's ([Sources and the
catalog](../concepts/sources-and-the-catalog.md)).

## 2. Say which reports the space runs

In the space's `space.yml`, rsm's block:

```yaml
# rsm: the reports the space runs
rsm:
  reports:
    - name: weekly
      report: weekly-summary
      repos: [app]            # only these of the space's repos (default: all of them)
    - name: rollup            # in a space with spaces below it
```

An entry can give any setting of its definition again: `checks: [trace]` lets a technical owner
see commits and versions, `waits: blocking` holds a report while a blocking finding is open,
`severity: {claim: minor}` changes a finding's weight. `rsm entry list` lists the entries and where
each one's last report ended.

## 3. Run one

```sh
rsm fact list weekly            # what it would say, with no AI: the claims, the evidence, the findings
rsm run weekly --since 1w   # the first one; the next starts where it ended
rsm list                        # the reports written, their findings and coverage
rsm show <id>                   # one of them
```

The report is a record of the store, `reports/<id>-<slug>.md`: its id the store's, its name its
title and the day (`Weekly summary, 2026-12-29`), and the items it names linked to it. Its
fields hold the window, the counts, every finding with its fix, and the scores: claim accuracy
(items done that commits back), coverage (commits that name their item), misses (what the last
report should have caught). What a report is, field by field, is Quire's: a document of kind
report, `quire show --kind report`.

## 4. Prose, if you want it

By itself rsm writes the counted sections. To have the report written as prose for its reader,
point `ANFS_RSM_NARRATIVE` at a command that reads a prompt on its input and writes Markdown
(`rsm help narrative` has the contract):

```sh
rsm config set ANFS_RSM_NARRATIVE='my-writer --stdin'
```

What it writes is checked against the facts (`rsm validate <id>`): a commit, a version or an item
it names that the facts do not have is refused, and a plain report may name no tool or path.
