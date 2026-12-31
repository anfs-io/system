# frozen_string_literal: true

require_relative "help"
require_relative "reserved_names"

module Anfs
  # The organisations declared on this machine (anfs organization list, through the toolkit API),
  # in priority order: the ui's first level (anfs-ky0g6). Every one is a namespace, so its pages
  # are at /<org>/...: its Home, its spaces, items, events and catalog. The switcher lists them
  # all (ui: is ignored for now); a cookie remembers the last one, for /.
  #
  #   orgs = Anfs::Organizations.new(rpc:)
  #   orgs.all              # [Organization], the ones the ui can show
  #   orgs["lgat"]          # one, or nil
  #   orgs.refused          # [[name, why]]: declared, but its name is one of the ui's words (the
  #                         # kernel's reserved-names, which `anfs organization create` refuses too)
  #   Anfs::Organizations.owns?("lgat", "lgat/next")   # true: an address in its namespace
  #
  # Read again after TTL seconds, served meanwhile (Anfs::ReadCache: stale while revalidate, as
  # Catalog's): every page asks for it, and a read in the request was a page's 0.3-1.4 s under load
  # (harvest, anfs-qypns). A failed read keeps the last good list, and says why (error).
  class Organizations
    # The cookie that remembers the last organisation, for /
    COOKIE = "anfs_ui.org"
    TTL = 15

    # name: its name, the namespace of its addresses; priority: lower wins (nil: after the
    # numbered); origin: its GitHub owner; sources: its sources' labels (anfs, kernel)
    Organization = Data.define(:name, :priority, :origin, :sources) do
      def initialize(name:, priority: nil, origin: nil, sources: []) = super

      # Its pages: /<org> and under it
      def path(*rest) = ["/#{name}", *rest].join("/")

      # Whether an address (lgat/next, lgat/postgres) is in its namespace
      def owns?(id) = Organizations.owns?(name, id)
    end

    # An address's organisation: its first segment (an address is <org>/<name>, a space's id a
    # path under its organisation, the root space the organisation alone)
    def self.owner(id) = id.to_s.split("/", 2).first.to_s

    def self.owns?(name, id) = !name.to_s.empty? && owner(id) == name.to_s

    # The organisation named, when app (a view's context[:app]) has it, else nil: a link to its
    # pages (/<org>/spaces) where it has some, a filter where not (anfs-ucuop)
    def self.known(app, name)
      orgs = app.organizations if app.respond_to?(:organizations)
      orgs && !name.to_s.empty? ? orgs[name] : nil
    end

    attr_reader :error

    # reserved: the words no organisation's pages can start with
    def initialize(rpc: RPC.new, clock: Clock::REAL, reserved: ReservedNames.all)
      @rpc = rpc
      @cache = ReadCache.new(clock:)
      @reserved = reserved
      @mutex = Mutex.new
      @rows = nil
      @error = nil
    end

    # The ones the ui can show, in priority order
    def all = declared.reject { why_refused(it.name) }

    def [](name) = all.find { it.name == name.to_s }

    def empty? = all.empty?

    # [[name, why]] for each declared one whose name the ui cannot put at the top of a URL
    def refused = declared.filter_map { |org| (why = why_refused(org.name)) && [org.name, why] }

    # The one the cookie names, if declared, else the first; nil when there is none
    def remembered(cookie) = self[cookie] || all.first

    # Forget the list: read it again on the next use (an organisation was added)
    def changed! = @cache.clear

    private

    def why_refused(name)
      "#{name} is one of the ui's own words (#{@reserved.join(", ")})" if @reserved.include?(name)
    end

    def declared = @cache.cached([:organizations], TTL) { read }

    # The list read, else the last good one (none); error says why
    def read
      result = @rpc.list { it.anfs.organization.list }
      @mutex.synchronize { remember(result) }
    end

    def remember(result)
      if result.ok?
        @error = nil
        @rows = Array(result.rows).filter_map { of(it) }
      else
        @error = result.error
      end
      @rows || []
    end

    def of(row)
      name = row.organization.to_s
      return if name.empty?

      Organization.new(name:, priority: row.priority, origin: row.origin, sources: Array(row.sources))
    end
  end
end
