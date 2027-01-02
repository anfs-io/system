# frozen_string_literal: true

module DsmUi
  # What a kind's generic list shows (DsmUi::Records' kinds): its columns and facets from its
  # schema's fields (an enum a facet, a short whole number's range too; the kind where the class
  # has several; the state, its choices the store's states), the schema's `ui:` display hints
  # first (label, columns, facets, sort: schema.yml's), as an Anfs::Facets built once per kind
  module RecordLists
    LOCK = Mutex.new
    # A kind's first columns when its schema gives none: those of these it has, in this order
    DEFAULT_COLUMNS = %w[title name state status kind created_at].freeze
    # A field a facet is offered for even with no enum: its values are the store's (its states)
    # or the rows'
    VALUE_FACETS = %w[state status kind].freeze
    # Fields never a column nor a facet: the record's own keys and its lists of text
    HIDDEN = %w[type id refs verified generated tags].freeze
    MAX_COLUMNS = 6
    # A whole number's range offered as a facet's choices when it has fewer values than this
    RANGE = 10

    module_function

    # Its columns' keys: the schema's (ui.columns: its fields, or a method of its class, an
    # extension's), else the defaults it has, then its other fields up to MAX_COLUMNS; the kind
    # only where it filters nothing
    def columns(kind)
      names = shown(kind)
      hinted = hints(kind, "columns").select { names.include?(it) || kind.klass.method_defined?(it) }
      return hinted unless hinted.empty?

      first = DEFAULT_COLUMNS & names
      (first + (names - first).reject { many?(kind, it) }).first(MAX_COLUMNS)
    end

    # The fields a list may show: the kind only where it filters nothing and the class has several
    def shown(kind)
      names = kind.fields.map(&:name) - HIDDEN
      kind.filter || kind.klass.kind.kinds.size == 1 ? names - ["kind"] : names
    end

    def hints(kind, key) = Array(kind.ui[key]).map(&:to_s)

    def many?(kind, key) = kind.field(key)&.many? || false

    # Its facets' keys: the schema's (ui.facets), else each field with an enum and those of
    # VALUE_FACETS it has
    def facets(kind)
      names = shown(kind)
      hinted = hints(kind, "facets") & names
      return hinted unless hinted.empty?

      names.select { enum(kind.field(it)) || VALUE_FACETS.include?(it) }
    end

    # A field's values, when it has a list of them (an enum, or its items'; a whole number's range
    # of fewer than RANGE), nil else
    def enum(field)
      return unless field

      field.enum || items_enum(field) || range(field)
    end

    def items_enum(field) = field.items.is_a?(Hash) ? field.items["enum"] || field.items[:enum] : nil

    def range(field)
      low = field.minimum
      high = field.maximum
      return unless field.type == "integer" && [low, high].all?(Integer) && high - low < RANGE

      (low..high).to_a
    end

    # A record's value for a key, as a cell and a facet read it: text, a list's each as text
    def value(record, key)
      value = record.class.field_names.include?(key) ? record[key] : record.public_send(key)
      case value
      when nil then nil
      when Array then value.map { text(it) }
      else text(value)
      end
    end

    def text(value) = value.respond_to?(:iso8601) ? value.iso8601 : value.to_s

    # The order when none is asked: the schema's (ui.sort: "<field> [asc|desc]"), else the newest
    # first where it has created_at
    def sort_default(kind, columns)
      key, dir = kind.ui["sort"].to_s.split
      return [key, dir == "asc" ? "asc" : "desc"] if key && columns.include?(key)

      %w[created_at desc] if columns.include?("created_at")
    end

    # The list's filters for a kind: an Anfs::Facets of its facets and columns, built once by its
    # class, its name and the store's values (states: the state facet's choices, in their order)
    def filters_class(registry, kind)
      states = registry.values[kind.type]&.state_names
      LOCK.synchronize { (@built ||= {})[[kind.klass, kind.name, states]] ||= build_filters(kind, states) }
    end

    def build_filters(kind, states)
      columns = ["id", *columns(kind)].uniq
      facets = facets(kind).to_h { [it, choices(kind, it, states)] }
      filters(facets, sort_columns(kind, columns), sort_default(kind, columns), columns)
    end

    # A facet's choices offered first: its enum's, the state's the store's states
    def choices(kind, key, states) = enum(kind.field(key))&.map(&:to_s) || (states if key == "state")

    def sort_columns(kind, columns)
      columns.map do |key|
        field = kind.field(key)
        type = field && (field.date? || field.instant?) ? "time" : nil
        Anfs::Sort::Column.new(key:, label: title(key), type:, value: ->(row) { RecordLists.cell(row, key) })
      end
    end

    # facets: {key => its choices offered first}
    def filters(facets, sort_columns, default, columns)
      Class.new(Anfs::Facets) do
        facets.each do |key, fixed|
          facet key, RecordLists.title(key), value: ->(row) { RecordLists.value(row, key) }, fixed:
        end
        sorts(sort_columns, default:)
        define_method(:text) { |row| RecordLists.text_of(row) }
        define_singleton_method(:columns) { columns }
      end
    end

    # What q's words are looked for in: its id, title and name
    def text_of(row) = "#{row.id} #{value(row, "title")} #{value(row, "name")}".downcase

    # What a cell sorts by: a list's values joined
    def cell(record, key) = Array(value(record, key)).join(", ")

    # What a cell shows: a time to the minute, in its own offset; a list's values joined
    def display(record, key)
      value = record.class.field_names.include?(key) ? record[key] : record.public_send(key)
      return value.strftime("%Y-%m-%d %H:%M") if value.respond_to?(:strftime) && value.respond_to?(:hour)

      cell(record, key)
    end

    # The columns a page's records give a value in (the id always): a field no record has is none
    def given(columns, records)
      columns.select { |key| key == "id" || records.any? { !cell(it, key).empty? } }
    end

    # Whether a facet has a value in any record (its fixed choices alone, or none, are no facet)
    def valued?(filters, facet)
      filters.selected.key?(facet.key) ||
        filters.choices(facet).any? { |value, count| value != Anfs::Facets::NONE && count.to_i.positive? }
    end

    # A key as a heading: created_at "Created", window_to_at "Window to", item_ids "Items"
    def title(key)
      words = key.to_s.sub(/_ids\z/, "s").sub(/_id\z/, "").sub(/_at\z/, "").sub(/\Acreated\z/, "created")
      words.tr("_", " ").capitalize
    end
  end
end
