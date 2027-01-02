# frozen_string_literal: true

require "anfs/sdk"

module Anfs
  # The console (bin/console, `anfs ui shell`; banner, rdhmn0j5j2): IRB over what the ui loads (the
  # SDK, the models, the plugins' libraries, its rpc client as the app builds it), so a person opens
  # a space or a store on the command line and reads the models as the ui's pages do.
  #
  #   space                          the default space (the command line's), the SDK's Space
  #   store "anfs/technical"         its store's models: store.items.where(state: "ready"),
  #                                  item.unit, item.blocked_by, store.reports, store.records
  #                                  (a class per schema, every store's: Anfs::Item, Anfs::Report)
  #   reload!                        the registries and the client's cache forgotten
  #
  # The classes (Anfs::Item, ...) are built when a store is loaded: the default space's at start
  # (Session#load_default), another's by store.
  #
  # Read only by default: the client is the read grant's, and a write through it (the models' save,
  # rpc.call of a write) is refused here before it is sent, naming --write; with --write the
  # person's grant, as the ui's own pages have, and a write goes through its tool (wim, dsm: a
  # commit to the real store).
  module Console
    HINT = "start the console with --write (anfs ui shell --write)"

    class << self
      # Whether the console writes (bin/console's --write): the client RPC.client gives from now on
      attr_accessor :write

      # The SDK's client the console reads through: the read grant (write: the write grant), the
      # way RPC.client picks for the app (ANFS_RPC_URL; this machine's socket when anfsd serves the
      # API; else a pipe to the installed anfs), its transport inside a Guard. transport: the one
      # to guard in place of that pick (a test's fake)
      def client(env = ENV, write: self.write, transport: nil)
        grant = write ? "write" : "read"
        inner = transport || pick(env, grant).transport
        SDK::Client.new(transport: Guard.new(inner, write:), grant:, env:, timeout: RPC::TIMEOUT)
      end

      # Every Anfs::RPC built from now on (the app's, its plugins') reads through Console.client
      def install!(write:)
        self.write = write
        RPC.singleton_class.prepend(Chosen) unless RPC.singleton_class < Chosen
      end

      private

      def pick(env, grant)
        return SDK::Client.new(env:) unless env["ANFS_RPC_URL"].to_s.empty?
        return SDK::Client.new(socket: true, grant:, env:) if RPC.resident?(env)

        SDK::Client.new(exec: true, grant:, env:)
      end
    end

    # RPC.client, the console's
    module Chosen
      def client(env = ENV) = Console.client(env)
    end

    # A transport over another (the SDK's interface: request, url, close) that answers a write
    # (a method of the write grant, SDK.grant_of: a read made one by its x-anfs-write-if param too)
    # with the toolkit API's Refused, never sending it, unless write: true; a Refused the API
    # answered (a method the SDK does not know) gains the hint
    class Guard
      def initialize(inner, write:)
        @inner = inner
        @write = write
      end

      def request(request, timeout:, &)
        method = request[:method]
        params = request[:params] || {}
        if refuse?(method, params)
          return refused(request[:id], "#{method} is a write: the console is read only; #{HINT}")
        end

        response = @inner.request(request, timeout:, &)
        return response if @write || response.dig("error", "code") != REFUSED

        error = response["error"]
        response.merge("error" => error.merge("message" => "#{error["message"]} (#{HINT})"))
      end

      def url = @inner.url
      def close = @inner.close

      # The anfs the inner transport says it is (a fake's), for the client's version check; nil: it asks
      def version = (@inner.version if @inner.respond_to?(:version))

      private

      def refuse?(method, params) = !@write && SDK.grant_of(method, params) == "write"

      def refused(id, message)
        { "jsonrpc" => "2.0", "id" => id, "error" => { "code" => REFUSED, "message" => message } }
      end
    end

    # The helpers IRB's main object gets (bin/console), over one rpc (the app's) and the space the
    # command line named
    class Session
      attr_reader :rpc, :default

      def initialize(rpc:, default: nil, write: false)
        @rpc = rpc
        @default = default
        @write = write
        @registries = {}
        Model.client = rpc.models
      end

      def write? = @write

      # A space (the SDK's Anfs::Space: wsm.space.show), the default one without a name
      def space(name = nil) = ::Anfs::Space.find(name || default!)

      # A store's models (the store a space reads, or a store's id or label), built once from its
      # schemas (a class per schema, shared by every store: Anfs::Item, Anfs::Report): its Store,
      # each class a method (store.items, store.units, store.reports, store.records, store.documents)
      def store(name = nil) = registry(name).store_class.current

      # The default space's store loaded (bin/console, at start): its classes defined
      # (Anfs::Item, Anfs::Report ...: a class exists once a store whose schemas build it is
      # loaded), its registry; nil with no default. A store that cannot be read is said (a
      # warning), the console starts without it
      def load_default
        return unless default

        registry
      rescue SDK::Error, Model::Error => e
        warn "console: #{default}'s store not loaded (#{e.message.lines.first&.strip}): store \"<name>\" loads one"
        nil
      end

      # The registry itself (Anfs::Model::Registry: model(:item), schema, stores)
      def registry(name = nil)
        name ||= default!
        registry = (@registries[name] ||= Model.load(store: name, client: rpc.models))
        registry.reset!
        registry
      end

      # Every registry and every read the client kept, forgotten: the next store reads its schemas'
      # list again (a schema changed since is built again)
      def reload!
        @registries.clear
        rpc.changed!
        "reloaded"
      end

      def help
        <<~HELP
          anfs ui shell: the ui's models over the toolkit API (#{write? ? "writes allowed" : "read only: --write to change"})
            space [name]      the space (default #{default || "none: give one"}), the SDK's Anfs::Space
            store [name]      its store's models: store.items, store.units, store.reports, store.records
            registry [name]   the store's registry: model(:item), model("anfs/report"), values, stores
            rpc               the ui's client: rpc.read { it.wim.item.list(store: "anfs") }
            app               the ui (App): app.opts[:plugins], the plugins' modules loaded
            reload!           forget the registries and the client's cache
          The classes (Anfs::Item, Anfs::Report, ...) exist once a store is loaded: the default
          space's at start (#{default || "none given"}), another's by store <name>.
          Examples:
            store.items.where(state: "ready").map(&:title)
            store.items.find("anfs-0ha10").blocked_by.to_a
            store.records.find("anfs-0ha10").recordable      # its Anfs::Item (a record is its item or document)
            Anfs::Report.in(store).first&.document          # one class per schema, every store's
            space.children.map(&:space)
        HELP
      end

      private

      def default!
        default or raise ArgumentError,
                         "no space: give one (space \"anfs/technical\"), or start with anfs ui shell <space>"
      end
    end

    # IRB's main object's methods: the session's, printed help
    module Helpers
      class << self
        attr_accessor :session
      end

      def space(name = nil) = Helpers.session.space(name)
      def store(name = nil) = Helpers.session.store(name)
      def registry(name = nil) = Helpers.session.registry(name)
      def rpc = Helpers.session.rpc
      def app = ::App
      def reload! = Helpers.session.reload!

      def help
        puts Helpers.session.help
        nil
      end
    end
  end
end
