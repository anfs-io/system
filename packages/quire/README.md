# quire

Quire, anfs's standard document types, written down: what a record's fields are and the values
they take, whichever tool shows them and whichever document store keeps them. Quire 3 has two
types, item (the work) and document (every other sort of record), each sort a kind of one. The specification is [QUIRE.md](QUIRE.md); the data, its one source, is
`home/.local/share/anfs/tools/quire/` (installed at `~/.local/share/anfs/tools/quire`), two files a
type:

- `item.schema.yml`: the JSON Schema of an item's stored front matter, with `x-quire-association`
  on the fields that hold references; `item.yml`: the standard type's values: kinds, workflow
  states each in a category, defaults, tags;
- `document.schema.yml` and `document.yml`: every other record's, its kinds (unit, feature,
  decision, report, release, context, glossary, adr, ...), each kind's lifecycle and capabilities;
- `report.schema.yml` and `report.yml`: a report's (rsm's), until rsm writes its reports as the
  document type's kind report (treasure, anfs-ax51s); the two kept equal by the tests.

Data and its specification, no library (core AGENTS.md, "The document layers"). Its one command
gives both:

```sh
quire list                     # the types and their kinds
quire show item                # the item type, as text
quire show item --json         # the same, with schema: the JSON Schema whole
quire show --kind unit --json  # one kind's view: its fields, lifecycle, capabilities
```

`quire.type.show` is its method (a read) through `anfs rpc`.

**Who reads it.** Core's reflection library (`lib/anfs/quire.sh`), sourced by the tool that keeps
each kind (its `package.yml` depends on anfs/quire): wim for items and units, rsm for reports
(their keys and their order). The ui and the SDK read a type through that tool's commands (`wim
type show [item|document]`, `rsm report-type show`), never quire or its files. dsm, the store engine, never reads
Quire. FORMAT.md 2.3-2.5 is Quire's encoding in a document store; its 2.3 table names exactly the
schema's fields (`tests/data.bats` holds it).

Tests: `bats packages/quire/tests </dev/null`.
