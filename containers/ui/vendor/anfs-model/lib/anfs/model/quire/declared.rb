# frozen_string_literal: true

module Anfs
  module Model
    module Quire
      # What the item type's declarations derive of a record, never written (crag Q2, Q5, Q10), as
      # the tool derives it (wim show and list): a field's inherited value (x-quire-inherit: a
      # subtask with no epic_id is in its parent's epic, up the chain) and a rollup (the type's
      # capabilities.rollup: an epic's progress over the records under it, and its done). Read
      # from the schema, never keyed by a kind's name. Included in Base.
      module Declared
        # The rollup of a record of a rollup kind: the records under it of no rollup kind (total)
        # and those done or dropped (done); done? when there are some and every one is
        Rollup = Struct.new(:done, :total) do
          def done? = total.positive? && done == total
          def to_s = "#{done}/#{total}"
        end

        # Its value of <name>, its own or, with none, the one it inherits (the record its
        # x-quire-inherit field names, theirs, up the chain); nil when the field inherits nothing
        # or its kind has it not
        def inherited_value(name)
          name = name.to_s
          own = self[name]
          return own if own.present?

          field = self.class.kind.field(name)
          return own unless field&.inherit && field.on?(self["kind"])

          node = self
          seen = [key]
          while (up = node[field.inherit]).present? && !seen.include?(up)
            seen << up
            node = self.class.in(store_id).find_by(self.class.kind.key => up) or break
            return node[name] if node[name].present?
          end
          nil
        end

        # Whether its value of <name> is inherited (none of its own, one from up the chain)
        def inherited_value?(name) = self[name.to_s].blank? && inherited_value(name).present?

        # Whether its kind has the rollup capability (an epic: Quire's item.yml)
        def rollup? = self.class.kind.capable?("rollup", self["kind"])

        # Its rollup (rollup kinds only, else nil): the records of its store under it, one read of
        # them all. A record is under the first record its under: fields name (its own value or
        # inherited), and so on up; one of a rollup kind is counted by none (its own are)
        def rollup
          return nil unless rollup?
          return @rollup if defined?(@rollup) && @rollup

          kind = self.class.kind
          records = self.class.in(store_id).to_a
          by_key = records.to_h { [it.key, it] }
          ups = records.to_h { [it.key, Declared.up_of(it, kind, by_key)] }
          under = records.select do |r|
            !kind.capable?("rollup", r["kind"]) && Declared.under?(r.key, key, ups)
          end
          done = under.count { %w[done dropped].include?(kind.category(it["state"])) }
          @rollup = Rollup.new(done, under.size)
        end

        # The state a read shows: a rollup record of an open state whose rollup is done is in the
        # type's first state of the done category (derived, never written); else its own
        def derived_state
          state = self["state"]
          return state unless rollup?

          category = self.class.kind.category(state)
          return state if %w[done dropped].include?(category) || !rollup.done?

          self.class.kind.first_state("done") || state
        end

        # A validation (the builder's, when the type declares a rollup): a record of a rollup kind
        # given a state of the done category (its state or its kind changed) is refused, its
        # error on state, as the tool refuses it
        def rollup_state
          return unless rollup? && (new_record? || attribute_changed?("state") || attribute_changed?("kind"))
          return unless self.class.kind.category(self["state"]) == "done"

          errors.add(:state, "is derived for kind #{self["kind"]}, never set: done when every record under it " \
                             "is done or dropped")
        end

        # The record <record> is under (its first under: field's value, own or inherited within
        # <by_key>, the store's records by key)
        def self.up_of(record, kind, by_key)
          kind.capability_fields("rollup", "under").each do |f|
            v = inherited_in(record, kind.field(f), by_key)
            return v if v.present?
          end
          nil
        end

        # A record's value of <field>, own or inherited, among the records read (no call)
        def self.inherited_in(record, field, by_key)
          return nil unless field

          own = record[field.name]
          return own if own.present? || field.inherit.nil? || !field.on?(record["kind"])

          node = record
          seen = [record.key]
          while (up = node[field.inherit]).present? && !seen.include?(up) && (node = by_key[up])
            seen << up
            return node[field.name] if node[field.name].present?
          end
          nil
        end

        # Whether <key> is under <root> (its ups' chain reaches it)
        def self.under?(key, root, ups)
          seen = [key]
          node = ups[key]
          while node && !seen.include?(node)
            return true if node == root

            seen << node
            node = ups[node]
          end
          false
        end
      end
    end
  end
end
