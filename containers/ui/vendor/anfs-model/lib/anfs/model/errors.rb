# frozen_string_literal: true

module Anfs
  module Model
    # Everything the models raise of their own; the SDK's errors (Anfs::SDK::Error) are raised as
    # they are
    class Error < StandardError; end

    # A key that is neither a filter nor an option of the list's command (Relation#where): the
    # command lacks it, and the models filter nothing themselves
    class UnknownFilter < Error; end

    # find's key names no record: its show failed and its list has no row of that key
    class RecordNotFound < Error; end

    # save's record changed since it was read (its command's --if: exit 75, Anfs::SDK::Stale);
    # reload it, then change it again
    class StaleObjectError < Error; end

    # save! or create! refused: the record's errors say why
    class RecordInvalid < Error
      attr_reader :record

      def initialize(record)
        @record = record
        super(record.errors.full_messages.join(", ").then { it.empty? ? "refused" : it })
      end
    end

    # A verb the record's noun has no command for (save of a noun with no update, destroy with no
    # remove)
    class NotSupported < Error; end

    # preload of a relation that cannot be read in one call (its target's filter takes no globs)
    class CannotPreload < Error; end

    # A store not reachable from here (not on this machine; at fleet, outside the token's scope):
    # an external association into it reads unresolved (seaside Q6). A sibling of RecordNotFound
    class StoreNotReachable < Error; end

    # Rails' (6.1): an association of a record marked strict_loading read lazily (seaside Q8)
    class StrictLoadingViolationError < Error; end
  end
end
