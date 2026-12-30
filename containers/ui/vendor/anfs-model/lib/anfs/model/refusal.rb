# frozen_string_literal: true

module Anfs
  module Model
    # A command's refusal as a record's errors (Persistence#save and destroy, Quire's write): a
    # field error on its field when the record has that attribute, the error's code its type
    # (invalid when it gives none); a field the record has no attribute of on base, the field named
    # (ActiveModel reads an error's attribute off the record: one it lacks would raise); any other
    # refusal on base. What is no refusal (a terminal needed, the API's timeout) raises.
    module Refusal
      module_function

      def add(record, error)
        raise error if error.is_a?(::Anfs::SDK::NeedsTerminal) || error.is_a?(::Anfs::SDK::TimedOut)

        unless error.field?
          record.errors.add(:base, :refused, message: error.message)
          return
        end

        code = error.field_code.to_s.empty? ? :invalid : error.field_code.to_sym
        attribute = attribute_of(record, error.field)
        if attribute
          record.errors.add(attribute, code, message: error.message)
        else
          record.errors.add(:base, code, message: named(error.field, error.message))
        end
      end

      # The record's attribute a field is (a field renamed: its attribute), nil when it has none
      def attribute_of(record, field)
        renamed = record.class.respond_to?(:renamed) ? record.class.renamed : {}
        name = renamed.fetch(field.to_s, field.to_s)
        name.to_sym if record.class.respond_to?(:attribute_names) && record.class.attribute_names.include?(name)
      end

      def named(field, message)
        message.to_s.match?(/\A#{Regexp.escape(field.to_s)}\b/) ? message.to_s : "#{field}: #{message}"
      end
    end
  end
end
