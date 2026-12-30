# frozen_string_literal: true

module Anfs
  module Model
    # The models built from a store's document types (keel, anfs-klmu0; seaside Q2): read once at
    # load through the gateway (wim.item_type.show: Quire's type as the store applies it, hearth
    # Q1 d; rsm.report_type.show, Quire 2's report, scholar; anfsd keeps them by the store's
    # version), built in about a millisecond, in models (a Module: Item, Report, the Unit model
    # the tool's OpenRPC generates, Store). An app's extension files reopen
    # them (load_extensions). The stores are reached by the gateway alone, named by their id on
    # every call.
    #
    #   models = Anfs::Model.load(store: "anfs/technical", extensions: "app/models")
    #   Item = models.model(:item)
    #   Item.where(state: "ready").preload(:unit).each { ... }
    #   Item.in("rws").find("rws-0nwz").external_blocked_by.map(&:find)
    #   models.model(:report).last.items      # the items its item_ids name; item.reports its inverse
    class Registry
      class << self
        # The registry built last: GlobalID's default locator resolves a store id through it
        attr_accessor :current
      end

      attr_reader :gateway, :schema, :models, :locator

      # store: the store whose item type it builds from, and what Item.where reads (Store.current;
      # nil: the current directory's, as the tools take none);
      # item_type: the type itself, read already (bin/models-dump --type), or a list of the types
      # read already, the item's first (then the report's); gateway: else one over client
      # (Anfs::Model.client)
      def initialize(store:, client: nil, gateway: nil, item_type: nil, extensions: nil)
        @gateway = gateway || Gateway.new(client || Model.client)
        @stores = {}
        @generated = {}
        # a type given (read already) builds with no call: its store taken as named
        @current_id = item_type ? store.to_s : store_id!(store)
        types = item_type.is_a?(Array) ? item_type : [item_type].compact
        types = [@gateway.item_type(store: @current_id), *@gateway.types(store: @current_id)] if types.empty?
        @schema = Quire::Schema.new(*types)
        @models = Module.new
        @locator = Quire::Locator.new(self)
        build!
        Quire::StoreLocator.install!
        self.class.current = self
        load_extensions(extensions) if extensions
      end

      # A built class by its kind (:item), or the generated model of a kind the type names (:unit)
      def model(kind) = @classes.fetch(kind.to_s) { generated(kind.to_s) }
      def classes = @classes.values
      def store_class = @models::Store

      # --- the stores ---

      def current_store_id = @current_id

      def current=(store)
        @current_id = store_id!(store)
      end

      # A store's id from any of its names (its id, wsm repository id or label) or a Store;
      # StoreNotReachable when none here has it. One call for a name not seen yet
      def store_id!(ref)
        ref = ref.id if ref.is_a?(Store)
        store_info(ref&.to_s).fetch("id")
      end

      # dsm.store.show's answer for a store, kept by each of its names (a store not reachable
      # here kept too: asked once)
      def store_info(name)
        found = @stores.fetch(name) do
          info = begin
            @gateway.store(name)
          rescue StoreNotReachable => e
            e
          end
          remember_store(name, info)
        end
        raise found if found.is_a?(StoreNotReachable)

        found
      end

      def reachable?(name)
        store_info(name.to_s)
        true
      rescue StoreNotReachable
        false
      end

      # Every store this machine has, by id (dsm.store.list)
      def stores = @gateway.stores.filter_map { it["id"] }

      # The fields a kind's view's rows hold: the rows of the tool's list its view gives (wim list's,
      # as the OpenRPC declares them)
      def view_fields(kind)
        method = VIEW_ROWS.fetch(kind.to_s)
        result = ::Anfs::SDK::RESULTS.fetch(method).first
        result.specs.keys.map { ::Anfs::SDK::Result.wire_key(it) }
      end

      # The model a kind's tool generates from its OpenRPC (unit: Anfs::Model::Wim::Unit, Q6 a),
      # as the registry's subclass of it: its calls through the gateway, its inverses (unit.items)
      def generated(kind)
        @generated[kind] ||= begin
          base = generated_base(kind)
          sub = Class.new(base)
          sub.client = @gateway
          sub.define_singleton_method(:name) { base.name.split("::").last }
          define_inverses(sub, kind)
          @models.const_set(kind.camelize, sub)
          sub
        end
      end

      # --- a request ---

      # Forget what was located (a new request); the stores and the classes stay
      def reset! = @locator.reset!

      # A write went through: what was located may have changed
      def written! = @locator.reset!

      # An app's own model files (app/models/item.rb): each reopens a built class (class Item) to
      # add scopes, methods and a form's own validations, read in models, where the classes are.
      # Only what is added: a rule that must hold is the schema's or the tool's
      def load_extensions(dir)
        Dir.glob(File.join(dir, "*.rb")).each { @models.module_eval(File.read(it), it, 1) }
      end

      def inspect = "#<#{self.class.name} #{@schema.label} store #{@current_id}>"

      # The tool whose list's rows a kind's view gives, by kind (Gateway::KINDS's view)
      VIEW_ROWS = { "item" => "wim.item.list", "report" => "rsm.report.list" }.freeze

      # The tool whose models are generated for the kinds a type names but does not describe
      GENERATED_TOOL = "Wim"

      private

      def build!
        store = Class.new(Store)
        store.registry = self
        @models.const_set(:Store, store)
        @classes = Quire::Builder.new(self).build(@models)
        registry = self
        @schema.kinds.each_value do |kind|
          store.define_method(kind.plural) { registry.model(kind.name).in(self) }
        end
        @schema.other_kinds.each do |kind|
          store.define_method(kind.pluralize) { registry.model(kind).where(store: id) }
        end
      end

      def remember_store(name, info)
        @stores[name] = info
        return info if info.is_a?(StoreNotReachable)

        [info["id"], info["store"], info.dig("source", "id")].compact.each { @stores[it] ||= info }
        info
      end

      def generated_base(kind)
        Model.const_get(GENERATED_TOOL).const_get(kind.camelize, false)
      rescue NameError
        raise ArgumentError, "the item type names class_name #{kind}, which neither it describes nor " \
                             "Anfs::Model::#{GENERATED_TOOL} generates (its list and show)"
      end

      def define_inverses(sub, kind)
        registry = self
        @schema.inverses_of(kind).each do |a|
          sub.define_method(a.inverse_of) do
            registry.model(a.owner).in(scope.fetch("store") { registry.current_store_id }).where(a.field => key)
          end
        end
      end
    end

    class << self
      # The models of a store's item type (Registry.new): Anfs::Model.load(store: "anfs/technical")
      def load(**) = Registry.new(**)
    end
  end
end
