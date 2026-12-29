# quire

Quire, anfs's standard document types, written down: what a record's fields are and the values
they take, whichever tool shows them and whichever document store keeps them. Quire 2 covers
items and reports. The specification is [QUIRE.md](QUIRE.md); the data, its one source, is
`home/.local/share/anfs/tools/quire/` (installed at `~/.local/share/anfs/tools/quire`), two files a
type:

- `item.schema.yml`: the JSON Schema of an item's stored front matter, with `x-quire-association`
  on the fields that hold references; `item.yml`: the standard type's values: kinds, workflow
  states each in a category, defaults, tags;
- `report.schema.yml` and `report.yml`: a report's (rsm's), a snapshot with no kinds or workflow.

Data and its specification, no library (core AGENTS.md, "The document layers"). Its one command
gives both:

```sh
quire show item                  # the item type, as text
quire type show item --json      # the same, with schema: the JSON Schema whole
quire type show report --json    # the report type
```

`quire.type.show` is its method (a read) through `anfs rpc`.

**Who reads it.** The tool that keeps each type, through that command (its `package.yml`
depends on anfs/quire): wim for items (its kinds, states and fields come from it), rsm for reports
(their keys and their order). The ui and the SDK read a type through that tool's commands (`wim
item-type show`, `rsm report-type show`), never quire or its files. dsm, the store engine, never reads
Quire. FORMAT.md 2.3-2.5 is Quire's encoding in a document store; its 2.3 table names exactly the
schema's fields (`tests/data.bats` holds it).

Tests: `bats packages/quire/tests </dev/null`.
