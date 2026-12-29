# frozen_string_literal: true

module Anfs
  module Model
    module Quire
      # A built record's write (Base#save): its changed fields as the tool's KEY=VALUE assignments
      # through the gateway (wim.item.update, if: the version it was read at), then its row read
      # again. Only the record's own fields: an inverse is the other end's, never written here
      # (seaside Q9). A refusal is its errors (a field error on its field, any other on base); a
      # stale edit StaleObjectError. Writes stay the tools' until zinc (keel's read-only start).
      module Persistence
        module_function

        def write(record)
          klass = record.class
          refuse_new!(klass) if record.new_record?
          changes = record.changes_for_disk
          return true if changes.empty?

          registry = klass.registry
          registry.gateway.update(klass.kind.name, store: record.store_id, id: record.key,
                                                   assignment: assignments(klass, changes), version: record.version)
          registry.written!
          record.written!(klass.reader.get(record.store_id, record.key))
          true
        rescue ::Anfs::SDK::Stale => e
          raise StaleObjectError, "#{klass.kind.name} #{record.key}: #{e.message}"
        rescue ::Anfs::SDK::CallFailed => e
          refuse(record, e)
          false
        end

        def refuse_new!(klass)
          raise NotSupported,
                "a new #{klass.kind.name} is its tool's create (wim create): not written through the models yet"
        end

        # Values as KEY=VALUE: a list comma-separated, nil (taken out) empty, a time its ISO 8601
        # text with its offset; an external field's pairs and a map are not written yet (cabbage)
        def assignments(klass, changes)
          changes.map do |name, value|
            if klass.kind.field(name)&.association&.external? || value.is_a?(Hash) || Array(value).any?(Hash)
              raise NotSupported, "#{klass.kind.name}.#{name}: a map is not written through the models yet"
            end

            "#{name}=#{text(value)}"
          end
        end

        def text(value)
          case value
          when nil then ""
          when Array then value.map { text(it) }.join(",")
          when Time, Date, DateTime then value.iso8601
          else value.to_s
          end
        end

        def refuse(record, error)
          raise error if error.is_a?(::Anfs::SDK::NeedsTerminal) || error.is_a?(::Anfs::SDK::TimedOut)

          if error.field?
            record.errors.add(error.field.to_sym, error.field_code.empty? ? :invalid : error.field_code.to_sym,
                              message: error.message)
          else
            record.errors.add(:base, :refused, message: error.message)
          end
        end
      end
    end
  end
end
