# cxm — the context manager

A space's context: what it is, what is active, what was decided lately and what it is made of,
gathered from its records and repos with no AI, kept as records in its document store and rendered as
`CONTEXT.md` beside its `space.yml` (anfs-rcld0). People write `AGENTS.md` (the space's rules)
and point it at `CONTEXT.md` in one line; cxm writes `CONTEXT.md` and never edits `AGENTS.md`.

The judgement (a summary in plain words) is an agent's, run by agm: it wakes on
`context.gathered`, reads `cxm show --json` and writes `cxm summary update`. cxm names no agent,
harness or model; without one the summary is `AGENTS.md`'s first paragraph.

## Install

```bash
ppm install anfs/cxm
```

It depends on dsm (the document stores and their spaces), wim (their items), rsm (what a space did
in a window: `rsm activity show --json`; its reports: `rsm list`) and quire (what a record is:
Quire's document type, read through core's `lib/anfs/quire.sh`). cxm calls their commands, never
their internals; rsm never calls cxm.

## Commands

| Command | What it does |
| --- | --- |
| `cxm list` | The spaces with a `cxm.context`: `SPACE SCHEDULE LAST DUE RECORD` |
| `cxm show [space]` | Its definition, its latest record, `CONTEXT.md`'s path (`--json`: the facts, what an agent reads) |
| `cxm path [space] [--record]` | `CONTEXT.md`'s path, or the latest record's |
| `cxm validate [context] [space...]` | Each space's `cxm.context` against what cxm reads (none named: every space with one): the validate group's `THING RULE STATUS DETAIL`, a fail a problem, its setting as `field` |
| `cxm create [space] [--schedule] [--commit]` | A `cxm.context` with the defaults, into the space's `space.yml` (its source: its `cxm:` block, at the end or into the one it has, the rest of the file as it was); says the `AGENTS.md` line to add |
| `cxm gather [space...] [-a] [--due] [-n] [--commit]` | The facts; a record when they changed; `CONTEXT.md` from it; an event every run |
| `cxm render [space] [-n] [--commit]` | `CONTEXT.md` from the latest record, when it differs |
| `cxm summary show\|set` | The latest record's summary; `set <file\|-> [space]` writes it (whose: the actor, an agent's session or the person) |
| `cxm record list [space]` | The records: `RECORD DATE SUMMARY` |
| `cxm record validate [space\|file...]` | Each record against Quire's rules for its kind (none named: every space's): the validate group's rows, a field each |
| `cxm config list\|set` | cxm's settings (none of its own yet) |

The space is the one named (its path, or its last word when one space has it), else the one the
current directory is in. `cxm help contexts` is the manual.

Exit codes: 0 done; 1 not found, or the definition is wrong; 64 usage; 69 unavailable (dsm, rsm,
quire, yq, jq; or Quire has no kind cxm generates); 70 a record cxm made breaks Quire's rules
(nothing written: cxm's fault); 73 exists (`cxm create` on a space that has a `cxm.context`).

## A space's `cxm.context`

The space's own `space.yml`, its `cxm:` block (cxm's, anfs-98gdy: its schema is
`section.schema.yml`, which `wsm validate` checks). A space with no `cxm.context` has no context
and costs nothing. Only the space's own block is read for now: no cascade from the organisation
or the spaces above (deferred, anfs-rcld0).

```yaml
# cxm: what the space's context gathers
cxm:
  context:
    schedule: daily 06:00   # none (default: by hand), every 6h, daily HH:MM, weekly mon HH:MM
    since: 14d              # the window: that long before now
    repos: all              # or a list of the space's repos
    events: []              # event types counted (empty: all)
    composition: true       # languages, manifests, topics (the detectors)
    reports: true           # the latest report of each rsm entry (false: none)
    max_lines: 60           # CONTEXT.md's length at most
```

The schedule is run by anfsd: cxm's package.yml declares `meta: {schedule: {name: context, every:
15m, run: [cxm, gather, --due, -a, --commit]}}` and anfsd runs that every 15 minutes (anfs-qn379,
`ANFS_ANFSD_SCHEDULE`). `--due` decides from each definition (lib/anfs/schedule.sh) and its last run on
this machine (`$XDG_STATE_HOME/anfs/tools/cxm/runs/<space>`, else the latest record's time), so the caller
can be frequent and plain.

## The record

`context/<YYYY-MM-DD>THHMM-<space>.md` in the space's document store (the space's path, `/` made `-`),
a record of Quire's document type, `type: document, kind: context` (QUIRE.md, "The document"):
the kind is the one Quire's `generated` capability says cxm writes, and its fields are that kind's,
read at run time through core's reflection library (`lib/anfs/quire.sh`), never a list of cxm's.
cxm puts its values under Quire's fields, in the schema's order, checks the front matter by
Quire's rules (`anfs_quire_record_rules`) and refuses one that breaks them (70) before dsm writes
it (`dsm doc create --type context --from -`; dsm leaves its fields alone). A field Quire adds to
the kind costs cxm nothing unless it is required. Its front matter: `type`, `kind`, `title`,
`description`, `created_at`, `generated`, `space_id`, `window` (from, to and each repo's commit at
the end), `space`, `store`, `definition`, `digest` (`sha256:` of the facts), `summary` (`by`,
`at`, `text`) and `facts`:

- `store`: open items and their states, what waits on the person, the newest open, done, dropped
  and added in the window, decisions
- `activity`: commits per repo and per item in the window (cxm's own commits, records and
  `CONTEXT.md`, are not counted), untrailered commits
- `events`: counts by type
- `composition`: files, languages (percent of files by extension), manifests, topics
- `reports`: the latest of each entry

A record is written, and committed in the store, only when the digest differs from the latest's;
git holds the history. `cxm record validate` checks each one by Quire's rules, a row a finding. Every run is an event either way: `context.gathered` (`changed`, `record`,
`digest`); a render that wrote `CONTEXT.md` is `context.rendered`.

## CONTEXT.md

Beside the space's `space.yml`, in its source (wsm links it into the space): a first line saying
where it came from, then the summary, Active, Decided lately, Made of, Reports and How work is
done here (the document store, the trailer, the repos, the stores above, the register). Replaced
whole, at most `max_lines`, written only when it differs; `--commit` (or `ANFS_COMMIT=auto`)
commits it alone in the source (anfs-cgaui), never pushed.

## The detectors

`~/.local/lib/anfs/tools/cxm/detectors.yml`, data: `languages` (an extension and its language) and
`detectors` (a file name, a glob matched at any depth, an optional ERE it contains, and its
topics: `Anchor.toml` means solana and anchor). Read from each repo's files at HEAD, no checkout,
no network. One file in the package for now.

## Tests

`bats packages/cxm/tests/cxm.bats </dev/null`: rsm's and dsm's helpers (a temp HOME, fixture
repos, stubs for anfs and wsm), this checkout's dsm, wim and rsm; no agent or model runs.

## Not yet

Recommendations (deferred), the cascade of `cxm.context` and detectors from packages (deferred), a
space below another reading its parent's context, and the ui plugin. No rule writes the summary
yet: a space's rule on `context.gathered` with `changed: true` would (`wake: coordinator`, a
headless run writing `cxm summary update`; the `cxm` skill).
