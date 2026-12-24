# frozen_string_literal: true

require_relative "concurrent"

module Anfs
  # A collection's dashboard, read (anfs-0ha10): each tile's figure from its read through the
  # toolkit API (the reads at once: Anfs::Concurrent; kept as a page's are: RPC#cached), or from the
  # collection's plugins' counted navs. Never computed beyond counting what the command answered: a
  # figure no command gives is a command first (CLI first).
  class Dashboard
    # What a tile shows: its value (a number or a word), its note (under it), its tone (good, warn,
    # bad, mute), where it links
    Figure = Data.define(:label, :value, :note, :tone, :href)
    # The bus's words for a part that is well (Anfs.tone knows the kinds')
    OK = %w[ok running up].freeze

    def initialize(collection:, rpc:, plugins: [])
      @collection = collection
      @rpc = rpc
      @plugins = plugins.to_a
    end

    def figures
      Concurrent.map(@collection.tiles) { figures_of(it) }.flatten(1)
    end

    private

    def figures_of(tile)
      return counted(tile) if tile.counts
      return [failed(tile, "no read declared")] unless tile.read

      result = @rpc.cached(tile.read, tile.params)
      return [answer(tile, result)] if tile.status
      return [failure(tile, result)] unless result.ok?

      [figure(tile, result.rows)]
    rescue StandardError => e
      [failed(tile, e.message)]
    end

    def figure(tile, rows)
      return field(tile, rows) if tile.field
      return row(tile, rows) if tile.row

      count(tile, Array(rows).map { hash(it) })
    end

    # What a tile shows, its note and link the tile's unless given
    def say(tile, value, tone, note: tile.note, href: href(tile))
      Figure.new(label: tile.label, value:, note:, tone:, href:)
    end

    def count(tile, rows)
      n = rows.count { matches?(it, tile.where) && (tile.except.empty? || !matches?(it, tile.except)) }
      say(tile, n, count_tone(tile, n), note: tile.of ? ["of #{rows.size}", tile.note].compact.join(" ") : tile.note)
    end

    # Not zero: the tile's tone (warn: something to do), else good; zero: mute, or good when a tone
    # was asked for (nothing to do)
    def count_tone(tile, count)
      return tile.tone || :good if count.positive?

      tile.tone ? :good : :mute
    end

    def field(tile, rows)
      value = hash(rows)[tile.field]
      say(tile, value.nil? ? "–" : value.to_s, :good)
    end

    def row(tile, rows)
      found = Array(rows).map { hash(it) }.find { matches?(it, tile.row) }
      return say(tile, "none", :mute) unless found

      status = found["status"].to_s
      say(tile, status, tone_of(status), note: found["detail"]&.to_s || tile.note)
    end

    # status: true: the read's own answer
    def answer(tile, result) = result.ok? ? say(tile, "OK", :good) : failure(tile, result, not_ok: "Not OK")

    def failure(tile, result, not_ok: "–")
      return say(tile, "Not installed", :mute, note: nil, href: nil) if missing?(result)

      say(tile, not_ok, result.exit_code == 1 ? :warn : :bad, note: why(tile, result))
    end

    # What a failed read says, or (the API's bare "exit 1": a check that failed) the tile's own note
    def why(tile, result)
      error = result.error.to_s
      error.match?(/\Aexit \d+\z/) ? [tile.note, "(#{error})"].compact.join(" ") : error
    end

    def failed(tile, why) = say(tile, "–", :bad, note: why, href: nil)

    # The toolkit API has no such method: its tool is not installed (core's message names it)
    def missing?(result) = result.code == -32_601 || result.error.to_s.match?(/no method|not installed/)

    # What waits on you in the collection's plugins: each counted nav a figure
    def counted(tile)
      @plugins.flat_map do |plugin|
        plugin.navs.select(&:count).filter_map do |nav|
          n = plugin.count(nav)
          next unless n.is_a?(Integer)

          say(tile, n, n.positive? ? :warn : :mute, note: tile.note || plugin.label, href: Anfs.place(nil, nav.path))
            .with(label: nav.label)
        end
      end
    end

    # A status's tone (Anfs.tone: every kind's words), the bus's own words too
    def tone_of(status)
      tone = Anfs.tone(status)
      tone == :mute && OK.include?(status) ? :good : tone
    end

    def matches?(row, want)
      want.all? { |key, values| Array(values).map(&:to_s).include?(row[key.to_s].to_s) }
    end

    def hash(value)
      return value.transform_keys(&:to_s) if value.is_a?(Hash)
      return value.to_h.transform_keys(&:to_s) if value.respond_to?(:to_h)

      {}
    end

    def href(tile)
      return unless tile.href && !tile.href.empty?

      tile.href.start_with?("/") ? Anfs.place(nil, tile.href) : nil
    end
  end
end
