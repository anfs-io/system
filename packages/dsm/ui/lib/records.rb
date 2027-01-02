# frozen_string_literal: true

module DsmUi
  # The generic pages of a store's records (beret, 1z8u88k7lm, T047): every kind a store's schemas
  # have, drawn from its schema, no page of its own needed. The models are the SDK's (anfs-model:
  # a class per schema, shared by every store, Anfs::Item, Anfs::Report; a kind with no fields of
  # its own is its type's class, where(kind:)), read through the ui's one connection. A list's
  # columns and facets are its fields (an enum a facet; the kind where the class has several, the
  # state where the type has states), the schema's `ui:` display hints first (label, columns,
  # facets, sort: schema.yml's, data); a record's page its front matter, its body (dsm record
  # show) and its links (its associations, each at its own page). A plugin's record_view or
  # record_list of the schema (the ui's Plugin DSL) is drawn in its place, where the store has it.
  module Records
    LOCK = Mutex.new
    # The registries built, by the client they read through, then by store
    KEPT = ObjectSpace::WeakKeyMap.new

    # A kind of the store's: its name, the class its records are, whether a list of it filters the
    # class by kind (a kind of several, or one with no class of its own), its schema's addresses
    # (its own, then its parents': a plugin's claim is by any), the fields its records have
    Kind = Data.define(:name, :klass, :filter, :addresses, :fields) do
      def definition = klass.kind.definition
      # its schema's display hints (a type's kind: the type's)
      def ui = definition.ui
      def label = ui["label"] || RecordLists.title(name)
      def type = klass.kind.type
      def field(key) = fields.find { it.name == key.to_s }
    end

    module_function

    def client(scope) = scope.opts.fetch(:rpc).models

    # A store's models, built once (dsm.store.show, dsm.schema.list and show: the store's schemas),
    # what each request located forgotten (reset!)
    def registry(scope, store)
      registry = LOCK.synchronize do
        (KEPT[client(scope)] ||= {})[store] ||= Anfs::Model.load(store:, client: client(scope))
      end
      registry.reset!
      registry
    end

    def forget = LOCK.synchronize { KEPT.clear }

    # The store's schemas' addresses: a claim is shown only where the store has its schema
    def schemas(registry) = registry.schema.addresses

    # Every kind of the store's, its types' first: each class's kinds (a kind schema's own, a
    # type's those no kind schema of the store builds), the types themselves by their names
    def kinds(registry)
      types, built = registry.classes.reject { it.kind.definition.record? }.partition { type?(it) }
      taken = built.flat_map { names(it) }
      kinds_of(registry, types, taken) + kinds_of(registry, built)
    end

    def names(klass) = klass.kind.kinds

    def type?(klass) = klass.kind.definition.type_schema?

    # Each class's kinds, those taken (a kind schema's) left out
    def kinds_of(registry, classes, taken = [])
      classes.flat_map { |klass| (names(klass) - taken).map { kind_of(registry, it, klass) } }
    end

    # A kind by its name (report, task, note; a type's name, item or document, its every record),
    # nil: none of the store's
    def kind(registry, name)
      name = name.to_s
      kinds(registry).find { it.name == name } || type_kind(registry, name)
    end

    def type_kind(registry, name)
      klass = registry.classes.find { type?(it) && it.kind.definition.name == name }
      klass && Kind.new(name:, klass:, filter: false, addresses: addresses(registry, klass),
                        fields: fields(klass, nil))
    end

    def kind_of(registry, name, klass)
      filter = klass.kind.kinds != [name]
      Kind.new(name:, klass:, filter:, addresses: addresses(registry, klass),
               fields: fields(klass, filter ? name : nil))
    end

    # Its schema's address, then its parents' up to the record
    def addresses(registry, klass)
      chain = [klass.kind.definition]
      while (parent = chain.last.parent) && (definition = registry.schema.definition(parent))
        chain << definition
      end
      chain.map(&:address)
    end

    # The fields a kind's records have (a type's kind: those on it)
    def fields(klass, kind) = klass.kind.fields.values.select { kind.nil? || it.on?(kind) }

    # Its records (a relation of the store's: the class's, where(kind:) when it filters)
    def relation(kind, store)
      relation = kind.klass.in(store)
      kind.filter ? relation.where(kind: kind.name) : relation
    end

    # Its records, in an Anfs::Result
    def list(kind, store) = result { relation(kind, store).to_a }

    # One record (nil: none of that id), in an Anfs::Result
    def find(kind, store, id) = result { relation(kind, store).where(id:).first }

    # Its text (dsm record show's body), nil when it has none or it cannot be read
    def body(plugin, store, id)
      read = plugin.read { it.dsm.record.show(ref: id, store:) }
      read.ok? ? read.rows.body : nil
    rescue StandardError
      nil
    end

    # The block's value as an Anfs::Result, the models' and the SDK's errors as its error
    def result
      Anfs::Result.new(rows: yield, error: nil, exit_code: 0)
    rescue Anfs::SDK::Error, Anfs::Model::Error => e
      Anfs::Result.new(rows: nil, error: e.message, exit_code: (e.respond_to?(:exit_code) ? e.exit_code : 1) || 1)
    end
  end
end
