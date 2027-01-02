# frozen_string_literal: true

module Anfs
  module Model
    # A store's models (beret, 1z8u88k7lm; Decided 24, 25; seaside Q2): built at load from the
    # store's schemas as dsm gives them (dsm.schema.list {store}, each schema not built yet
    # dsm.schema.show: the Catalog's, whose classes every store that has the schema shares), never
    # generated into files; the store's values (its types as it applies them: states, moves,
    # validates) read with it, kept by the store. models is a Module naming the store's classes
    # (Item, Report, Store: an app's extension files reopen them there, load_extensions); a
    # schema's own extensions (ruby/<kind>.rb in its directory: domain methods, never storage) are
    # loaded with its class. The stores are reached by the gateway alone, named by their id on
    # every call.
    #
    #   models = Anfs::Model.load(store: "anfs/technical", extensions: "app/models")
    #   models.model(:item)                     # => Anfs::Item, the class of anfs/item
    #   Anfs::Item.in("anfs/technical").where(state: "ready").preload(:unit).each { ... }
    #   Anfs::Item.in("rws").find("rws-0nwz").external_blocked_by.map(&:find)
    #   models.model("anfs/report").last.items  # the items its item_ids name; item.reports its inverse
    #   Anfs::Record.in(store).first.recordable # its Item or Document (delegated types)
    class Registry
      class << self
        # The registry built last: GlobalID's default locator resolves a store id through it
        attr_accessor :current
      end

      attr_reader :catalog, :models

      # store: the store whose schemas it builds from, and what Item.where reads (Store.current;
      # nil: the current directory's, as the tools take none); client: the one its classes read
      # through (else Anfs::Model.client); extensions: an app's model files (load_extensions);
      # schemas: the schemas read already (dsm schema show's answers, the record's first:
      # bin/models-dump --schema), built with no call, the store taken as named; values: {type =>
      # its show --store's} beside them
      def initialize(store:, client: nil, schemas: nil, values: nil, extensions: nil)
        @catalog = Catalog.for(Gateway.new(client || Model.client))
        @given = !schemas.nil?
        @current_id = schemas ? store.to_s : @catalog.store_id!(store)
        @catalog.current_id = @current_id
        @definitions = @catalog.load(@current_id, given: schemas)
        read_values(values)
        @classes = @definitions.select(&:class?).to_h { [it.address, @catalog.class_at(it.key)] }
        @models = models_module
        Quire::StoreLocator.install!
        self.class.current = self
        Catalog.current = @catalog
        load_extensions(extensions) if extensions
      end

      # Whether its schemas were given (read already: no store is asked)
      def given? = @given

      def gateway = @catalog.gateway
      def locator = @catalog.locator

      # A built class of the store's: by its schema's address (anfs/report), its name (:item,
      # :unit) or a kind of it (:feature: anfs/unit's)
      def model(name)
        name = name.to_s
        found = @classes[name] || @classes.values.find { it.kind.name == name } ||
                @classes.values.find { !it.kind.definition.type_schema? && it.kind.kinds.include?(name) }
        found or raise ArgumentError, "no model #{name}: the store's schemas build #{@classes.keys.join(", ")}"
      end

      # The store's classes, dependency order
      def classes = @classes.values
      def store_class = @catalog.store_class

      # The store's schemas as the models read them (a Quire::Schema: each schema's Kind, the item
      # type as the store applies it: its states, what a page's workflow reads)
      def schema = @schema ||= Quire::Schema.new(*@definitions, values: values)

      # The store's values, by type (Schemas::Values: its states, moves, validates)
      def values = @catalog.values(@current_id)

      # --- the stores ---

      def current_store_id = @current_id

      def current=(store)
        @current_id = @catalog.store_id!(store)
        @catalog.current_id = @current_id
      end

      def store_id!(ref) = @catalog.store_id!(ref)
      def store_info(name) = @catalog.store_info(name)
      def reachable?(name) = @catalog.reachable?(name)
      def stores = @catalog.stores

      # --- a request ---

      # Forget what was located (a new request); the stores and the classes stay
      def reset! = @catalog.reset!

      # A write went through: what was located may have changed
      def written! = @catalog.written!

      # An app's own model files (app/models/item.rb): each reopens a built class (class Item) to
      # add scopes, methods and a form's own validations, read in models, where the classes are
      # named. Only what is added: a rule that must hold is the schema's or the tool's. Each file
      # once a class (a second store's registry of the same classes reads none again)
      def load_extensions(dir)
        Dir.glob(File.join(dir, "*.rb")).each do |file|
          next unless Quire::Builder.first_load?(file, classes)

          @models.module_eval(File.read(file), file, 1)
        end
      end

      def inspect = "#<#{self.class.name} #{@classes.keys.join(" ")} store #{@current_id}>"

      private

      # The store's values with its schemas (at load: what a record's validations read); given
      # beside given schemas, no call
      def read_values(values)
        return @catalog.values(@current_id) unless values || @given

        @catalog.values!(@current_id, (values || {}).to_h { |t, v| [t.to_s, Schemas::Values.new(t, v)] })
      end

      # The module naming the store's classes (Item, Report) and Store: where an app's extension
      # files are read
      def models_module
        Module.new.tap do |mod|
          @classes.each_value { |klass| mod.const_set(Schemas.class_name(klass.kind.name), klass) }
          mod.const_set(:Store, @catalog.store_class)
        end
      end
    end

    class << self
      # The models of a store's schemas (Registry.new): Anfs::Model.load(store: "anfs/technical")
      def load(**) = Registry.new(**)
    end
  end
end
