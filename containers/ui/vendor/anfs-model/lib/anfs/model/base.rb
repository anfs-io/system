# frozen_string_literal: true

module Anfs
  module Model
    # What every model is (anfs-sbfx0): ActiveModel over the SDK, generated from the schema's
    # grammar (generated/), its overrides by hand (overrides/). It holds no logic of its own: a
    # command refuses what is invalid, and the model shows it as errors.
    #
    #   Anfs::Item.where(space: "anfs", state: "draft")   list   (a Relation; nothing sent yet)
    #   Anfs::Item.find("anfs-x", space: "anfs")          show
    #   Anfs::Item.create(space: "anfs", title: "...")     create; errors on a refusal
    #   item.state = "done"; item.save                     update, the changed fields only, with
    #                                                      its version (StaleObjectError when it
    #                                                      changed since it was read)
    #   item.destroy                                       remove
    #   item.promote                                       another verb of its noun
    #
    # A record is what anfs said when it was read: a list's row has the list's fields, a found
    # one the show's too (detailed?); reload reads it again. Its attributes are the results'
    # fields as the SDK types them (a nested object as a Hash).
    class Base
      include ActiveModel::API
      include ActiveModel::Attributes
      include ActiveModel::Dirty
      include ActiveModel::Serializers::JSON
      include Persistence
      extend Querying
      extend Associations

      # The methods a record has that an attribute may not be named as (the generator renames
      # one: its name and _field)
      RESERVED = %i[
        attributes changes changed changed? errors model_name valid? validate save save! destroy reload
        persisted? new_record? destroyed? detailed? to_key to_param to_model key scope client hash
        freeze frozen? display method send class object_id inspect then tap
      ].freeze

      class << self
        # Its spec; a subclass's is its model's (a registry's own Unit, keel)
        def spec = @spec || (superclass.spec if superclass.respond_to?(:spec))

        # The model's spec (Spec's keywords); the generator's
        def model(noun, **) = @spec = Spec.new(noun:, **)

        # Its attributes, the fields of its list's rows and its show's and its create's own params,
        # untyped (as the SDK typed them); renamed: a field named as a record's own method
        # (RESERVED) => its attribute; secrets: those that hold a secret (Base.secrets)
        def attributes(*names, renamed: {}, secrets: [])
          @renamed = renamed.to_h { |field, name| [field.to_s, name.to_s] }.freeze
          @secrets = secrets.map(&:to_s).freeze
          names.each do |name|
            raise ArgumentError, "#{self.name}: #{name} is a record's own method" if RESERVED.include?(name.to_sym)

            attribute(name)
          end
        end

        # The fields an attribute of another name holds (RESERVED)
        def renamed = @renamed || (superclass.respond_to?(:renamed) ? superclass.renamed : {})

        # The SDK client the models call: Anfs::Model.client (an override per model: client=)
        def client = @client || Model.client
        attr_writer :client

        # A new record, saved (create); errors on it when refused (persisted? false)
        def create(**attributes) = new(**attributes).tap(&:save)
        def create!(**attributes) = new(**attributes).tap(&:save!)

        # Its attributes that hold a secret (a param of its create the API marks x-anfs-sensitive,
        # the generator's secrets:), never shown by inspect or as JSON
        def secrets = @secrets || (superclass.respond_to?(:secrets) ? superclass.secrets : [])

        # The params of a verb's call, from keywords: a Ruby name as its wire one
        def wire(params) = params.compact.transform_keys(&:to_s)

        # The scope params as the wire has them, only those the model keeps
        def scope_params(scope) = wire(scope).slice(*spec.scope)
      end

      # A new record: its attributes, and the scope it is to be made in (space:, store:: the
      # params the noun's commands share that are no attribute of it)
      def initialize(**attributes)
        names = self.class.spec.scope.map(&:to_sym) - self.class.attribute_names.map(&:to_sym)
        @scope = self.class.scope_params(attributes.slice(*names)).freeze
        super(**attributes.except(*names))
      end

      # The params its show, save and destroy send beside its key (the scope it was read or made
      # in; a parent it was given none of, its attribute of that name: an instance's tenant)
      def scope
        own = @scope || {}
        missing = self.class.spec.parents - own.keys
        return own if missing.empty?

        names = self.class.attribute_names
        given = missing.select { names.include?(it) }.to_h { [it, public_send(it)] }.compact
        own.merge(given)
      end

      # Its key: the value its show finds it by
      def key = public_send(self.class.spec.key)

      def persisted? = @persisted == true && !destroyed?
      def new_record? = !@persisted
      def destroyed? = @destroyed == true

      # Whether it was read by its show (every field), not a list's row
      def detailed? = @detailed == true

      def to_key = key.nil? ? nil : [key]
      def to_param = key&.to_s

      def client = self.class.client

      # An association's records, read for every row at once (Relation#preload)
      def preloaded(name, records) = (@preloaded ||= {})[name.to_sym] = records
      def preloaded?(name) = @preloaded&.key?(name.to_sym) || false
      def preloaded_of(name) = @preloaded.fetch(name.to_sym)

      def ==(other) = other.instance_of?(self.class) && !key.nil? && other.key == key && other.scope == scope
      alias eql? ==

      def hash = [self.class, key, scope].hash

      # Its attributes as JSON has them (ActiveModel's), a secret's (Base.secrets) MASKED
      def serializable_hash(...)
        hash = super
        self.class.secrets.each { |name| hash[name] = ::Anfs::SDK::MASKED if hash[name] }
        hash
      end

      def inspect
        shown = attributes.compact.to_h { |name, value| [name, self.class.secrets.include?(name) ? ::Anfs::SDK::MASKED : value] }
        fields = shown.first(6).map { |name, value| "#{name}: #{value.inspect}" }.join(", ")
        "#<#{self.class.name} #{fields}#{", ..." if shown.size > 6}>"
      end
    end
  end
end
