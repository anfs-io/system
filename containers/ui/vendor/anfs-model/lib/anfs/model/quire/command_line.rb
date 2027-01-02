# frozen_string_literal: true

module Anfs
  module Model
    module Quire
      # Rails' to_sql for the toolkit API (Relation#to_cli, robin's 7): the command line a
      # relation's read is, ready to paste, built from the params the gateway sends (a method is
      # its tool's command by its words: dsm.record.list is dsm record list). The store engine
      # filters a value or any of some, the key; a range, a nil, a pair, a boolean, the order and
      # the limit are matched in Ruby after the call: the line names them in a trailing comment, so
      # it stays what is run.
      #
      #   Item.where(state: "ready", unit: "dsm").order(:priority).limit(20).to_cli
      #   # => "dsm record list --store vl3fvukzbv --view wim --where state=ready --where unit_id=dsm --json
      #   #     # then in Ruby: order(priority: :asc).limit(20)"
      module CommandLine
        module_function

        def line(relation)
          klass = relation.klass
          key = klass.kind.key
          conds = relation.conditions
          return "# no call: none, nothing matches" if relation.null_relation?

          wheres = Reader.wheres(key, conds)
          return "# no call: #{ruby_where(conds)} names no #{key}, nothing matches" unless wheres

          lines = reads(klass, relation.store_id, wheres).map { |method, params| command(method, params) }
          with_rest(lines.join("\n"), relation, conds)
        end

        # Each read of a class in a store: [its method, its params]
        def reads(klass, store_id, wheres)
          gateway = klass.registry.gateway
          klass.registry.reads(klass.kind, store_id).map do |read|
            [read.method, gateway.rows_params(read, store: store_id, where: wheres)]
          end
        end

        # The relation's line, then each preload's (the records the first line reads name their ids)
        def lines(relation)
          out = [line(relation)]
          return out if relation.preloads.empty?

          records = relation.loaded? ? relation.to_a : relation.spawn(preloads: []).to_a
          relation.preloads.each do |name|
            reflection = relation.klass.reflect_on_association(name) or
              raise ArgumentError, "#{relation.klass.name} has no association #{name} to preload"
            out.concat(preload_lines(reflection, records))
          end
          out
        end

        def preload_lines(reflection, records)
          return external_lines(reflection, records) if reflection.external?

          reflection.preload_queries(records).map do |q|
            q.is_a?(Relation) ? line(q) : command(q.to_request.method, q.to_request.params)
          end
        end

        # An external preload's: the rows' GlobalIDs, a read of each store they name (when it is
        # reachable here)
        def external_lines(reflection, records)
          klass = reflection.klass
          gids = records.flat_map { Array(it[reflection.field]) }.grep(GlobalID).uniq
          gids.group_by(&:app).flat_map do |store_id, list|
            where = Reader.wheres(klass.kind.key, { klass.kind.key => list.map(&:model_id).uniq })
            reads(klass, store_id, where).map do |method, params|
              "#{command(method, params)} # if the store is reachable here"
            end
          end
        end

        # The tool's command for a method and its params: its words, each param a flag (a list's
        # values each one), then --json
        def command(method, params)
          words = method.split(".")
          out = words.dup
          params.each do |name, value|
            next if value.nil? || value == false || name.to_s == "yes"

            flag = "--#{name.to_s.tr("_", "-")}"
            case value
            when true then out << flag
            when Array then value.each { out.push(flag, it.to_s) }
            else out.push(flag, value.to_s)
            end
          end
          (out << "--json").map { shell(it) }.join(" ")
        end

        # A word as a shell reads it: bare when it is safe (state=ready, id=a,b), else quoted
        def shell(word) = word.match?(%r{\A[\w@%+=:,./-]+\z}) ? word : "'#{word.gsub("'") { %q('\'') }}'"

        def with_rest(text, relation, conds)
          after = in_ruby(relation, rest(conds))
          after ? "#{text} # then in Ruby: #{after}" : text
        end

        def rest(conds) = conds.reject { |_, c| Reader.pushable?(c) }

        # What is done after the call, as the relation's methods say it
        def in_ruby(relation, rest)
          parts = []
          parts << ruby_where(rest) unless rest.empty?
          relation.negations.each { parts << "where.not(#{pairs(it)})" }
          if relation.in_order
            parts << "in_order_of_keys(#{relation.in_order.map { value(it) }.join(", ")})"
          elsif relation.ordering.any?
            parts << "order(#{relation.ordering.map { |f, d| "#{f}: :#{d}" }.join(", ")})"
          end
          parts << "offset(#{relation.offset_value})" if relation.offset_value
          parts << "limit(#{relation.limit_value})" if relation.limit_value
          parts.empty? ? nil : parts.join(".")
        end

        def range(val)
          from = val.begin.nil? ? "" : value(val.begin)
          to = val.end.nil? ? "" : value(val.end)
          "#{from}#{val.exclude_end? ? "..." : ".."}#{to}"
        end

        def ruby_where(conds) = "where(#{pairs(conds)})"
        def pairs(conds) = conds.map { |f, c| "#{f}: #{value(c)}" }.join(", ")

        def value(val)
          case val
          when Range then range(val)
          when Date, Time then val.iso8601
          when Hash then "{#{val.map { |k, v| "#{k}: #{value(v)}" }.join(", ")}}"
          when Array then "[#{val.map { value(it) }.join(", ")}]"
          else val.inspect
          end
        end
      end
    end
  end
end
