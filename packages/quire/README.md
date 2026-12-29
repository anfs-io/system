# quire

Quire, anfs's standard document types, written down: what a record's fields are and the values
they take, whichever tool shows them and whichever document store keeps them. Quire 1 covers
items. The specification is [QUIRE.md](QUIRE.md); the data, its one source, is
`home/.local/share/anfs/tools/quire/` (installed at `~/.local/share/anfs/tools/quire`):

- `item.schema.yml`: the JSON Schema of an item's stored front matter, with `x-quire-association`
  on the fields that hold references;
- `item.yml`: the standard type's values: kinds, workflow states each in a category, defaults, tags.

Data and its specification, no library (core AGENTS.md, "The document layers"). Its one command
gives both:

```sh
quire show item                  # the item type, as text
quire type show item --json      # the same, with schema: the JSON Schema whole
```

`quire.type.show` is its method (a read) through `anfs rpc`.

**Who reads it.** wim, the tool that keeps items, through that command (wim's `package.yml`
depends on anfs/quire): its kinds, states and fields come from it. The ui and the SDK read the
item type through wim's commands, never quire or its files. dsm, the store engine, never reads
Quire. FORMAT.md 2.3-2.5 is Quire's encoding in a document store; its 2.3 table names exactly the
schema's fields (`tests/data.bats` holds it).

Tests: `bats packages/quire/tests </dev/null`.
