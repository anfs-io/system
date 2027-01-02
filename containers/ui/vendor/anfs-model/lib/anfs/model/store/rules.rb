# frozen_string_literal: true

module Anfs
  module Model
    class Store
      # A store's rules as a Store applies them (sagebrush, anfs-89xei, Q5 d): dsm's declarations
      # (dsm store list|show --json's rules: its record kinds' places and the patterns of their
      # paths, the id and name grammars, their version) and its item type's (dsm schema show anfs/item --store's:
      # the workflow states, the fields), read, never copied; Loading builds a Store from them and
      # keeps it until their version moves. Included in Store (store.rb)
      module Rules
        # A record kind the store keeps (rules.kinds[]): its name (items), noun (item), directory and
        # files' glob, place (the template a record's file is: items/{id}-{slug}.md), match (the
        # pattern its paths match, the id its first group), id rule (prefix: the store's ids; name:
        # the name given), the fields its names are in, its roles (role => field) and links
        Kind = Data.define(:name, :noun, :dir, :files, :place, :match, :id_rule, :names, :roles, :links) do
          # The field read as <role> (state, closed, unit), nil none declared
          def field_for(role) = roles[role.to_s]

          # The role a field is read as, nil none
          def role_of(field) = roles.key(field.to_s)

          # The record id a path (relative to the store) names, nil when it is none of this kind's
          def id_of(path)
            m = match.match(path.to_s)
            m && m[0] == path.to_s ? m[1] : nil
          end
        end

        # A workflow state (the item type's states, in their order): its category (open, active, done,
        # dropped), its place in the order, its colour's role (tone: where the type declares one)
        State = Data.define(:name, :category, :order, :tone)

        # A field of the store's items (the item type's fields), the role their kind reads it as
        Field = Data.define(:name, :role)

        # What a path is: a record of a kind, its id, its path (relative to the store)
        Record = Data.define(:kind, :id, :path)

        # The class side: a Store from its facts, kept by its id until their version moves; which
        # store a path is in
        module Loading
          # A store's object from its facts (dsm store list's row or store show's answer: a Hash or
          # the SDK's result) and its item type (dsm schema show anfs/item --store's: its states and fields;
          # optional), with no registry and no call. Kept by its id: the same object while its rules'
          # version and its type's are the same, built again when either moves
          def load(facts, item_type: nil)
            facts = Store.plain(facts)
            type = item_type && Store.plain(item_type)
            id = facts.fetch("id") { raise ArgumentError, "a store's facts hold its id (dsm store list --json's id)" }
            key = Store.key_of(facts, type)
            loaded_lock.synchronize do
              kept = loaded[id]
              return kept if kept&.loaded_key == key

              loaded[id] = new(id, facts:, item_type: type)
            end
          end

          # Which store a path is in: of the stores given (Store objects, or the facts load takes; none:
          # every one this machine has, through the registry), the one whose clone holds the path, the
          # deepest; nil when none does. It only finds the store: what the path is, is the store's
          # (record_for)
          def for(path, among: nil)
            stores = (among || registry.gateway.stores).map { it.is_a?(Store) ? it : load(it) }
            full = File.expand_path(path.to_s)
            stores.select { it.holds?(full) }.max_by { it.source.length }
          end

          # Forget the stores load kept
          def unload! = loaded_lock.synchronize { loaded.clear }

          # A value with string keys all through, from a Hash or a result (to_h)
          def plain(value)
            value = value.to_h if value.is_a?(::Anfs::SDK::Result::Instance)
            case value
            when Hash then value.to_h { |k, v| [k.to_s, plain(v)] }
            when Array then value.map { plain(it) }
            else value
            end
          end

          # What load keeps a store by: its rules' version, its type's
          def key_of(facts, type) = [facts.dig("rules", "version"), type && (type["version"] || type.hash)]

          private

          def loaded = (@loaded ||= {})
          def loaded_lock = (@loaded_lock ||= Mutex.new)
        end

        # --- its rules ---

        # The rules as dsm gives them (a Hash): version, id_pattern, name_pattern, id_kind, kinds
        def rules
          info.fetch("rules") do
            raise NotSupported, "store #{@id}: dsm gives no rules (dsm store show --json's rules): ppm install anfs/dsm"
          end
        end

        # What a client keeps them by: their version and the item type's
        def version = [rules["version"], item_type&.fetch("version", nil)].compact.join(":")

        # The store's ids (FORMAT.md 2.4) and an item's name, as whole strings
        def id_pattern = @id_pattern ||= whole(rules.fetch("id_pattern"))
        def name_pattern = @name_pattern ||= whole(rules.fetch("name_pattern"))

        # Whether a string is an id by the store's grammar (a record of this store or another's: the
        # prefix is not checked)
        def ref?(string) = id_pattern.match?(string.to_s)

        # Whether a string is an item's name by the store's grammar
        def name?(string) = name_pattern.match?(string.to_s)

        # The record kinds, in the store's order
        def kinds
          @kinds ||= Array(rules["kinds"]).map do |k|
            Kind.new(name: k["kind"], noun: k["noun"], dir: k["dir"], files: k["files"], place: k["place"],
                     match: Regexp.new(k.fetch("match")), id_rule: k["id"], names: Array(k["names"]).freeze,
                     roles: k["roles"].to_h.freeze, links: Array(k["links"]).freeze)
          end.freeze
        end

        # A kind by its name or noun (items, item); nil none
        def kind(name) = kinds.find { it.name == name.to_s || it.noun == name.to_s }

        # The kind a bare id names (rules.id_kind: the items'), nil none
        def id_kind = kind(rules["id_kind"].to_s)

        # What a path names (absolute, in its clone, or relative to it): the Record of the kind whose
        # place it matches; nil when it is none (a document, an attachment, outside the store)
        def record_for(path)
          rel = relative(path) or return
          kinds.each do |k|
            id = k.id_of(rel)
            return Record.new(kind: k.name, id:, path: rel) if id
          end
          nil
        end

        # The path (relative to the store) a record's file is: its kind's place filled in. kind: its
        # name or noun (none: the kind a bare id names); slug: its slug, which a place that holds one
        # needs (it is the record's title's, made when it was written: dsm record show gives the path)
        def path_for(id, slug: nil, kind: nil)
          k = kind ? self.kind(kind) : id_kind
          raise ArgumentError, "store #{@id} has no kind #{kind || "a bare id names"}" unless k

          place = k.place.to_s
          if place.include?("{slug}") && slug.to_s.empty?
            raise ArgumentError, "#{k.name}'s place (#{place}) holds a slug: give slug:"
          end

          place.gsub("{id}", id.to_s).gsub("{name}", id.to_s).gsub("{slug}", slug.to_s)
        end

        # --- its items' workflow and fields (the item type's) ---

        # The workflow states, in their order
        def states
          @states ||= Array(item_type&.fetch("states", nil)).each_with_index.map do |s, i|
            State.new(name: s["name"], category: s["category"], order: i, tone: s["tone"])
          end.freeze
        end

        def state(name) = states.find { it.name == name.to_s }

        # The categories, in their order (open, active, done, dropped)
        def categories = Array(item_type&.fetch("categories", nil)).freeze

        # The items' fields, each with the role the items' kind reads it as
        def fields
          @fields ||= Array(item_type&.fetch("fields", nil)).map do |f|
            name = f.is_a?(Hash) ? f["name"] : f
            Field.new(name:, role: id_kind&.role_of(name))
          end.freeze
        end

        private

        def item_type
          return @item_type if instance_variable_defined?(:@item_type)

          # the item type as this store applies it (its values), when its schemas are read already
          registry = self.class.registry
          registry.values(@id)["item"]&.to_h if registry&.loaded?(@id)
        end

        # A POSIX pattern dsm gives (^...$) as a Ruby one for a whole string
        def whole(pattern) = Regexp.new("\\A#{pattern.delete_prefix("^").delete_suffix("$")}\\z")

        def relative(path)
          p = path.to_s
          return p unless p.start_with?("/")

          dir = source.to_s.chomp("/")
          return if dir.empty? || !p.start_with?("#{dir}/")

          p.delete_prefix("#{dir}/")
        end
      end
    end
  end
end
