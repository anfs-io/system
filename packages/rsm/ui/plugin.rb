# frozen_string_literal: true

# rsm's pages in anfs-ui (scholar, anfs-9w5zq: a report is a record of the store, Quire's document
# of kind report, reports/<id>-<slug>.md): a space's reports and each one whole. Read only, through
# the toolkit API: the models' Report (anfs-model, built from the document type's kind report: rsm's view's
# rows, dsm.record.list {view: rsm}, which are rsm report list's; its front matter; its items, an
# association), dsm.record.show (its text, as the store keeps it) and dsm.store.show --space (the
# store the page's space reads, the SDK's Store). It writes nothing: rsm writes a report once,
# from its definition (rsm run).
#
# A space's resource (anfs-r569a): /<org>/<space path>/reports and /reports/<id>, the kind rsm
# declares in the kinds register (package.yml meta: kinds); Admin's has no store, so none. An
# item's page lists the reports that name it (wim's plugin, the models' item.reports).
require_relative "lib/rsm_ui"

Anfs::Plugin.define("reports", label: "Reports") do
  # The rail: Reports in Work, beside Items and Documents (a space's records)
  nav "Reports", "/reports", section: :work,
                             icon: ["M3 3v16a2 2 0 0 0 2 2h16", "M18 17V9", "M13 17V5", "M8 17v-3"]

  path(:reports) { |**query| RsmUi.at_place(self, "/reports", query) }
  path(:report) { |id, **query| RsmUi.at_place(self, "/reports/#{id}", query) }

  routes do |r|
    found = RsmUi.store(plugin, self)
    store = found&.id
    space = RsmUi.space(self)

    # The store's reports, newest first; ?report=<id> the one the page opens in its peek (an id by
    # the store's grammar: its Store's ref?)
    r.is do
      result = RsmUi::Models.list(self, store) if store
      filters = RsmUi::Filters.parse(r.query_string, result&.ok? ? result.rows : [])
      peek = r.params["report"].to_s
      peek = nil unless found&.ref?(peek)
      plugin_page("Reports", Views::Reports::List.new(result:, filters:, params: r.GET, space:, store:, peek:))
    end

    # One report: its row, front matter and items, and its text, at once; in the peek's frame its
    # body alone. A segment is a report's id when the store's grammar says so, else no page
    r.get String do |id|
      next unless found.nil? || found.ref?(id)

      result, text = (if store
                        RsmUi.concurrently(-> { RsmUi::Models.find(self, store, id) },
                                           -> { plugin.read { it.dsm.record.show(ref: id, store:) } })
                      end)
      response.status = 404 if result&.ok? && result.rows.nil?
      view = Views::Reports::Show.new(id:, result:, text:, space:,
                                      peek: env["HTTP_TURBO_FRAME"] == Views::Peek::FRAME)
      next Views::Reports::Peeked.new(view) if view.peek?

      plugin_page(id, view)
    end
  end

  # Inside an organisation (anfs/ui's organization_pages): /<org>/reports and each of its spaces'
  # (/<org>/<space path>/reports), the kind rsm declares in the kinds register, so no space can be
  # named as one
  organization_pages "reports" if respond_to?(:organization_pages)
end
