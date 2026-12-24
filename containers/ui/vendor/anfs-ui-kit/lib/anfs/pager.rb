# frozen_string_literal: true

require "pagy"
require "pagy/classes/request"

module Anfs
  # One page of a long list (anfs-i1rk, anfs-gptfs Q18): pagy's maths (Pagy::Offset, pagy 43) over
  # the page its source gives, drawn by Views::Pager with ruby_ui's Pagination. The source is the
  # server's: given the page's offset and limit it answers that page, its rows and the total (an
  # Anfs::SDK::Page: a tool's list with offset: and limit:, core's table.sh paging it), so nothing
  # is sliced here. A list the page has whole anyway (its facets count every row) gives its slice
  # (Pager.of). The page and its size are in the query string, ?page=2&per=100, beside whatever else
  # the page keeps there (a filter, a grouping): every link keeps those. per is 1 to PER_MAX
  # (anything else is the default); page 1 and the default per are left out of a link. A page past
  # the last is an empty page (out_of_range?), never an error: its view says so and links the last.
  #
  #   pager = Anfs::Pager.new(path: "/items", params: request.GET) do |offset, limit|
  #     plugin.read { it.dsm.item.list(repo:, state:, offset:, limit:) }   # an Anfs::SDK::Page
  #   end
  #   pager = Anfs::Pager.of(rows, path: "/admin/packages", params: request.GET)
  #   pager.rows # this page's
  class Pager
    PER = 50
    PER_MAX = 200
    PAGE_KEY = "page"
    PER_KEY = "per"
    # Not a page's own: the page updates' (/updates?show=<page>&...)
    DROPPED = %w[show].freeze

    # A page of a list the caller has whole: its rows and the list's size
    Slice = Data.define(:rows, :total)

    # A list the caller has whole (an Array): pages of it
    def self.of(collection, **)
      list = Array(collection)
      new(**) { |offset, limit| Slice.new(rows: list[offset, limit] || [], total: list.size) }
    end

    attr_reader :rows, :path

    # path: the page's path, for its links; params: the page's query (string keys); per: this list's
    # default size; the block: the source, given (offset, limit), answering the page (rows, total)
    def initialize(path:, params:, per: PER, &source)
      raise ArgumentError, "Anfs::Pager needs its source: a block given (offset, limit)" unless source

      @path = path
      @per = per
      params = params.to_h.transform_keys(&:to_s).except(*DROPPED)
      options = Pagy::OPTIONS.merge(request: { base_url: "", path:, params: }, limit: per, client_limit: PER_MAX,
                                    page_key: PAGE_KEY, limit_key: PER_KEY, querify: method(:tidy))
      options[:request] = Pagy::Request.new(options)
      page = options[:request].resolve_page(PAGE_KEY)
      limit = options[:request].resolve_limit
      result = source.call(limit * (page - 1), limit)
      @pagy = Pagy::Offset.new(**options, page:, limit:, count: result.total.to_i)
      @rows = out_of_range? ? [] : Array(result.rows)
    end

    def page = @pagy.page
    def per = @pagy.limit
    def pages = @pagy.last
    def count = @pagy.count
    def from = @pagy.from
    def to = @pagy.to
    def previous = @pagy.previous
    def next = @pagy.next
    def paged? = pages > 1
    def out_of_range? = page > pages

    # The page numbers to show, with :gap between runs and the current one a String:
    # [1, :gap, 7, "8", 9, :gap, 20] (pagy's series, 7 slots)
    def series = @pagy.data_hash(data_keys: [:series]).fetch(:series)

    # A page's address: this path and query with the page changed (nil: page 1)
    def url(page) = @pagy.page_url(page)

    # This view's query, for a form that must keep it (a filter that sends the page back to 1):
    # per, when it is not the default
    def kept = per == @per ? {} : { PER_KEY => per.to_s }

    private

    # A link's query: the page's own params, then page and per, page 1 and the default per left out
    def tidy(params)
      page = params.delete(PAGE_KEY)
      per = params.delete(PER_KEY)
      params[PAGE_KEY] = page unless page.nil? || page.to_s == "1"
      params[PER_KEY] = per unless per.nil? || per.to_s == @per.to_s
    end
  end
end
