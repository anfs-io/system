# frozen_string_literal: true

require "active_model"
require "globalid"
require "time"

module Anfs
  module Model
    module Quire
      # ActiveModel types for the schema's fields: lists and maps kept as they are read (no cast)
      # and changed in place when their contents differ (item.blocked_by_ids << id is a change
      # Dirty sees); a time that keeps its offset; text never cast from another type; an external
      # association's GlobalIDs
      module Types
        class Collection < ActiveModel::Type::Value
          def changed_in_place?(raw_old_value, new_value) = raw_old_value != new_value
          def cast_value(value) = deep_dup(value)
          def deserialize(value) = deep_dup(value)

          private

          def deep_dup(value)
            case value
            when Array then value.map { deep_dup(it) }
            when Hash then value.to_h { |k, v| [k, deep_dup(v)] }
            else value
            end
          end
        end

        class List < Collection
          def type = :list
        end

        class Map < Collection
          def type = :map
        end

        # A value of more than one JSON type (needs: person, or a list holding it): kept as read
        class Any < Collection
          def type = :value
        end

        class Day < ActiveModel::Type::Date
          def type = :day
        end

        # A time as FORMAT 3 writes it, quoted ISO 8601 with its offset, read as a Time that keeps
        # that offset (ActiveModel's DateTime would move it to UTC)
        class Instant < ActiveModel::Type::Value
          def type = :instant

          def cast_value(value)
            case value
            when Time then value
            when DateTime then value.to_time
            when Date then Time.new(value.year, value.month, value.day)
            when String then Time.iso8601(value)
            end
          rescue ArgumentError
            nil
          end
        end

        # Text, never cast from another type: a value of the wrong type stays wrong, and the
        # schema's type check (before the cast) says so
        class Text < ActiveModel::Type::Value
          def type = :text
        end

        # An external association's field: on disk {store_id, record_id} entries, in the model
        # GlobalIDs, gid://<store_id>/<Kind>/<record_id> (rails/globalid). Takes a GlobalID, its
        # text, a record or a pair; written back as the pair. Anything else is kept, for the
        # schema's check to refuse
        class External < ActiveModel::Type::Value
          attr_reader :model_name

          def initialize(model_name:, many:)
            super()
            @model_name = model_name
            @many = many
          end

          def type = :global_id
          def cast_value(value) = @many ? Array(value).map { one(it) } : one(value)
          def deserialize(value) = value.nil? ? nil : cast_value(value)

          def serialize(value)
            return nil if value.nil?

            @many ? Array(value).map { pair(it) } : pair(value)
          end

          def changed_in_place?(raw_old_value, new_value) = raw_old_value != serialize(new_value)

          private

          def one(value)
            case value
            when GlobalID::Identification then value.to_global_id
            when String then GlobalID.parse(value) || value
            when Hash then from_pair(value)
            else value
            end
          rescue URI::Error, ArgumentError
            value
          end

          def from_pair(value)
            store_id = value["store_id"] || value[:store_id]
            record_id = value["record_id"] || value[:record_id]
            return value unless value.size == 2 && store_id.is_a?(String) && record_id.is_a?(String)

            GlobalID.new(URI::GID.build(app: store_id, model_name: @model_name, model_id: record_id))
          end

          def pair(value) = value.is_a?(GlobalID) ? { "store_id" => value.app, "record_id" => value.model_id } : value
        end

        module_function

        # model_name: an external field's target class's name (Anfs::Report), its GlobalIDs'
        def for(field, model_name: nil)
          if field.association&.external?
            return External.new(model_name: model_name || field.association.kind.camelize,
                                many: field.many?)
          end
          return Any.new if field.type.nil?

          case field.type
          when "array" then List.new
          when "object" then Map.new
          when "integer" then ActiveModel::Type::Integer.new
          when "boolean" then ActiveModel::Type::Boolean.new
          when "string" then string(field)
          else ActiveModel::Type::Value.new
          end
        end

        def string(field)
          if field.date? then Day.new
          elsif field.instant? then Instant.new
          else Text.new
          end
        end
      end
    end
  end
end
