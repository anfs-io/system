# anfs-model (Ruby)

anfs's records as ActiveModel models over [anfs-sdk](../ruby/README.md) (anfs-io/docs item
anfs-sbfx0): one model per noun of the toolkit API whose commands list it, generated from the
same schema as the SDK. An app keeps only its routes, permissions and controllers; the records
are these. Its key is its show's last argument; one before it is a parent the record keeps as its
scope (`ctm instance show <tenant> <name>`: `Instance.find("web", tenant: "acme")`, a row read
across tenants keeping its own). A noun with no show is found by its list (and has no `Anfs::`
alias). Its attributes are its rows' fields and its create's own params; one the API marks
`x-anfs-sensitive` is a secret (`Model.secrets`), masked by `inspect` and as JSON.

```ruby
require "anfs/model"
Anfs::Model.client = Anfs.client(socket: true, grant: "write")   # default: Anfs.client

Anfs::Space.where(organization: "anfs")          # wsm.space.list(spec: "anfs/"): a Relation
Anfs::Space.find("anfs").children                # the spaces one segment under its path
Wim = Anfs::Model::Wim
Wim::Item.where(space: "anfs", state: "draft").order(:priority).limit(20)
item = Wim::Item.find("anfs-x", space: "anfs")   # wim.item.show
item.state = "done"
item.save                                        # wim.item.update id state=done: false and errors on a refusal
Anfs::Package.find("anfs/git").upgrade           # another verb of its noun
Wim::Item.create(space: "anfs", title: "Quote for acme", kind: "task", priority: 1)
```

## The grammar

