# Schemas

What a document store's records are (beret, 1z8u88k7lm; sage Q7, Q11): a catalog resource of the
kind `schemas`, dsm's (its `package.yml` `meta.kinds`). Each is a directory `schemas/<name>/` of a
source, addressed `<org>/<name>` (`anfs/item`), of two files:

- `schema.yml`, its manifest. The head: `name` (its directory's), `version` (a semantic version),
  `description` (one sentence), `depends` (the addresses it builds on). Its behaviours: `kinds`,
  `default_kind`, `states` (each `{name, category}`), `default_state`, `categories`,
  `capabilities` (the engine's: workflow, log, sections, rollup, progress, graph, generated,
  attached, frozen, index, part, raw; each `{kinds: [...], ...}`; a kind's own workflow, a
  document's, `workflow: {<kind>: {field, states: [{name, category}]}}`: a type's states are its
  items'), `tags` (the tags with a meaning:
  FORMAT.md 2.8), and `store` (its record kinds' declarations, beret Q1: noun, place, id rule,
  alias, links, roles; held equal to the kinds register's until the fold).
- `schema.json`, its fields: plain JSON Schema (draft 2020-12), the subset core's
  `lib/anfs/schema.sh` and dsm's reflection read. `$id` is its address; what it builds on is
  `allOf: [{"$ref": "<address>"}]`, the same schemas its `depends:` names. dsm's annotations are
  `x-anfs-*` (`x-anfs-kinds`: the kinds a field is of; `x-anfs-required`: required of some kinds;
  `x-anfs-inherit`: a value taken from up the chain; ...).

The core is `anfs/record` (what every record has), `anfs/item` (work) and `anfs/document`
(everything else): every store has them. A schema whose `depends` is `[anfs/record]` is a type
(`item`, `document`); every other one adds kinds to its type (`anfs/unit`, `anfs/report`,
`anfs/release`, `anfs/context`, `anfs/adr` add to the document type).

A schema is the migration (`db/schema.rb`): it fixes a kind's fields and tables. A store changes
only the model's declarations over it (`validates:`, states, moves, tags, defaults: crag Q15, beret
Q13), never its fields; a new field is a new schema that depends on the old (`dsm schema create
<name> --source <org>/<label> --on <address>`). The sdk's model of a schema is one class for every
store, `<Source>::<SchemaName>` (`Anfs::Item`, `Anfs::Report`), its store's declarations read at
run time from the record's store (beret Q13).

A store names its other schemas in its `store.yml` (FORMAT.md 2.6.1), each with its declarations
over it:

```yaml
schemas:
  anfs/item: {validates: {priority: {inclusion: [0, 1, 2]}}}
  anfs/report: {}
  anfs/unit: {}
```

The commands: `dsm schema list|show|resolve|create|validate|add|remove` (`dsm schema -h`).

A schema may describe a feed's rows rather than a record (`anfs/model`, `anfs/huggingface-model`):
it depends on no record schema (`depends: []`, or another such schema), has no `kinds:`, and no
store names it. `anfs feed refresh` checks each row against it and makes the feed's table from its
fields; `x-anfs-key` names the fields that are a row's key (core AGENTS.md, "Feeds").
`anfs/skill-listing` is such a schema for a tool's own table, filled by searches rather than a
feed's fetch (psm search's `skills_sh`).
