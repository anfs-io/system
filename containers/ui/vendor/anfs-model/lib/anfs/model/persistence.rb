# frozen_string_literal: true

module Anfs
  module Model
    # A record's writes (Base includes it): create, save (update), destroy (remove) and its noun's
    # other verbs, each its command's call. A refusal (the command's CallFailed) is its errors; a
    # stale edit StaleObjectError; the API's own errors (Refused, ConnectionError, ...) raise.
    module Persistence
      # Its show again: every field, its version, no changes
      def reload
        fresh = self.class.find(key, **scope.transform_keys(&:to_sym))
        @attributes = fresh.instance_variable_get(:@attributes)
        @detailed = true
        clear_changes_information
        self
      end

      # A new record: its create; else its update with the changed fields only (and its
      # version, when its command takes one). False when the command refused it, its errors
      # saying why (a field error: on that field; any other: on base); StaleObjectError when it
      # changed since it was read. Read again after a write (its new version).
      def save
        errors.clear
        persisted? ? write_update : write_create
        true
      rescue ::Anfs::SDK::Stale => e
        raise StaleObjectError, "#{self.class.spec.noun} #{key}: #{e.message}"
      rescue ::Anfs::SDK::CallFailed => e
        refuse(e)
        false
      end

      def save! = save || raise(RecordInvalid, self)

      # The Request its save would send, not sent (a job's: the ui runs it streaming)
      def save_request
        method, params = persisted? ? update_call : create_call
        ::Anfs::SDK::Request.of(method, params)
      end

      # Its remove; false and errors when the command refused it
      def destroy
        remove = self.class.spec.remove or raise NotSupported, "#{self.class.spec.noun} has no remove"
        errors.clear
        client.call(remove.fetch(:method), call_params(remove).merge(remove.fetch(:key) => key))
        @destroyed = true
        freeze
      rescue ::Anfs::SDK::CallFailed => e
        refuse(e)
        false
      end

      private

      # A verb of its noun, on this record: its key in the param the command takes it in, the
      # scope it takes (names), the rest as given
      def run_verb(method, key_param, names, params, &)
        client.call(method, scope.slice(*names).merge(self.class.wire(params)).merge(key_param => key), &)
      end

      def write_create
        method, params = create_call
        created = created_key(client.call(method, params))
        @persisted = true
        public_send(:"#{self.class.spec.key}=", created) if created
        created ? reload : changes_applied
      end

      def write_update
        return if changes.empty?

        client.call(*update_call)
        reload
      end

      def create_call
        create = self.class.spec.create or raise NotSupported, "#{self.class.spec.noun} has no create"
        names = create.fetch(:params)
        values = create_values(create)
        params = values.slice(*names)
        rest = values.except(*names)
        params[create[:fields] || no_param(create, rest)] = assignments(rest) if rest.any?
        [create.fetch(:method), scope.slice(*names).merge(params).merge(yes(names))]
      end

      # Its attributes as a create's params: its key in the create's key param (none when the
      # command gives it its key)
      def create_values(create)
        values = attributes.compact
        key = values.delete(self.class.spec.key.to_s)
        create[:key] && key ? values.merge(create[:key] => key) : values
      end

      def no_param(create, rest) = raise(ArgumentError, "#{create.fetch(:method)} takes no #{rest.keys.join(", ")}")

      def update_call
        update = self.class.spec.update or raise NotSupported, "#{self.class.spec.noun} has no update"
        changed = changes.transform_values(&:last)
        params = call_params(update).merge(update.fetch(:key) => key)
        params.merge!(update[:assignment] ? { update[:assignment] => assignments(changed) } : changed)
        [update.fetch(:method), params.merge(version_param(update))]
      end

      # The version it was read at, in the update's if (core's stale-edit check): none when the
      # command takes none or it has none
      def version_param(update)
        version = self.class.spec.version && attribute_was(self.class.spec.version.to_s)
        update[:if] && version ? { update[:if] => version } : {}
      end

      # Its scope, and yes when the command takes it (a write asks nothing through the API)
      def call_params(call) = scope.slice(*call.fetch(:params)).merge(yes(call.fetch(:params)))

      def yes(names) = names.include?("yes") ? { "yes" => true } : {}

      # Values as KEY=VALUE assignments: a list comma-separated, nil (taken out) empty
      def assignments(values)
        values.map { |name, value| "#{name}=#{value.is_a?(Array) ? value.join(",") : value}" }
      end

      # The key the create's messages name: a message with the key's field, or id
      def created_key(result)
        field = self.class.spec.key.to_s
        message = Array(result).find { it.is_a?(Hash) && (it[field] || it["id"]) }
        message && (message[field] || message["id"])
      end

      # A refusal as its errors: a field error on its field, any other on base; what is no
      # refusal (a terminal needed, the API's timeout) raises
      def refuse(error)
        raise error if error.is_a?(::Anfs::SDK::NeedsTerminal) || error.is_a?(::Anfs::SDK::TimedOut)

        if error.field?
          errors.add(error.field.to_sym, error.field_code.empty? ? :invalid : error.field_code.to_sym,
                     message: error.message)
        else
          errors.add(:base, :refused, message: error.message)
        end
        nil
      end
    end
  end
end
