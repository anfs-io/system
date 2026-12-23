# frozen_string_literal: true

require "pagy"

module Anfs
  # One page of a long list (anfs-i1rk): pagy's maths (Pagy::Offset, pagy 43, through its Rack-free
  # Pagy::Method with the request as a Hash), drawn by Views::Pager with ruby_ui's Pagination. The
  # page and its size are in the query string, ?page=2&per=100, beside whatever else the page keeps
  # there (a filter, a grouping): every link keeps those. per is 1 to PER_MAX (anything else is the
  # default); page 1 and the default per are left out of a link. A page past the last is an empty
  # page (out_of_range?), never an error: its view says so and links the last.
  #
  #   pager = Anfs::Pager.new(rows, path: "/admin/packages", params: request.GET)
  #   pager.rows # this page's
  class Pager
    PER = 50
    PER_MAX = 200
    PAGE_KEY = "page"
    PER_KEY = "per"
    # Not a page's own: the page updates' (/updates?show=<page>&...)
    DROPPED = %w[show].freeze

    # pagy's #pagy is a protected method of Pagy::Method, for a controller or a view: called here on
    # this module, which extends it
    module Paginate
      extend Pagy::Method

      def self.call(collection, **) = pagy(:offset, collection, **)
    end

    attr_reader :rows, :path

    # collection: an Array (pagy slices it); path: the page's path, for its links; params: the page's
    # query (string keys); per: this list's default size.
    def initialize(collection, path:, params:, per: PER)
      @path = path
      @per = per
      params = params.to_h.transform_keys(&:to_s).except(*DROPPED)
      options = { request: { base_url: "", path:, params: }, limit: per, client_limit: PER_MAX,
                  page_key: PAGE_KEY, limit_key: PER_KEY, querify: method(:tidy) }
      @pagy, @rows = Paginate.call(collection, **options)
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