A noun with `list` and `show` is a model: `list` is `where`/`all` (a Relation), `show` `find`,
`create` `create`, `update` `save` (the changed fields only), `remove` `destroy`; every other
verb is a method, on the record when it takes the key. Its key is the show's argument (or `id`).
Every model is `Anfs::Model::<Tool>::<Noun>`; a noun one tool alone has is also `Anfs::<Noun>`
(`Anfs::Space`, `Anfs::Package`, ...), unless anfs's ui-kit has that name (`Catalog`, `Kind`,
`Plugin`, `Store`) or a kernel schema does (`Item`, `Record`, `Document`, `Unit`, `Report`, `Adr`,
`Context`, `Release`: their classes are the schemas', below). The generated models are `lib/anfs/model/generated/`
(`bin/generate model`: never edited); what the grammar cannot say is `overrides/` (the space tree)
and the generator's `OVERRIDES` (a key, a name, a version field).

A model found through a `space:` or `store:` keeps it (its `scope`) for its show, save and
destroy.

## A store's schemas

A store's records are models too, built at load from the store's schemas as dsm gives them (beret,
1z8u88k7lm; no generated files): one class per schema, shared by every store that has it, named
`<Source>::<Schema>` (the schema's source's organisation, its name: `Anfs::Item`, `Anfs::Report`,
`Cnfs::Proposal`). The classes follow the index's tables as delegated types: a `Record` is its
`Item` or `Document` (`record.recordable`, `record.item?`), a `Document` its kind's class when that
kind's schema has fields of its own (`document.documentable`, `document.report`), each delegate
the same id with its parent's fields (`report.title`) and its parent (`report.document`). A kind
with no fields of its own (a note) has no class: its document is enough.

```ruby
models = Anfs::Model.load(store: "anfs/technical", extensions: "app/models")
Anfs::Item.in("anfs/technical").where(state: "ready").preload(:unit).each { ... }
Anfs::Item.in("rws").find("rws-0nwz").external_blocked_by.map(&:find)   # GlobalIDs into other stores
models.model("anfs/report").last.items                                  # item.reports its inverse
Anfs::Record.in(store).find(id).recordable                             # its Item or Document
item.workflow.state_names                                               # its store's states, at run time
```

A relation answers Active Record's query interface where the store engine allows it: `where`
(a value, an Array as any of them, `nil`, a Range of times, days or numbers), `where.not(...)`
(every pair together, as Rails' `NOT (a AND b)`; a field with no value stays, unlike SQL's
`NULL`), `where.missing(:unit)` and `where.associated(:blocked_by)` (an association on the record's
own field), `none`, `order`, `limit`, `offset`, `first`, `take`, `last`, `find`, `find_by`,
`pluck`, `pick`, `ids`, `count`, `exists?`, `many?`, `preload`, `strict_loading`. The store engine
filters a value or any of some; the rest is matched in Ruby after its one call (`to_cli` names
it). Its `inspect` is Rails': `#<Anfs::Item::Relation [#<Anfs::Item id: ..., ...>, ...]>`, ten
records then `...`.

What a store declares over a type (store.yml's `schemas:`: states, moves, validates) is read at
run time from the record's store (`dsm schema show anfs/item --store`), so the same class
validates a record by its own store's workflow. The classes are kept by schema and content hash
(`dsm schema list --store`'s `hash`: a changed schema is built again, its constant the new class),
a store's values by the hash of its list. A schema's own Ruby (`ruby/<kind>.rb` in its directory:
domain methods, never storage) is read in its source's module with its class; an app's files
(`extensions:`) reopen the classes in `models`. `bin/models-dump [--store <name>]` writes the
classes out as Ruby, to read.

## A store's rules

`Anfs::Model::Store` is the one place a Ruby client learns a store's rules (sagebrush,
anfs-89xei, Q5 d): they are declarations dsm gives out (`dsm store list|show --json`'s `rules`, and
`dsm index --json`'s: each record kind's place and the pattern of its paths, the id and name
grammars, their version; `dsm help stores`), which a client applies and never copies. A store is
built from its facts with no call and kept by its id until their version (or its item type's)
moves:

```ruby
store = Anfs::Model::Store.load(row, item_type: type)  # dsm store list's row, dsm schema show anfs/item --store's
store.record_for("items/anfs-x1y2-a-title.md")         # => Record kind="items", id="anfs-x1y2"
store.path_for("anfs-x1y2", slug: "a-title")           # => "items/anfs-x1y2-a-title.md"
store.ref?("anfs-x1y2"); store.name?("falcon")         # the store's id and name grammars
store.kind("item").field_for(:state)                   # the field its role names
store.states.map(&:category); store.fields             # the item type's, with their roles
Anfs::Model::Store.for(path, among: rows)              # which store a path is in, no more
```

## Not a database

`where` sends nothing until the relation is read (`to_a`, `each`, `first`, `count`), then one
call of the list's command with its filters (globs, as the command takes them); a key the command
lacks raises `UnknownFilter`. `limit`, `offset`, `after` and `order` are the command's: a page has
`total` and `next_cursor`. A relation of another model is a method that reads (`space.items`), and
`preload(:items)` reads it for every row in one call when the target's filter takes globs
(`CannotPreload` otherwise).

## Writes, errors and stale edits

The commands are the authority: a model validates nothing. A write the command refuses is the
record's `errors` and `false` (`save!` raises `RecordInvalid`): a field error (core's
`cli_field_err`: the SDK's `field` and `field_code`, `:invalid` when it gives no code) on its
field; a field the model has no attribute of, and any other refusal, on `:base` (the field named:
`tenant: no tenant acme`). The API's own errors (`Refused` under the read grant,
`ConnectionError`, `NeedsTerminal`) raise as the SDK's. `find` raises `RecordNotFound` when the
show says not found (66) and `StoreNotReachable` when its store is not there (68).

A record carries its `version` when its noun's results do; save sends it as the update's `--if`
when the command takes one, and a record changed since it was read raises `StaleObjectError`
(exit 75: `reload`, then change it again). `save_request` is the Request a save would send, unsent
(a ui's job runs it).

## Tests

`bundle exec rake` (Minitest, then RuboCop): the models over the SDK's `Transport::Fake`, the
generated files against the schema, and a read-only smoke test against the installed `anfs rpc`
under the read grant (`ANFS_SDK_LIVE=0` skips it).
