# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the toolkit: stacks of packages, containers, VMs, skills and spaces
      #
      # The tool anfs. anfs: 5 methods, the groups version, call, organization, catalog, kind, path,
      # feed, source, file, report, url, shell, service, notification, subscription, secret, updates,
      # event, config, git, installation, bus, callback, tool, ui.
      class Anfs < ::Anfs::SDK::Tool
        # The anfs version commands
        def version
          @version ||= Version.new(@client)
        end

        # The anfs call commands
        def call
          @call ||= Call.new(@client)
        end

        # The anfs organization commands
        def organization
          @organization ||= Organization.new(@client)
        end

        # The anfs catalog commands
        def catalog
          @catalog ||= Catalog.new(@client)
        end

        # The anfs kind commands
        def kind
          @kind ||= Kind.new(@client)
        end

        # The anfs path commands
        def path
          @path ||= Path.new(@client)
        end

        # The anfs feed commands
        def feed
          @feed ||= Feed.new(@client)
        end

        # The anfs source commands
        def source
          @source ||= Source.new(@client)
        end

        # The anfs file commands
        def file
          @file ||= File.new(@client)
        end

        # The anfs report commands
        def report
          @report ||= Report.new(@client)
        end

        # The anfs url commands
        def url
          @url ||= Url.new(@client)
        end

        # The anfs shell commands
        def shell
          @shell ||= Shell.new(@client)
        end

        # The anfs service commands
        def service
          @service ||= Service.new(@client)
        end

        # The anfs notification commands
        def notification
          @notification ||= Notification.new(@client)
        end

        # The anfs subscription commands
        def subscription
          @subscription ||= Subscription.new(@client)
        end

        # The anfs secret commands
        def secret
          @secret ||= Secret.new(@client)
        end

        # The anfs updates commands
        def updates
          @updates ||= Updates.new(@client)
        end

        # The anfs event commands
        def event
          @event ||= Event.new(@client)
        end

        # The anfs config commands
        def config
          @config ||= Config.new(@client)
        end

        # The anfs git commands
        def git
          @git ||= Git.new(@client)
        end

        # The anfs installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # The anfs bus commands
        def bus
          @bus ||= Bus.new(@client)
        end

        # The anfs callback commands
        def callback
          @callback ||= Callback.new(@client)
        end

        # The anfs tool commands
        def tool
          @tool ||= Tool.new(@client)
        end

        # The anfs ui commands
        def ui
          @ui ||= Ui.new(@client)
        end

        # The result of anfs.setup: a row with the fields detail (String, nil), package (String, nil), status
        # (String, nil), step (String, nil).
        SetupResult = ::Anfs::SDK::Result.define(
          detail: nil,
          package: nil,
          status: nil,
          step: nil
        )

        # The result of anfs.validate: a row with the fields detail (String, nil), field (String, nil), file
        # (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String, nil),
        # thing (String, nil), tool (String, nil).
        ValidateResult = ::Anfs::SDK::Result.define(
          detail: nil,
          field: nil,
          file: nil,
          fix: nil,
          line: nil,
          rule: nil,
          status: nil,
          thing: nil,
          tool: nil
        )

        # Move this host's data to where the paths register puts it
        #
        # Moves what is on this host to where the paths register (anfs path list)
        # puts it, and everything that names the old places: what an organisation
        # runs here (its spaces, jobs, machines and containers) to
        # organizations/<org>/, built images to the cache, tools/ a tool's own
        # files only (anfs-384f5). Each installed package's step moves its own
        # data and rewrites its records (package.yml meta: migrate), in order;
        # then the links, the git worktrees, anfs's settings and records and the
        # services' units naming an old place are made to name the new. Refused,
        # nothing moved, while a service, machine or container runs: each is said
        # with the command that stops it. Ends with anfs installation validate (its
        # layout rows: nothing left at an old place). Run again, it
        # finds nothing to move. -n prints every move
        #
        # Method anfs.migrate (anfs migrate). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print the plan: every move and every rewrite; change nothing
        # @param yes [Boolean] Do not ask
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def migrate(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          _call("anfs.migrate", params, &)
        end

        # Make the installed anfs yours: the install, then your steps
        #
        # Make the installed anfs yours (install.sh runs it after brew install
        # anfs-io/tap/anfs-agents; again is safe), then ask your steps. The install:
        # GitHub's host keys, the source core (cloned at the tag of this anfs's
        # release, so the packages and anfs are in step; a pre-release follows
        # main), core's base packages (anfs/ppm, anfs/core, anfs/linger,
        # anfs/updater, anfs/updates: every door's), your repo (--repo URL), the
        # other sources, then the toolkit (stm install system) and what --install
        # names. --dev makes this a developer's machine: ~/.local/bin/
        # {anfs,ppm,stm} and ANFS_LIB are the core checkout's distro/, so a pull
        # of core is live (install.sh --dev runs it from the kernel's clone at
        # main). --door takes one door's layer (a checkout has every one's).
        # Writes nothing into your shell's config (install.sh puts anfs's line
        # in your rc after it).
        #
        # Your steps, at a terminal or with -y (without either, the install only):
        # those of the profile onboard-full's packages (your name, an ssh key,
        # GitHub, your repo, a password manager) unless --profile names another
        # (ask: pick one), and of what is installed. Each looks at the machine
        # first, so a rerun does only what is missing. --steps, a step named,
        # --check, --collect, --answers or -n: the steps only, no install.
        # --collect asks the questions and writes the answers, acting on nothing;
        # --answers FILE applies them (-y: unattended; -n: says what it would do).
        #
        # Method anfs.setup (anfs setup). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param sources [String, Numeric] Link each source DIR has (DIR/<org>/anfs, DIR/<org>/<name>) instead
        #   of cloning it; never pulled (DIR)
        # @param repo [String, Numeric] Your own repo: a git URL or a path (the install registers it, highest
        #   priority), or local, new, skip (the repo step) (REPO)
        # @param as [String, Numeric] --repo's organisation name (default: its GitHub owner, or its
        #   directory's name); the name its organization.yml declares (NAME)
        # @param install [String, Numeric, Array<String, Numeric>] Packages to install too, of what the
        #   sources offer (a,b or repeated; all; ask: pick them) (PACKAGE; repeatable)
        # @param base [Boolean] Only core and its base packages: no other source, no toolkit, no steps
        # @param dev [Boolean] Run core's checkout: its distro/ commands and library (ANFS_LIB)
        # @param door [String, Numeric] Only that door's layer: agents, fleet, or core (none); default: every
        #   layer installed (a checkout: all) (NAME)
        # @param steps [Boolean] Only the steps: the install is done
        # @param check [Boolean] Only report each step's state (exit 1: one is to do)
        # @param dry_run [Boolean] Say what applying the steps would do; do nothing
        # @param yes [Boolean] Take every proposal and default without asking
        # @param collect [Boolean] Ask the steps' questions, write the answers
        # @param output [String, Numeric] Where --collect writes (~/.config/anfs/answers.yml) (FILE)
        # @param fresh [Boolean] With --collect: ask every step, as if new
        # @param answers [String, Numeric] Answers to apply (the line's options win) (FILE)
        # @param step [String, Array<String>] Only the rows whose step matches: globs (--step=GLOBS)
        # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
        #   result is then {rows, total, offset, next_cursor}
        # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
        # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
        #   not with after)
        # @param step_arg [String, Numeric, Array<String, Numeric>] (the argument [step...]; step)
        # @return [Array<SetupResult>, Anfs::SDK::Page] a row each: the fields are SetupResult's; given limit,
        # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def setup(
          sources: nil,
          repo: nil,
          as: nil,
          install: nil,
          base: nil,
          dev: nil,
          door: nil,
          steps: nil,
          check: nil,
          dry_run: nil,
          yes: nil,
          collect: nil,
          output: nil,
          fresh: nil,
          answers: nil,
          step: nil,
          package: nil,
          status: nil,
          detail: nil,
          sort: nil,
          columns: nil,
          limit: nil,
          after: nil,
          offset: nil,
          step_arg: nil,
          &
        )
          params = {
            "sources" => sources,
            "repo" => repo,
            "as" => as,
            "install" => install && Array(install),
            "base" => base,
            "dev" => dev,
            "door" => door,
            "steps" => steps,
            "check" => check,
            "dry_run" => dry_run,
            "yes" => yes,
            "collect" => collect,
            "output" => output,
            "fresh" => fresh,
            "answers" => answers,
            "step" => step,
            "package" => package,
            "status" => status,
            "detail" => detail,
            "sort" => sort,
            "columns" => columns,
            "limit" => limit,
            "after" => after,
            "offset" => offset,
            "step_arg" => step_arg
          }
          _call("anfs.setup", params, &)
        end

        # Print the log every tool writes; of one tool when named
        #
        # Method anfs.logs (anfs logs). Grant: read, write with follow.
        # Experimental: it may change or go in any release.
        #
        # @param follow [Boolean] Keep printing as it grows
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param tool [String, Numeric] (the argument [tool]; tool)
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def logs(
          follow: nil,
          yes: nil,
          tool: nil,
          &
        )
          params = {
            "follow" => follow,
            "yes" => yes,
            "tool" => tool
          }
          _call("anfs.logs", params, &)
        end

        # Upgrade this host: anfs, its sources and packages
        #
        # What is ready to upgrade on this host and what each brings: anfs itself
        # (Homebrew's tap, or a checkout's upstream; the release's notes), the
        # sources behind their upstream, the packages and software ppm upgrade
        # would bring. -n is what is ready as of the last check, a row each, and
        # the steps an upgrade runs; --fetch checks first. Without -n it checks,
        # shows the same rows, asks, then upgrades: the before hooks, then the
        # updater (anfs/updater), with every service down, runs brew where anfs is
        # Homebrew's, anfs source pull, ppm upgrade and a health check (on a
        # failure the way back), the services up again, the after hooks.
        # --tonight schedules it once, in the window (the timer, anfs/updates,
        # runs it). The host's settings: anfs updates show
        #
        # Method anfs.upgrade (anfs upgrade). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param fetch [Boolean] Check first (brew update, git fetch), then the rows
        # @param tonight [Boolean] Upgrade once, in tonight's window (the timer runs it)
        # @param cancel [Boolean] Drop the upgrade scheduled for the window
        # @param dry_run [Boolean] What is ready as of the last check, and the steps; change nothing
        # @param yes [Boolean] Do not ask
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def upgrade(
          fetch: nil,
          tonight: nil,
          cancel: nil,
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "fetch" => fetch,
            "tonight" => tonight,
            "cancel" => cancel,
            "dry_run" => dry_run,
            "yes" => yes
          }
          _call("anfs.upgrade", params, &)
        end

        # The machine: every installed tool's settings and what it put here
        #
        # The machine as a whole: anfs's own settings and its sources' git hooks
        # path (installation validate), then every installed tool's config
        # validate and installation validate (through their commands, run side by
        # side, never their files), in one list with each row's tool (TOOL in
        # --columns, tool in --json). A tool not on core's validate family is a
        # skip row.
        #
        # Method anfs.validate (anfs validate). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every row, the ok ones too
        # @param strict [Boolean] A warning fails too (exit 1)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
        # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
        # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
        # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
        # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
        # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
        # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
        #   result is then {rows, total, offset, next_cursor}
        # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
        # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
        #   not with after)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
        # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def validate(
          all: nil,
          strict: nil,
          yes: nil,
          thing: nil,
          rule: nil,
          status: nil,
          detail: nil,
          file: nil,
          line: nil,
          field: nil,
          fix: nil,
          tool: nil,
          sort: nil,
          columns: nil,
          limit: nil,
          after: nil,
          offset: nil,
          pattern: nil,
          &
        )
          params = {
            "all" => all,
            "strict" => strict,
            "yes" => yes,
            "thing" => thing,
            "rule" => rule,
            "status" => status,
            "detail" => detail,
            "file" => file,
            "line" => line,
            "field" => field,
            "fix" => fix,
            "tool" => tool,
            "sort" => sort,
            "columns" => columns,
            "limit" => limit,
            "after" => after,
            "offset" => offset,
            "pattern" => pattern
          }
          _call("anfs.validate", params, &)
        end

        # anfs version: 1 method
        class Version < ::Anfs::SDK::Tool
          # The result of anfs.version.show: the object with the fields anfs (String), release (String, nil),
          # tools (Hash), version (String).
          ShowResult = ::Anfs::SDK::Result.define(
            anfs: nil,
            release: nil,
            tools: nil,
            version: nil
          )

          # The API's version (an SDK's check), anfs's, the release's and each installed tool's
          #
          # Method anfs.version.show. Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          def show
            _call("anfs.version.show", {})
          end
        end

        # anfs call: 2 methods
        class Call < ::Anfs::SDK::Tool
          # The result of anfs.call.create: the object with the fields name (String).
          CreateResult = ::Anfs::SDK::Result.define(
            name: nil
          )

          # The result of anfs.call.show: the object with the fields command (Array<String>), ended (Integer),
          # error (String), exit (Integer), name (String), status (Object).
          ShowResult = ::Anfs::SDK::Result.define(
            command: :array,
            ended: nil,
            error: nil,
            exit: nil,
            name: nil,
            status: nil
          )

          # Start calls that outlive the request, in order, each only when the one before exited 0
          #
          # Method anfs.call.create. Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param calls [Array<Hash>] Each a {method, params} (required)
          # @param name [String] Lowercase letters, digits and -: anfs.call.show asks by it
          # @param yes [Boolean] Do not ask: -y on every run
          # @return [CreateResult] a frozen Data: the fields are CreateResult's
          def create(
            calls:,
            name: nil,
            yes: nil
          )
            params = {
              "calls" => calls,
              "name" => name,
              "yes" => yes
            }
            _call("anfs.call.create", params)
          end

          # How a detached call went: running, ok or failed
          #
          # Method anfs.call.show. Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param name [String] (required)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          def show(
            name:
          )
            params = {
              "name" => name
            }
            _call("anfs.call.show", params)
          end
        end

        # anfs organization: 7 methods
        class Organization < ::Anfs::SDK::Tool
          # The result of anfs.organization.list: a row with the fields layer (String, nil), organization
          # (String, nil), origin (String, nil), priority (Numeric, nil), resolve (String, nil), sources
          # (Array<String>), ui (Boolean, nil).
          ListResult = ::Anfs::SDK::Result.define(
            layer: nil,
            organization: nil,
            origin: nil,
            priority: nil,
            resolve: nil,
            sources: :array,
            ui: nil
          )

          # The organisations in priority order
          #
          # The organisations in priority order, the layers merged (the tool's own
          # list, this machine's machine.yml): each by its name, the
          # namespace of an address (anfs/pcm), with its origin (its GitHub owner),
          # how a bare name reaches it (RESOLVE: auto, or explicit, the default),
          # its priority (lower wins; none: after every numbered one, the tool's
          # own last), its layer, whether the ui shows it, and its sources
          #
          # Method anfs.organization.list (anfs organization list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param organization [String, Array<String>] Only the rows whose organization matches: globs
          #   (--organization=GLOBS)
          # @param origin [String, Array<String>] Only the rows whose origin matches: globs (--origin=GLOBS)
          # @param resolve [String, Array<String>] Only the rows whose resolve matches: globs (--resolve=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
          # @param ui [String, Array<String>] Only the rows whose ui matches: globs (--ui=GLOBS)
          # @param sources [String, Array<String>] Only the rows whose sources matches: globs (--sources=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            organization: nil,
            origin: nil,
            resolve: nil,
            priority: nil,
            layer: nil,
            ui: nil,
            sources: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "organization" => organization,
              "origin" => origin,
              "resolve" => resolve,
              "priority" => priority,
              "layer" => layer,
              "ui" => ui,
              "sources" => sources,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.organization.list", params, &)
          end

          # The merged view of the organisations, each value's layer named
          #
          # The organisations as one machine.yml would hold them, the layers
          # merged: each value with a comment naming the layer it comes from
          # (default: the tool's own list; org: the organisation's organization.yml;
          # machine: this machine's list; implied: none states it). An organisation
          # whose label is not the name it declares for itself is marked refused.
          # --json has the same values and no comments
          #
          # Method anfs.organization.show (anfs organization show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param organization [String, Numeric] (the argument [organization]; organization)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            organization: nil,
            &
          )
            params = {
              "yes" => yes,
              "organization" => organization
            }
            _call("anfs.organization.show", params, &)
          end

          # Print what an organisation runs here: its directory
          #
          # The organisation's directory (anfs path show organization <org>: its
          # spaces, jobs, machines and containers, a directory per kind). None: the
          # organisations' root. Not there yet: exit 69
          #
          # Method anfs.organization.path (anfs organization path). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param organization [String, Numeric] (the argument [organization]; organization)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            organization: nil,
            &
          )
            params = {
              "yes" => yes,
              "organization" => organization
            }
            _call("anfs.organization.path", params, &)
          end

          # Go to an organisation's directory; none: the organisations' root
          #
          # Method anfs.organization.cd (anfs organization cd). Grant: terminal (it needs a person at a
          # terminal: raises NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param organization [String, Numeric] (the argument [organization]; organization)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            organization: nil,
            &
          )
            params = {
              "yes" => yes,
              "organization" => organization
            }
            _call("anfs.organization.cd", params, &)
          end

          # Add an organisation to this machine's list
          #
          # <name> is the organisation's own name (name: in its organization.yml,
          # else its GitHub owner): the namespace its addresses are written in
          # everywhere, never a local label. [origin] is its GitHub owner when that
          # is not <name>. Its default source, github.com/<origin>/.anfs, is cloned
          # at sources/<name>/anfs, its organization.yml linked as
          # ~/.config/anfs/organizations/<name>.yml and the sources it declares
          # cloned; one that calls itself otherwise (name: in its organization.yml)
          # is refused and taken off again. resolve is explicit unless --resolve
          # auto says otherwise: only full names (<name>/<resource>) reach it. -n
          # prints the plan and changes nothing.
          #
          # Method anfs.organization.create (anfs organization create; aliases: new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the list's entry, what is cloned and linked; change nothing
          # @param resolve [String, Numeric] auto (a bare name may reach it) or explicit (the default) (MODE)
          # @param priority [String, Numeric] Its priority, a plain number (1 wins over 2) (N)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] (required; the argument name; name)
          # @param origin [String, Numeric] (the argument [origin])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            name:,
            dry_run: nil,
            resolve: nil,
            priority: nil,
            yes: nil,
            origin: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "resolve" => resolve,
              "priority" => priority,
              "yes" => yes,
              "name" => name,
              "origin" => origin
            }
            _call("anfs.organization.create", params, &)
          end

          # Take an organisation (or this machine's override of one) off the list
          #
          # Its entry goes from this machine's list, and the link of its
          # organization.yml; its checkouts under sources/<name>/ are left as they
          # are. The tool's own organisation stays: only this machine's override of
          # it goes. -n prints the plan and changes nothing; without -y the plan
          # comes before the question
          #
          # Method anfs.organization.remove (anfs organization remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the list's lines and the link that go, what is kept; change
          #   nothing
          # @param yes [Boolean] Do not ask before taking it off
          # @param organization [String, Numeric] (required; the argument organization; organization)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            organization:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "organization" => organization
            }
            _call("anfs.organization.remove", params, &)
          end

          # Set an organisation's origin, resolve, priority or ui
          #
          # Each <field>=<value>: origin, its GitHub owner; resolve, auto or
          # explicit; priority, a plain number (lower wins); ui, true or false.
          # Written in this machine's list (an override entry for the tool's own
          # organisation). An empty value (priority=) takes the field off. -n
          # prints the plan and changes nothing
          #
          # Method anfs.organization.update (anfs organization update; aliases: set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the list's lines that change; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param organization [String, Numeric] (required; the argument organization; organization)
          # @param field [String, Numeric, Array<String, Numeric>] origin=, resolve=, priority= or ui=
          #   (required; the argument field...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            organization:,
            field:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "organization" => organization,
              "field" => field
            }
            _call("anfs.organization.update", params, &)
          end
        end

        # anfs catalog: 2 methods
        class Catalog < ::Anfs::SDK::Tool
          # The result of anfs.catalog.list: a row with the fields categories (Array<String>), description
          # (String, nil), error (String, nil), id (String, nil), implementations (Hash, nil), kind (String,
          # nil), name (String, nil), organization (String, nil), path (String, nil), provider (String, nil),
          # source (String, nil), spec (Hash, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            categories: :array,
            description: nil,
            error: nil,
            id: nil,
            implementations: nil,
            kind: nil,
            name: nil,
            organization: nil,
            path: nil,
            provider: nil,
            source: nil,
            spec: nil,
            status: nil
          )

          # The result of anfs.catalog.show: the object with the fields description (String, nil), error
          # (String, nil), implementations (String, nil), kind (String, nil), path (String, nil), resource
          # (String, nil), source (String, nil), spec (String, nil), status (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            description: nil,
            error: nil,
            implementations: nil,
            kind: nil,
            path: nil,
            resource: nil,
            source: nil,
            spec: nil,
            status: nil
          )

          # Every resource of every kind, or of the kinds named
          #
          # Every resource of each kind named (none: every resource kind of the
          # kinds register, anfs kind list) in each organisation's sources, in
          # priority order (--organization=<org>: one's only): its kind, its id
          # <org>/<name>, its status (refused: two of its organisation's sources
          # define the name, or its manifest cannot be read), the source it comes
          # from and what it says of itself. --json has its manifest as JSON (spec),
          # its directory, why it is refused, and its implementations (each folder
          # of it that holds files, with them). What the sources hold: installed,
          # running or deployed is the kind's tool's list (ppm list, pcm list)
          #
          # Method anfs.catalog.list (anfs catalog list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param organization [String, Array<String>] Only the rows whose organization matches: globs
          #   (--organization=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param categories [String, Array<String>] Only the rows whose categories matches: globs
          #   (--categories=GLOBS)
          # @param provider [String, Array<String>] Only the rows whose provider matches: globs
          #   (--provider=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param error [String, Array<String>] Only the rows whose error matches: globs (--error=GLOBS)
          # @param spec [String, Array<String>] Only the rows whose spec matches: globs (--spec=GLOBS)
          # @param implementations [String, Array<String>] Only the rows whose implementations matches: globs
          #   (--implementations=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param kind_arg [String, Numeric, Array<String, Numeric>] Resource kinds (anfs kind list); none:
          #   every one (the argument [kind...]; kind)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            kind: nil,
            id: nil,
            status: nil,
            source: nil,
            description: nil,
            organization: nil,
            name: nil,
            categories: nil,
            provider: nil,
            path: nil,
            error: nil,
            spec: nil,
            implementations: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            kind_arg: nil,
            &
          )
            params = {
              "yes" => yes,
              "kind" => kind,
              "id" => id,
              "status" => status,
              "source" => source,
              "description" => description,
              "organization" => organization,
              "name" => name,
              "categories" => categories,
              "provider" => provider,
              "path" => path,
              "error" => error,
              "spec" => spec,
              "implementations" => implementations,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "kind_arg" => kind_arg
            }
            _call("anfs.catalog.list", params, &)
          end

          # One resource of the catalog: its kind, source, path and what it says
          #
          # One resource of <kind> (anfs kind list), by its id <org>/<name> or a
          # bare name (the highest organisation's that defines it): its id, kind,
          # status (refused: two of its organisation's sources define it), the
          # source it comes from, its directory and what it says of itself. --json
          # has its manifest as JSON (spec) and its implementations too
          #
          # Method anfs.catalog.show (anfs catalog show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param kind [String, Numeric] (required; the argument kind; kind)
          # @param resource [String, Numeric] <org>/<name>, or a bare name (required; the argument resource)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            kind:,
            resource:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "kind" => kind,
              "resource" => resource
            }
            _call("anfs.catalog.show", params, &)
          end
        end

        # anfs kind: 2 methods
        class Kind < ::Anfs::SDK::Tool
          # The result of anfs.kind.list: a row with the fields flags (Array<String>), kind (String, nil),
          # manifest (String, nil), marker (String, nil), noun (String, nil), package (String, nil), path
          # (String, nil), tool (String, nil), type (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            flags: :array,
            kind: nil,
            manifest: nil,
            marker: nil,
            noun: nil,
            package: nil,
            path: nil,
            tool: nil,
            type: nil
          )

          # The result of anfs.kind.show: the object with the fields flags (Array<String>), kind (String, nil),
          # manifest (String, nil), marker (String, nil), noun (String, nil), package (String, nil), path
          # (String, nil), summary (String, nil), tool (String, nil), type (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            flags: :array,
            kind: nil,
            manifest: nil,
            marker: nil,
            noun: nil,
            package: nil,
            path: nil,
            summary: nil,
            tool: nil,
            type: nil
          )

          # The kinds register: every kind, its class, tool and manifest
          #
          # Every kind anfs keeps, core's (lib/anfs/kinds) then those the installed
          # packages declare (package.yml meta: kinds): its name (a source's folder,
          # or a document store's word), its class (resource: a definition in a source,
          # one folder each holding its manifest; record: a dsm type in a space's
          # document store; state: a machine's working data a tool keeps), the noun of
          # one, the tool that owns it, its manifest (what its resources' heads are read
          # from), its flags (installed, nested, entries), the package that declares it
          # and its marker (the file that marks a resource's folder: the manifest unless
          # the kind names another, compose.yml for a container). Every name is a space's
          # resource in the ui's URLs: no space may be called one
          #
          # Method anfs.kind.list (anfs kind list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param noun [String, Array<String>] Only the rows whose noun matches: globs (--noun=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param manifest [String, Array<String>] Only the rows whose manifest matches: globs
          #   (--manifest=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param flags [String, Array<String>] Only the rows whose flags matches: globs (--flags=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param marker [String, Array<String>] Only the rows whose marker matches: globs (--marker=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            kind: nil,
            type: nil,
            noun: nil,
            tool: nil,
            manifest: nil,
            package: nil,
            flags: nil,
            path: nil,
            marker: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "kind" => kind,
              "type" => type,
              "noun" => noun,
              "tool" => tool,
              "manifest" => manifest,
              "package" => package,
              "flags" => flags,
              "path" => path,
              "marker" => marker,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.kind.list", params, &)
          end

          # One kind of the register: its class, noun, tool, manifest and flags
          #
          # Method anfs.kind.show (anfs kind show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param kind [String, Numeric] (required; the argument kind; kind)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            kind:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "kind" => kind
            }
            _call("anfs.kind.show", params, &)
          end
        end

        # anfs path: 4 methods
        class Path < ::Anfs::SDK::Tool
          # The result of anfs.path.list: a row with the fields activity (String, nil), base (String, nil), dir
          # (String, nil), env (String, nil), layer (String, nil), path (String, nil), root (String, nil),
          # summary (String, nil), template (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            activity: nil,
            base: nil,
            dir: nil,
            env: nil,
            layer: nil,
            path: nil,
            root: nil,
            summary: nil,
            template: nil
          )

          # Every activity's directory, and the layer it came from
          #
          # The paths register (lib/anfs/paths, anfs-61j5z): where every activity's
          # files go, one row per activity, base and template. A tool, a source and
          # an organisation each have a directory; what an organisation runs here
          # (its spaces, jobs, machines and containers) is in its own, and a job's
          # scratch and test VMs are under the job, so ending it removes them. Each
          # starts at a root (a base's first directory: data.organizations,
          # cache.images, config.tools), the one thing a machine may move; VARIABLE
          # is the root's, the environment's way to move it (anfs-5q0ek). LAYER says where the root's directory
          # came from:
          # environment (ANFS_<BASE>_<WORD>_HOME), machine (machine.yml's paths:, set
          # by anfs path update) or register. No tool or agent chooses a directory:
          # it asks anfs path show
          #
          # Method anfs.path.list (anfs path list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param activity [String, Array<String>] Only the rows whose activity matches: globs
          #   (--activity=GLOBS)
          # @param base [String, Array<String>] Only the rows whose base matches: globs (--base=GLOBS)
          # @param env [String, Array<String>] Only the rows whose env matches: globs (--env=GLOBS)
          # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param root [String, Array<String>] Only the rows whose root matches: globs (--root=GLOBS)
          # @param template [String, Array<String>] Only the rows whose template matches: globs
          #   (--template=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param summary [String, Array<String>] Only the rows whose summary matches: globs (--summary=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            activity: nil,
            base: nil,
            env: nil,
            layer: nil,
            path: nil,
            root: nil,
            template: nil,
            dir: nil,
            summary: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "activity" => activity,
              "base" => base,
              "env" => env,
              "layer" => layer,
              "path" => path,
              "root" => root,
              "template" => template,
              "dir" => dir,
              "summary" => summary,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.path.list", params, &)
          end

          # Print an activity's directory; -p makes it
          #
          # The directory of an activity of the paths register (anfs path list): a
          # tool's own (--tool, or its name; --config, --data, --state, --cache or
          # --lib: the base, config by default), a source's (<org>/<label>), an
          # organisation's (its name), a space's (its path, <org>/<rest>), a job's
          # (--job, or its name: its organisation is the one that has it), a job's
          # scratch (--job; a name without one), a test VM's pmm project (--job and
          # its name), a machine's or a container's (--org and its name) or a built
          # image's (<org>/<name>/<arch>). A value not given ends the path before it:
          # anfs path show organization is the organisations' root, anfs path show
          # vm --job J the job's machines/. The layer it came from is on
          # stderr at a terminal, and in --json
          #
          # Method anfs.path.show (anfs path show). Grant: read, write with parents.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job it belongs to (JOB)
          # @param org [String, Numeric] The organisation it is in (a machine's, a container's) (ORG)
          # @param tool [String, Numeric] The tool whose files they are (TOOL)
          # @param config [Boolean] In the config base (a tool's: what the person declares)
          # @param data [Boolean] In the data base (what it manages)
          # @param state [Boolean] In the state base (what it records)
          # @param cache [Boolean] In the cache base (what it can rebuild)
          # @param lib [Boolean] In the lib base (a tool's library)
          # @param parents [Boolean] Make the directory, and its parents
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param activity [String, Numeric] tool, source, organization, space, job, scratch, vm, machine,
          #   container or image (required; the argument activity; activity)
          # @param name [String, Numeric] the activity's own name (a tool, <org>/<label>, an organisation, a
          #   space's path, a job, a scratch's, a VM's, a machine's, a container's, <org>/<image>/<arch>) (the
          #   argument [name]; name)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            activity:,
            job: nil,
            org: nil,
            tool: nil,
            config: nil,
            data: nil,
            state: nil,
            cache: nil,
            lib: nil,
            parents: nil,
            yes: nil,
            name: nil,
            &
          )
            params = {
              "job" => job,
              "org" => org,
              "tool" => tool,
              "config" => config,
              "data" => data,
              "state" => state,
              "cache" => cache,
              "lib" => lib,
              "parents" => parents,
              "yes" => yes,
              "activity" => activity,
              "name" => name
            }
            _call("anfs.path.show", params, &)
          end

          # Go to an activity's directory, as anfs path show says
          #
          # Where anfs path show prints (its options and names as there), through
          # the shell function core's shell init gives anfs
          #
          # Method anfs.path.cd (anfs path cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job it belongs to (JOB)
          # @param org [String, Numeric] The organisation it is in (ORG)
          # @param tool [String, Numeric] The tool whose files they are (TOOL)
          # @param config [Boolean] In the config base
          # @param data [Boolean] In the data base
          # @param state [Boolean] In the state base
          # @param cache [Boolean] In the cache base
          # @param lib [Boolean] In the lib base
          # @param parents [Boolean] Make the directory, and its parents
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param activity [String, Numeric] tool, source, organization, space, job, scratch, vm, machine,
          #   container or image (required; the argument activity; activity)
          # @param name [String, Numeric] the activity's own name (the argument [name]; name)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            activity:,
            job: nil,
            org: nil,
            tool: nil,
            config: nil,
            data: nil,
            state: nil,
            cache: nil,
            lib: nil,
            parents: nil,
            yes: nil,
            name: nil,
            &
          )
            params = {
              "job" => job,
              "org" => org,
              "tool" => tool,
              "config" => config,
              "data" => data,
              "state" => state,
              "cache" => cache,
              "lib" => lib,
              "parents" => parents,
              "yes" => yes,
              "activity" => activity,
              "name" => name
            }
            _call("anfs.path.cd", params, &)
          end

          # Move a root to another directory: its content, then machine.yml
          #
          # Moves everything under one root (anfs path list's ROOT:
          # data.organizations, cache.scratch, data.tools, ...) to <dir>, then writes it in this
          # machine's ~/.config/anfs/machine.yml (paths:), and every tool finds it
          # there. What names the old place follows (the source-move engine,
          # lib/anfs/rename.sh): the links into it are made again, ppm's records'
          # paths and pmm's and psm's rewritten, its git repositories' worktrees
          # repaired; then each space is installed again (wsm install), so its links
          # are right. Refused: a <dir> that is there and not empty, one inside the
          # root or holding it, a root the environment sets. <root>= (no dir) moves
          # it back to the register's place. Stop what runs from it first (a VM's
          # disk, a container's volume, a service's state); -n prints the plan
          #
          # Method anfs.path.update (anfs path update; aliases: set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the move, machine.yml and what follows; change nothing
          # @param yes [Boolean] Do not ask
          # @param root_dir [String, Numeric] <root>=<dir> (data.organizations=/Volumes/fast/organizations)
          #   (required; the argument root-dir; root-dir)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            root_dir:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "root_dir" => root_dir
            }
            _call("anfs.path.update", params, &)
          end
        end

        # anfs feed: 8 methods
        class Feed < ::Anfs::SDK::Tool
          # The result of anfs.feed.list: a row with the fields checked (String, nil), description (String,
          # nil), error (String, nil), feed (String, nil), loaded (String, nil), rows (String, nil), schema
          # (String, nil), source (String, nil), status (String, nil), table (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            checked: nil,
            description: nil,
            error: nil,
            feed: nil,
            loaded: nil,
            rows: nil,
            schema: nil,
            source: nil,
            status: nil,
            table: nil
          )

          # The result of anfs.feed.show: the object with the fields checked (String, nil), description (String,
          # nil), error (String, nil), etag (String, nil), feed (String, nil), fields (Array<Hash>), loaded
          # (String, nil), path (String, nil), rows (Numeric, nil), schema (String, nil), schema_version
          # (String, nil), seconds (Numeric, nil), source (String, nil), status (String, nil), table (String,
          # nil).
          #
          # ShowResult::FieldsItem: name (String, nil), required (Boolean, nil), type (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            checked: nil,
            description: nil,
            error: nil,
            etag: nil,
            feed: nil,
            fields: ::Anfs::SDK::Result.many(
              name: nil,
              required: nil,
              type: nil
            ),
            loaded: nil,
            path: nil,
            rows: nil,
            schema: nil,
            schema_version: nil,
            seconds: nil,
            source: nil,
            status: nil,
            table: nil
          )

          # The result of anfs.feed.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # The feeds of the sources and what this machine has loaded of each
          #
          # Every feed of the sources (feeds/<name>/ in a source: its feed.yml and a
          # fetch that prints its rows), STATUS what this machine has of it: loaded
          # (its rows from the last load; unchanged: the last check found nothing
          # new), failed (the last refresh was refused: the rows before it stand;
          # anfs feed show says why), new (never loaded) or shadowed (a feed of the
          # same name in a higher-priority source). ROWS the table's, UPDATED when,
          # SCHEMA what each row is (a schema). A feed's rows are a table in one
          # database on this machine, a cache anfs feed refresh makes again
          #
          # Method anfs.feed.list (anfs feed list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param feed [String, Array<String>] Only the rows whose feed matches: globs (--feed=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param rows [String, Array<String>] Only the rows whose rows matches: globs (--rows=GLOBS)
          # @param loaded [String, Array<String>] Only the rows whose loaded matches: globs (--loaded=GLOBS)
          # @param schema [String, Array<String>] Only the rows whose schema matches: globs (--schema=GLOBS)
          # @param table [String, Array<String>] Only the rows whose table matches: globs (--table=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param checked [String, Array<String>] Only the rows whose checked matches: globs (--checked=GLOBS)
          # @param error [String, Array<String>] Only the rows whose error matches: globs (--error=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            feed: nil,
            status: nil,
            rows: nil,
            loaded: nil,
            schema: nil,
            table: nil,
            source: nil,
            checked: nil,
            error: nil,
            description: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "feed" => feed,
              "status" => status,
              "rows" => rows,
              "loaded" => loaded,
              "schema" => schema,
              "table" => table,
              "source" => source,
              "checked" => checked,
              "error" => error,
              "description" => description,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.feed.list", params, &)
          end

          # One feed: its schema and fields, its table, its last load and why
          #
          # Method anfs.feed.show (anfs feed show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param feed [String, Numeric] <org>/<name>, or a name (required; the argument feed; feed)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            feed:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "feed" => feed
            }
            _call("anfs.feed.show", params, &)
          end

          # Fetch feeds again and load their tables: those named, or every one
          #
          # Each feed's fetch is run (asking only for what changed since its last
          # load: a 304 is kept as it is), each row it prints checked against the
          # feed's schema, and its table made again from the schema's fields and
          # loaded in one transaction. A fetch that fails (offline), a row that is
          # not its schema's, two rows of one key or no rows at all: the load is
          # refused and the rows before it stand. -n prints the plan and fetches
          # nothing. Exit 1 when a feed's refresh failed
          #
          # Method anfs.feed.refresh (anfs feed refresh). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each feed fetched and loaded; fetch nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param feed [String, Numeric, Array<String, Numeric>] <org>/<name>, or a name (none: every feed)
          #   (the argument [feed...]; feed)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def refresh(
            dry_run: nil,
            yes: nil,
            feed: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "feed" => feed
            }
            _call("anfs.feed.refresh", params, &)
          end

          # Make a feed in a source: feeds/<name>/feed.yml and a fetch to fill in
          #
          # Its feed.yml names --schema, what each row is (a schema of the sources:
          # <org>/<name>), and its fetch is a start to fill in: the list's URL and
          # the jq program that makes a row of each thing in it (lib/anfs/feed-fetch.sh
          # says what it is given). --source: the source to write it in (default:
          # your own). --commit commits it there
          #
          # Method anfs.feed.create (anfs feed create; aliases: new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param schema [String, Numeric] The schema its rows follow (<org>/<name>) (address)
          # @param source [String, Numeric] The source to write it in: its id (rjayroach, anfs/kernel; default:
          #   your own) (source)
          # @param dry_run [Boolean] Print the plan: the files it writes; write nothing
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] Its name (a-z, 0-9, ., _ and -) (required; the argument name; name)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            name:,
            schema: nil,
            source: nil,
            dry_run: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "schema" => schema,
              "source" => source,
              "dry_run" => dry_run,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "name" => name
            }
            _call("anfs.feed.create", params, &)
          end

          # Take a feed away: its directory in its source, its table here
          #
          # Its feed.yml and fetch are removed from its source (--commit commits
          # that), and its table and its entry in this machine's feeds database
          # dropped. It asks first (-y does not); -n prints the plan
          #
          # Method anfs.feed.remove (anfs feed remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the directory and the table; change nothing
          # @param yes [Boolean] Do not ask
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param feed [String, Numeric] <org>/<name>, or a name (required; the argument feed; feed)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            feed:,
            dry_run: nil,
            yes: nil,
            commit: nil,
            no_commit: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "commit" => commit,
              "no_commit" => no_commit,
              "feed" => feed
            }
            _call("anfs.feed.remove", params, &)
          end

          # Print a feed's directory in its source
          #
          # Method anfs.feed.path (anfs feed path). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param feed [String, Numeric] <org>/<name>, or a name (required; the argument feed; feed)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            feed:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "feed" => feed
            }
            _call("anfs.feed.path", params, &)
          end

          # Go to a feed's directory in its source
          #
          # Method anfs.feed.cd (anfs feed cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param feed [String, Numeric] <org>/<name>, or a name (required; the argument feed; feed)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            feed:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "feed" => feed
            }
            _call("anfs.feed.cd", params, &)
          end

          # Its feeds against their rules: those named, or every one
          #
          # Each feed named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method anfs.feed.validate (anfs feed validate). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param staged [Boolean] Those the index changes, as staged
          # @param at [String, Numeric] As commit rev holds them (a tag, a branch, a sha) (rev)
          # @param repo [String, Numeric] --staged's and --at's repository (default: the current directory)
          #   (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param feed [String, Numeric, Array<String, Numeric>] (the argument [feed...]; feed)
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            staged: nil,
            at: nil,
            repo: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            feed: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "staged" => staged,
              "at" => at,
              "repo" => repo,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "feed" => feed
            }
            _call("anfs.feed.validate", params, &)
          end
        end

        # anfs source: 11 methods
        class Source < ::Anfs::SDK::Tool
          # The result of anfs.source.list: a row with the fields ahead (Numeric, nil), behind (Numeric, nil),
          # branch (String, nil), clone (Boolean, nil), fetched (String, nil), fetched_ago (String, nil), hooks
          # (String, nil), layer (String, nil), organization (String, nil), origin (String, nil), path (String,
          # nil), priority (Numeric, nil), provides (Array<String>), ref (String, nil), resolve (String, nil),
          # source (String, nil), status (String, nil), ui (Boolean, nil), upstream (String, nil), url (String,
          # nil).
          ListResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            behind: nil,
            branch: nil,
            clone: nil,
            fetched: nil,
            fetched_ago: nil,
            hooks: nil,
            layer: nil,
            organization: nil,
            origin: nil,
            path: nil,
            priority: nil,
            provides: :array,
            ref: nil,
            resolve: nil,
            source: nil,
            status: nil,
            ui: nil,
            upstream: nil,
            url: nil
          )

          # The result of anfs.source.show: the object with the fields ahead (Numeric, nil), behind (Numeric,
          # nil), branch (String, nil), changed (Numeric, nil), clone (Boolean, nil), commit (Hash), counts
          # (Hash), fetched (String, nil), fetched_ago (String, nil), hooks (String, nil), layer (String, nil),
          # link (String, nil), linked (Boolean, nil), organization (String, nil), origin (String, nil), path
          # (String, nil), priority (Numeric, nil), provides (Array<String>), ref (String, nil), resolve
          # (String, nil), source (String, nil), status (String, nil), ui (Boolean, nil), untracked (Numeric,
          # nil), upstream (String, nil), url (String, nil).
          #
          # ShowResult::Commit: date (String, nil), sha (String, nil), subject (String, nil).
          #
          # ShowResult::Counts: blueprints (Numeric, nil), containers (Numeric, nil), feeds (Numeric, nil),
          # images (Numeric, nil), isos (Numeric, nil), machines (Numeric, nil), packages (Numeric, nil), people
          # (Numeric, nil), releases (Numeric, nil), routines (Numeric, nil), schemas (Numeric, nil), skills
          # (Numeric, nil), spaces (Numeric, nil), stacks (Numeric, nil), targets (Numeric, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            behind: nil,
            branch: nil,
            changed: nil,
            clone: nil,
            commit: ::Anfs::SDK::Result.one(
              date: nil,
              sha: nil,
              subject: nil
            ),
            counts: ::Anfs::SDK::Result.one(
              blueprints: nil,
              containers: nil,
              feeds: nil,
              images: nil,
              isos: nil,
              machines: nil,
              packages: nil,
              people: nil,
              releases: nil,
              routines: nil,
              schemas: nil,
              skills: nil,
              spaces: nil,
              stacks: nil,
              targets: nil
            ),
            fetched: nil,
            fetched_ago: nil,
            hooks: nil,
            layer: nil,
            link: nil,
            linked: nil,
            organization: nil,
            origin: nil,
            path: nil,
            priority: nil,
            provides: :array,
            ref: nil,
            resolve: nil,
            source: nil,
            status: nil,
            ui: nil,
            untracked: nil,
            upstream: nil,
            url: nil
          )

          # The result of anfs.source.push: a row with the fields branch (String, nil), commits (String, nil),
          # error (String, nil), source (String, nil), status (String, nil), upstream (String, nil).
          PushResult = ::Anfs::SDK::Result.define(
            branch: nil,
            commits: nil,
            error: nil,
            source: nil,
            status: nil,
            upstream: nil
          )

          # The result of anfs.source.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # The sources in priority order, and where each stands
          #
          # Every organisation's sources in priority order, each by its id
          # <org>/<label> (anfs/kernel; an organisation's default source is
          # <org>/anfs): its state, branch, commits ahead of and behind its
          # upstream, when it last fetched (--fetch makes it current, pulling
          # nothing), its organisation's resolve and priority. The URL, origin,
          # layer, organisation, clone, ui, what it provides and its path are
          # --json's (or --columns); anfs source show has everything about one
          #
          # Method anfs.source.list (anfs source list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param fetch [Boolean] Fetch each source first (git fetch: nothing is pulled)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
          # @param ahead [String, Array<String>] Only the rows whose ahead matches: globs (--ahead=GLOBS)
          # @param behind [String, Array<String>] Only the rows whose behind matches: globs (--behind=GLOBS)
          # @param fetched_ago [String, Array<String>] Only the rows whose fetched_ago matches: globs
          #   (--fetched_ago=GLOBS)
          # @param resolve [String, Array<String>] Only the rows whose resolve matches: globs (--resolve=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
          # @param organization [String, Array<String>] Only the rows whose organization matches: globs
          #   (--organization=GLOBS)
          # @param origin [String, Array<String>] Only the rows whose origin matches: globs (--origin=GLOBS)
          # @param clone [String, Array<String>] Only the rows whose clone matches: globs (--clone=GLOBS)
          # @param ui [String, Array<String>] Only the rows whose ui matches: globs (--ui=GLOBS)
          # @param provides [String, Array<String>] Only the rows whose provides matches: globs
          #   (--provides=GLOBS)
          # @param upstream [String, Array<String>] Only the rows whose upstream matches: globs
          #   (--upstream=GLOBS)
          # @param fetched [String, Array<String>] Only the rows whose fetched matches: globs (--fetched=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param hooks [String, Array<String>] Only the rows whose hooks matches: globs (--hooks=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            fetch: nil,
            yes: nil,
            source: nil,
            status: nil,
            branch: nil,
            ahead: nil,
            behind: nil,
            fetched_ago: nil,
            resolve: nil,
            priority: nil,
            url: nil,
            layer: nil,
            organization: nil,
            origin: nil,
            clone: nil,
            ui: nil,
            provides: nil,
            upstream: nil,
            fetched: nil,
            path: nil,
            ref: nil,
            hooks: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "fetch" => fetch,
              "yes" => yes,
              "source" => source,
              "status" => status,
              "branch" => branch,
              "ahead" => ahead,
              "behind" => behind,
              "fetched_ago" => fetched_ago,
              "resolve" => resolve,
              "priority" => priority,
              "url" => url,
              "layer" => layer,
              "organization" => organization,
              "origin" => origin,
              "clone" => clone,
              "ui" => ui,
              "provides" => provides,
              "upstream" => upstream,
              "fetched" => fetched,
              "path" => path,
              "ref" => ref,
              "hooks" => hooks,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.source.list", params, &)
          end

          # Everything about one source: where it stands, what it holds
          #
          # One source: its layer, origin, URL and path (and whether it is a link
          # to a checkout elsewhere), branch and upstream, commits ahead and behind,
          # when it last fetched, uncommitted changes, the last commit, what it
          # provides and how many of each. --fetch fetches it first (nothing is
          # pulled)
          #
          # Method anfs.source.show (anfs source show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param fetch [Boolean] Fetch the source first (git fetch: nothing is pulled)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label> (required; the argument source; source)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            source:,
            fetch: nil,
            yes: nil,
            &
          )
            params = {
              "fetch" => fetch,
              "yes" => yes,
              "source" => source
            }
            _call("anfs.source.show", params, &)
          end

          # Print a source's directory, or the sources' directory
          #
          # A source's clone (a linked source's link to its checkout): <org>/<label>
          # as anfs source list shows it, or a label alone: an organisation's
          # default source (<org>/anfs) when the word names an organisation, else
          # the one source with that label (two have it: exit 64, naming both).
          # None: the sources' directory, ~/.local/share/anfs/sources. A source not
          # cloned here: exit 69, with the pull that clones it
          #
          # Method anfs.source.path (anfs source path). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label>, or a label (the argument [source]; source)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            source: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source
            }
            _call("anfs.source.path", params, &)
          end

          # Go to a source's directory; none: the sources' directory
          #
          # Where anfs source path says, through the shell function core's shell
          # init gives anfs: a program cannot change its shell's directory. None:
          # the sources' directory
          #
          # Method anfs.source.cd (anfs source cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label>, or a label (the argument [source]; source)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            source: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source
            }
            _call("anfs.source.cd", params, &)
          end

          # Add a source to an organisation on this machine
          #
          # A source of <org> only this machine has: [origin] is its repository at
          # the organisation's owner (default: <label>), a git URL, or a directory
          # (linked at sources/<org>/<label>, never pulled). A source the
          # organisation declares but this machine does not clone (clone: false) is
          # cloned again. Cloned by the next source pull. -n prints the plan and
          # changes nothing
          #
          # Method anfs.source.create (anfs source create; aliases: new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the list's lines that change; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label> (required; the argument source; source)
          # @param origin [String, Numeric] (the argument [origin])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            source:,
            dry_run: nil,
            yes: nil,
            origin: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "source" => source,
              "origin" => origin
            }
            _call("anfs.source.create", params, &)
          end

          # Take a source off this machine
          #
          # A source only this machine's list has goes off it; one the organisation
          # (or the tool's own list) declares is no longer cloned here (clone:
          # false). The default source goes with its organisation. The checkout is
          # left as it is. -n prints the plan and changes nothing; without -y the
          # plan comes before the question
          #
          # Method anfs.source.remove (anfs source remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the list's lines that change, what is kept; change nothing
          # @param yes [Boolean] Do not ask
          # @param source [String, Numeric] <org>/<label> (required; the argument source; source)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            source:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "source" => source
            }
            _call("anfs.source.remove", params, &)
          end

          # Set a source's origin, ref or clone
          #
          # Each <field>=<value>: origin, its repository's name at the
          # organisation's owner, a git URL or a directory (a clone's origin
          # follows); ref, a tag or a branch the next source pull checks out (a tag
          # detached at it, a branch tracking origin's; empty: its default branch);
          # clone, false to not clone it here. Written in this machine's list (an
          # override entry for a declared source). An empty value (ref=) takes the
          # field off. -n prints the plan and changes nothing
          #
          # Method anfs.source.update (anfs source update; aliases: set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the list's lines that change, the clone's origin; change
          #   nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label> (required; the argument source; source)
          # @param field [String, Numeric, Array<String, Numeric>] origin=, ref= or clone= (required; the
          #   argument field...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            source:,
            field:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "source" => source,
              "field" => field
            }
            _call("anfs.source.update", params, &)
          end

          # Clone missing sources and pull the others
          #
          # Clone missing sources and bring the others up to their upstream,
          # never dropping a commit: a branch the upstream is ahead of is
          # fast-forwarded; one with commits of its own is rebased onto it only
          # when that applies cleanly, else left as it is, its commits named,
          # with how to keep them (nothing in anfs resets a source). A source
          # with uncommitted changes is skipped, one with clone: false too. It
          # ends with a line per source that has unpushed commits. Local paths are
          # linked, never pulled. A source with a ref is brought to it. An
          # organisation's default source links its organization.yml, and the
          # sources it declares are cloned in the same run; one whose name: is not
          # the organisation's label on this machine is refused. Each source runs
          # core's git hooks: one with no core.hooksPath is pointed at the runner,
          # one on a runner core left is moved to it, a path of its own is left.
          # A source named that no list has is an error (69) before anything is
          # pulled, with why (a machine.yml not a list of organisations says so).
          # -n prints the plan (behind and ahead as of the last fetch) and fetches,
          # clones, pulls and links nothing
          #
          # Method anfs.source.pull (anfs source pull). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each source cloned, pulled, linked or skipped and why, the
          #   links and hooks; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric, Array<String, Numeric>] (the argument [source...]; source)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def pull(
            dry_run: nil,
            yes: nil,
            source: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "source" => source
            }
            _call("anfs.source.pull", params, &)
          end

          # Push the current branch of each source to its upstream
          #
          # Push the current branch of each source to its upstream (plain git
          # push: never forced, no --set-upstream); a source with uncommitted
          # changes still pushes its commits. Name sources, or --all.
          #
          # Method anfs.source.push (anfs source push). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every source ahead of its upstream
          # @param dry_run [Boolean] Say what would be pushed: the branch, its upstream, the commits
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
          # @param upstream [String, Array<String>] Only the rows whose upstream matches: globs
          #   (--upstream=GLOBS)
          # @param commits [String, Array<String>] Only the rows whose commits matches: globs (--commits=GLOBS)
          # @param error [String, Array<String>] Only the rows whose error matches: globs (--error=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param source_arg [String, Numeric, Array<String, Numeric>] (the argument [source...]; source)
          # @return [Array<PushResult>, Anfs::SDK::Page] a row each: the fields are PushResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def push(
            all: nil,
            dry_run: nil,
            yes: nil,
            source: nil,
            status: nil,
            branch: nil,
            upstream: nil,
            commits: nil,
            error: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            source_arg: nil,
            &
          )
            params = {
              "all" => all,
              "dry_run" => dry_run,
              "yes" => yes,
              "source" => source,
              "status" => status,
              "branch" => branch,
              "upstream" => upstream,
              "commits" => commits,
              "error" => error,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "source_arg" => source_arg
            }
            _call("anfs.source.push", params, &)
          end

          # Install everything a source holds
          #
          # Install everything a source (<org>/<label>) or a whole organisation
          # (<org>) holds: its packages (ppm), containers (pcm), machines (pmm),
          # skills (psm) and spaces (wsm), in that order, each resource by its
          # address (<org>/<resource>). To pick single resources use the tool
          # itself. -n prints the plan, then each tool's own install -n where it
          # has one, and changes nothing; without -y the same plan comes before the
          # question.
          #
          # Method anfs.source.install (anfs source install). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each tool and what it installs, then each tool's install
          #   -n; change nothing
          # @param yes [Boolean] Do not ask before installing whole sources
          # @param source [String, Numeric, Array<String, Numeric>] (required; the argument source...; source)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            source:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "source" => source
            }
            _call("anfs.source.install", params, &)
          end

          # Core's repository rules on a checkout: layering, ownership, calls
          #
          # Core's rules of a repository as a whole, on a checkout's work tree (the
          # current directory's, or each DIR's), where the repo declares them: the
          # layering rule (.layering-allow: core's tests/layering.sh), the ownership
          # ratchet (.ownership-allow: tests/ownership.sh) and the calls ratchet
          # (.calls-allow: tests/calls.sh), the checkers the pre-commit hook runs
          # (the repo's own, else core's). A row a hit, with its file and line; an
          # allowlist entry that no longer matches warns. A repo that declares none:
          # a skip row.
          #
          # Method anfs.source.validate (anfs source validate). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param staged [Boolean] Those the index changes, as staged
          # @param at [String, Numeric] As commit rev holds them (a tag, a branch, a sha) (rev)
          # @param repo [String, Numeric] --staged's and --at's repository (default: the current directory)
          #   (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param dir [String, Numeric, Array<String, Numeric>] A checkout (default: the current directory's)
          #   (the argument [dir...]; dir)
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            staged: nil,
            at: nil,
            repo: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            dir: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "staged" => staged,
              "at" => at,
              "repo" => repo,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            _call("anfs.source.validate", params, &)
          end
        end

        # anfs file: 1 method
        class File < ::Anfs::SDK::Tool
          # The result of anfs.file.show: the object with the fields binary (Boolean, nil), content (String,
          # nil), entries (Array<Hash>), kind (String, nil), lines (Numeric, nil), note (String, nil), path
          # (String, nil), refused (Boolean, nil), repository (String, nil), size (Numeric, nil), type (String,
          # nil).
          #
          # ShowResult::EntriesItem: kind (String, nil), name (String, nil), secret (Boolean, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            binary: nil,
            content: nil,
            entries: ::Anfs::SDK::Result.many(
              kind: nil,
              name: nil,
              secret: nil
            ),
            kind: nil,
            lines: nil,
            note: nil,
            path: nil,
            refused: nil,
            repository: nil,
            size: nil,
            type: nil
          )

          # One tracked file of a source or a space's repository, or a directory
          #
          # A file or a directory of a source (--source <org>/<label>) or of a
          # space's repository (--repo, as wsm repo list names it: <space>/<path>),
          # as its working tree has it now, read-only: only what git tracks (git
          # ls-files), never an untracked or ignored file, nothing outside the
          # clone, no link followed. PATH is relative to the clone (none: its top).
          # A file whose name is a secret's (.env, *.env, *.pem, *key*, credentials,
          # ...) or whose content holds a private key or a token is refused with a
          # note, its bytes never read out; one over ANFS_FILE_MAX bytes too. A
          # directory lists its tracked entries. --json: content, the file's bytes in
          # base64 (the ui's pages read it), or entries. 66: no such tracked path
          # (an untracked one alike)
          #
          # Method anfs.file.show (anfs file show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source (<org>/<label>, as anfs source list names it) (source)
          # @param repo [String, Numeric] The space's repository (<space>/<path>, as wsm repo list names it)
          #   (repository)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param path [String, Numeric] a path in the clone (none: its top) (the argument [path]; path)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            source: nil,
            repo: nil,
            yes: nil,
            path: nil,
            &
          )
            params = {
              "source" => source,
              "repo" => repo,
              "yes" => yes,
              "path" => path
            }
            _call("anfs.file.show", params, &)
          end
        end

        # anfs report: 1 method
        class Report < ::Anfs::SDK::Tool
          # The result of anfs.report.check: a row with the fields check (String, nil), detail (String, nil).
          CheckResult = ::Anfs::SDK::Result.define(
            check: nil,
            detail: nil
          )

          # A report's narrative against the facts it was written from: CHECK DETAIL
          #
          # FILE is the report (its draft, or the record's file: dsm show --json's path),
          # its front matter, Period line and appendix (## Findings on) left out. FACTS
          # is dsm fact list --json's. The checks (--checks, comma-separated; default
          # trace): trace (every commit, version and item it names is in the facts),
          # internals (no tool, repository, command, path, address, host, commit,
          # version or id), percent (no percentages). A row each finding; exit 1 when
          # there is one. ANFS_CHECK_PLAIN_WORDS: words internals lets through though a
          # repository has the name (lib/anfs/checks.sh).
          #
          # Method anfs.report.check (anfs report check). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param facts [String, Numeric] The facts it was written from (dsm fact list --json) (file)
          # @param checks [String, Numeric] trace, internals, percent (comma-separated; default trace) (list)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param check [String, Array<String>] Only the rows whose check matches: globs (--check=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param file [String, Numeric] The report (Markdown) (required; the argument file; file)
          # @return [Array<CheckResult>, Anfs::SDK::Page] a row each: the fields are CheckResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            file:,
            facts: nil,
            checks: nil,
            yes: nil,
            check: nil,
            detail: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "facts" => facts,
              "checks" => checks,
              "yes" => yes,
              "check" => check,
              "detail" => detail,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "file" => file
            }
            _call("anfs.report.check", params, &)
          end
        end

        # anfs url: 1 method
        class Url < ::Anfs::SDK::Tool
          # Print a local path's page in the anfs ui, on the tailnet
          #
          # The address of PATH (a file or a directory) in the anfs ui, from the
          # ui's address the tools' links use (ANFS_DSM_UI_URL, dsm's setting): a
          # docs store's record or document at its page (dsm show --url), a file or
          # directory of a space's repository at /<org>/<space>/repos/<repo>/<path>,
          # of a source at /<org>/sources/<label>/<path>. Typed anfs url PATH. 69
          # when no address is set, or PATH is in none of them
          #
          # Method anfs.url.show (anfs url show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param path [String, Numeric] a local path (a file or a directory) (required; the argument path;
          #   path)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            path:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "path" => path
            }
            _call("anfs.url.show", params, &)
          end
        end

        # anfs shell: 2 methods
        class Shell < ::Anfs::SDK::Tool
          # What a shell's rc evals: Homebrew, PATH and the tools' snippets
          #
          # What a shell's rc evals: the XDG directories, Homebrew's environment
          # when the shell has none, Homebrew's bin, the package root's and
          # ~/.local/bin first on PATH, then the snippets the packages put under
          # the package root's .config and ~/.config ({sh,<shell>}/<band>/), band
          # by band, through core's shell loader (lib/anfs/shell.sh:
          # anfs_shell_start): 00-env in every shell, the rest in an interactive
          # one. Everything a shell package needs at a shell's start comes this
          # way, never from an rc file of its own. install.sh puts the line,
          # eval "$(anfs shell init <shell>)", at the end of your login shell's
          # rc (a block marked # >>> anfs >>>; anfs implode --all takes it out);
          # anfs's commands write into no rc
          #
          # Method anfs.shell.init (anfs shell init). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param shell [String, Numeric] (required; the argument shell)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def init(
            shell:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "shell" => shell
            }
            _call("anfs.shell.init", params, &)
          end

          # The directories anfs's tools are in, for PATH, the first first
          #
          # The directories anfs shell init puts first on PATH, in its order:
          # ~/.local/bin, the package root's bin (when the root is not the home),
          # Homebrew's bin and sbin (the shell's prefix, else the usual ones). What
          # a non-interactive shell needs to find the tools: install.sh writes
          # them, as they are now, into a block of its own at the top of the file
          # such a shell reads (~/.zshenv; bash's ~/.bashrc and login file: a
          # block marked # >>> anfs path >>>, anfs implode --all takes it out)
          #
          # Method anfs.shell.path (anfs shell path). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("anfs.shell.path", params, &)
          end
        end

        # anfs service: 5 methods
        class Service < ::Anfs::SDK::Tool
          # The result of anfs.service.list: a row with the fields description (String, nil), file (String,
          # nil), id (String, nil), kind (String, nil), package (String, nil), pid (String, nil), service
          # (String, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            description: nil,
            file: nil,
            id: nil,
            kind: nil,
            package: nil,
            pid: nil,
            service: nil,
            status: nil
          )

          # The result of anfs.service.show: the object with the fields description (String, nil), file (String,
          # nil), id (String, nil), kind (String, nil), package (String, nil), pid (String, nil), service
          # (String, nil), status (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            description: nil,
            file: nil,
            id: nil,
            kind: nil,
            package: nil,
            pid: nil,
            service: nil,
            status: nil
          )

          # The services the packages keep running here, and how each is
          #
          # Every service the packages wrote here (a launchd agent on macOS, a
          # systemd user unit on Linux; a timer too, which runs its program now
          # and then): its name, its status (running, stopped, not loaded; a
          # timer's waiting between runs), its process, the package that wrote it
          # and what it is. --json has its unit's id and file. A service's own
          # commands stay its tool's (anfs bus, anfs ui)
          #
          # Method anfs.service.list (anfs service list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Array<String>] Only the rows whose service matches: globs (--service=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param pid [String, Array<String>] Only the rows whose pid matches: globs (--pid=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            service: nil,
            status: nil,
            pid: nil,
            package: nil,
            description: nil,
            kind: nil,
            id: nil,
            file: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service,
              "status" => status,
              "pid" => pid,
              "package" => package,
              "description" => description,
              "kind" => kind,
              "id" => id,
              "file" => file,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.service.list", params, &)
          end

          # One service: its status, process, package and unit file
          #
          # Method anfs.service.show (anfs service show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (required; the argument service; service)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            service:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service
            }
            _call("anfs.service.show", params, &)
          end

          # Restart services: down, then up (one not loaded is loaded)
          #
          # Each service named is restarted: launchd kickstart -k (bootstrapped when
          # it was not loaded), systemd restart (a timer: its .timer). -n prints the
          # plan and changes nothing. Reversible: nothing is asked
          #
          # Method anfs.service.restart (anfs service restart). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each service and how it is now; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric, Array<String, Numeric>] (required; the argument service...;
          #   service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def restart(
            service:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.service.restart", params, &)
          end

          # Bring services down: those named, or --all; --save keeps what ran
          #
          # Each service named, or with --all every one running (a timer waiting too),
          # is brought down (launchd bootout, systemd stop; its unit file stays, so up or
          # the next login brings it back), a service before those it needs: before the
          # services of the packages its package depends on, and before those its
          # package names in meta.service.after (the ui before anfsd, anfsd before nats).
          # --save, for an upgrade: first each package's own state is saved through the
          # hook its package.yml declares (meta.save: agm's pauses dispatch, waits for
          # the sessions to finish their step and stops them; refused while a job is
          # mid-merge), then what was running, to a file of anfs's state (anfs path show
          # tool anfs --state); refused while an earlier save is not brought back (anfs
          # service up --saved). -n prints the plan, the hooks' with it
          #
          # Method anfs.service.down (anfs service down). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every service running here (a timer waiting too)
          # @param save [Boolean] Save each package's state and what ran, for anfs service up --saved
          # @param dry_run [Boolean] Print the plan: each service, the order, the hooks'; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric, Array<String, Numeric>] (the argument [service...]; service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            all: nil,
            save: nil,
            dry_run: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "all" => all,
              "save" => save,
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.service.down", params, &)
          end

          # Bring services up: those named, or --saved: what down --save saved
          #
          # Each service named, or with --saved every one anfs service down --save
          # brought down, is brought up in the reverse of down's order (launchd
          # bootstrap or kickstart, systemd start; one running is left as it is), then
          # checked: each running (a timer waiting) within ANFS_SERVICE_UP_WAIT seconds.
          # With --saved each package's state then goes back through its hook (agm's:
          # the sessions resumed, dispatch exactly as it was, the sessions outside the
          # session host listed with the line that resumes each); the saved file goes
          # once everything is back, else it stays for another up --saved. -n prints the
          # plan
          #
          # Method anfs.service.up (anfs service up). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param saved [Boolean] What anfs service down --save saved, and each package's state
          # @param dry_run [Boolean] Print the plan: each service, the order, the hooks'; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric, Array<String, Numeric>] (the argument [service...]; service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            saved: nil,
            dry_run: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "saved" => saved,
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.service.up", params, &)
          end
        end

        # anfs notification: 2 methods
        class Notification < ::Anfs::SDK::Tool
          # The result of anfs.notification.show: the object with the fields notifier (String, nil), public_key
          # (String, nil), subscriptions (Numeric, nil), web_push (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            notifier: nil,
            public_key: nil,
            subscriptions: nil,
            web_push: nil
          )

          # Notify the person: at this machine, and the browsers that asked
          #
          # Notify the person: an OS notification at this machine, through
          # ANFS_NOTIFY_CMD when it is set, else terminal-notifier or osascript
          # (macOS) or notify-send (Linux); and a push to each browser that asked
          # for one (anfs subscription list: the ui's Notify me here),
          # carrying only the title, --link and --badge. ANFS_NOTIFY=off drops both. One
          # line says what happened (sent, dropped, failed) and the log keeps it
          # with the reason. Which of the bus's events reach you is each space's
          # rules: (on: <type>, notify: person); anfs bus test tries that
          # path through the running anfsd
          #
          # Method anfs.notification.send (anfs notification send). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param group [String, Numeric] A group a newer notification replaces (terminal-notifier's; the
          #   push's topic) (GROUP)
          # @param from [String, Numeric] Who asks, for the log (anfsd, a tool's name) (WHO)
          # @param link [String, Numeric] The ui's page a push opens (default /) (PATH)
          # @param badge [String, Numeric] What waits on the person, the count a push puts on the installed
          #   app's icon (0 clears it) (N)
          # @param dry_run [Boolean] Say how it would be sent, and send nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param title [String, Numeric] (required; the argument title)
          # @param message [String, Numeric] (required; the argument message)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def send_(
            title:,
            message:,
            group: nil,
            from: nil,
            link: nil,
            badge: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "group" => group,
              "from" => from,
              "link" => link,
              "badge" => badge,
              "dry_run" => dry_run,
              "yes" => yes,
              "title" => title,
              "message" => message
            }
            _call("anfs.notification.send", params, &)
          end

          # The channels: the OS notifier, Web Push and its public key
          #
          # The channels a notification goes on: the OS notifier this machine has
          # (or why none), whether Web Push can send (its VAPID key pair named in
          # the secrets manager, openssl and curl; the private key is read only
          # when sending), the VAPID public key a browser subscribes with, and how
          # many browsers are subscribed
          #
          # Method anfs.notification.show (anfs notification show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("anfs.notification.show", params, &)
          end
        end

        # anfs subscription: 3 methods
        class Subscription < ::Anfs::SDK::Tool
          # The result of anfs.subscription.list: a row with the fields created (String, nil), id (String, nil),
          # label (String, nil), service (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            created: nil,
            id: nil,
            label: nil,
            service: nil
          )

          # The browsers this host pushes notifications to
          #
          # Method anfs.subscription.list (anfs subscription list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param service [String, Array<String>] Only the rows whose service matches: globs (--service=GLOBS)
          # @param label [String, Array<String>] Only the rows whose label matches: globs (--label=GLOBS)
          # @param created [String, Array<String>] Only the rows whose created matches: globs (--created=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            id: nil,
            service: nil,
            label: nil,
            created: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "id" => id,
              "service" => service,
              "label" => label,
              "created" => created,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.subscription.list", params, &)
          end

          # Push this host's notifications to a browser
          #
          # Push this host's notifications to a browser: its push subscription (the
          # endpoint, and the keys it encrypts with), as the browser's PushManager
          # gave it. The endpoint is https and at a push service
          # (ANFS_NOTIFY_PUSH_HOSTS); the id is its SHA-256's first 12 hex digits.
          # The same endpoint again replaces its keys. Removed by subscription
          # remove (and by send, once the push service says it is gone)
          #
          # Method anfs.subscription.create (anfs subscription create; aliases: new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param endpoint [String, Numeric] The subscription's endpoint (https, at a push service) (URL)
          # @param p256dh [String, Numeric] Its public key (base64url, the P-256 point) (KEY)
          # @param auth [String, Numeric] Its auth secret (base64url, 16 bytes) (KEY)
          # @param label [String, Numeric] What it is, for the list (Safari on the iPhone) (TEXT)
          # @param dry_run [Boolean] Say what would be kept, and keep nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            endpoint: nil,
            p256dh: nil,
            auth: nil,
            label: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "endpoint" => endpoint,
              "p256dh" => p256dh,
              "auth" => auth,
              "label" => label,
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("anfs.subscription.create", params, &)
          end

          # Stop pushing to a browser
          #
          # Method anfs.subscription.remove (anfs subscription remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be removed, and remove nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] The subscription's id (subscription list) (required; the argument id;
          #   id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            id:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "id" => id
            }
            _call("anfs.subscription.remove", params, &)
          end
        end

        # anfs secret: 5 methods, the groups reader
        class Secret < ::Anfs::SDK::Tool
          # The anfs secret reader commands
          def reader
            @reader ||= Reader.new(@client)
          end

          # Print a secret's value, for a program: nothing else on stdout
          #
          # <org>/<name> is an organisation's secret, read with this host's key;
          # a bare name is your own. The value on stdout, one final newline; why it
          # failed on stderr. Exits 0, 1 not found (or this host is not one of its
          # readers), 64 usage, 69 unavailable (no secrets manager, or the store is
          # not here), 77 locked (no key here, or it waited on a person: stopped
          # after ANFS_SECRETS_TIMEOUT seconds). Never asks: stdin is closed. The
          # answer comes from ANFS_SECRETS_CMD, else the one package that ships
          # ~/.local/lib/anfs.d/<package>/secret
          #
          # Method anfs.secret.get (anfs secret get). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] <org>/<name>, or a bare name (yours) (required; the argument name;
          #   name)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def get(
            name:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "name" => name
            }
            _call("anfs.secret.get", params, &)
          end

          # Run a command with secrets in its environment
          #
          # Each NAME (<org>/<name> or yours) is read as anfs secret get reads it,
          # then CMD runs with it in a variable: its name upper-cased, - as _
          # (rws/github-app-private-key: GITHUB_APP_PRIVATE_KEY), or VAR=NAME. A
          # secret that cannot be read stops it first, with get's exit code;
          # then the exit is CMD's. Only the reads are timed, never CMD
          #
          # Method anfs.secret.exec (anfs secret exec). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric, Array<String, Numeric>] Each secret, or VAR=<name> (required; the
          #   argument name...; name)
          # @param cmd [String, Numeric, Array<String, Numeric>] The command, after -- (the argument [cmd...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def exec(
            name:,
            yes: nil,
            cmd: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "name" => name,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("anfs.secret.exec", params, &)
          end

          # Print an organisation's secrets of these names, for a program
          #
          # For each NAME the organisation's store holds and this host can read:
          # NAME=value and a NUL byte on stdout, in the order asked; a name it does
          # not hold is left out. One call for several names: what a command's
          # wrapper asks before the command starts. The organisation is
          # --organization, else the active space's (ANFS_SPACE's first segment).
          # Exits 0 (one or more), 1 none of them here (the organisation keeps no
          # secrets on this host, holds none of them, or this host is not one of its
          # readers), 64 usage, 69 unavailable, 77 locked. Never asks: stdin is
          # closed, and it stops after ANFS_SECRETS_TIMEOUT seconds
          #
          # Method anfs.secret.export (anfs secret export). Grant: terminal (it needs a person at a terminal:
          # raises NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param organization [String, Numeric] The organisation (default: the active space's) (organization)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric, Array<String, Numeric>] Each secret's name in the organisation
          #   (GH_TOKEN) (required; the argument name...; name)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def export(
            name:,
            organization: nil,
            yes: nil,
            &
          )
            params = {
              "organization" => organization,
              "yes" => yes,
              "name" => name
            }
            _call("anfs.secret.export", params, &)
          end

          # Set a secret: the value from stdin, or a hidden prompt
          #
          # The value is read from stdin when it is piped, else from a hidden prompt
          # at a terminal (asked twice): never an argument, never echoed, never
          # logged. An organisation's secret is encrypted to its readers (anfs
          # secret reader list), its file in the organisation's source: --commit
          # commits it there. Exits as get does
          #
          # Method anfs.secret.update (anfs secret update; aliases: set). Grant: terminal (it needs a person at
          # a terminal: raises NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param commit [Boolean] Commit the organisation's secrets file in its source
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] <org>/<name>, or a bare name (yours) (required; the argument name;
          #   name)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            name:,
            commit: nil,
            yes: nil,
            &
          )
            params = {
              "commit" => commit,
              "yes" => yes,
              "name" => name
            }
            _call("anfs.secret.update", params, &)
          end

          # This host's key and an organisation's secrets file, each when missing
          #
          # What a host needs once for an organisation's secrets: its own key (the
          # private half stays on this host), and the organisation's secrets file in
          # its source, this host its first reader. Either there already: kept.
          # Run by a machine's first setup and its join to a fleet; --commit commits
          # the file in the organisation's source
          #
          # Method anfs.secret.setup (anfs secret setup). Grant: terminal (it needs a person at a terminal:
          # raises NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param commit [Boolean] Commit the organisation's secrets file in its source
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param org [String, Numeric] (required; the argument org)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def setup(
            org:,
            commit: nil,
            yes: nil,
            &
          )
            params = {
              "commit" => commit,
              "yes" => yes,
              "org" => org
            }
            _call("anfs.secret.setup", params, &)
          end

          # anfs secret reader: 3 methods
          class Reader < ::Anfs::SDK::Tool
            # The result of anfs.secret.reader.list: a row with the fields current (String, nil), host (String,
            # nil), key (String, nil).
            ListResult = ::Anfs::SDK::Result.define(
              current: nil,
              host: nil,
              key: nil
            )

            # The hosts that can read an organisation's secrets
            #
            # Method anfs.secret.reader.list (anfs secret reader list; aliases: ls). Grant: terminal (it needs a
            # person at a terminal: raises NeedsTerminal).
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param host [String, Array<String>] Only the rows whose host matches: globs (--host=GLOBS)
            # @param key [String, Array<String>] Only the rows whose key matches: globs (--key=GLOBS)
            # @param current [String, Array<String>] Only the rows whose current matches: globs (--current=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param org [String, Numeric] (required; the argument org)
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              org:,
              yes: nil,
              host: nil,
              key: nil,
              current: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              &
            )
              params = {
                "yes" => yes,
                "host" => host,
                "key" => key,
                "current" => current,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "org" => org
              }
              _call("anfs.secret.reader.list", params, &)
            end

            # Let a host read an organisation's secrets; re-encrypt them
            #
            # HOST is this host (none given, or its name), or a host's public key
            # (age1..., the host's anfs secret's key show) with --name. The first reader
            # makes the organisation's secrets file. Every secret is encrypted again to
            # the readers, so this host must be one, when there are secrets; --commit
            # commits the file in the organisation's source
            #
            # Method anfs.secret.reader.add (anfs secret reader add). Grant: terminal (it needs a person at a
            # terminal: raises NeedsTerminal).
            # Experimental: it may change or go in any release.
            #
            # @param name [String, Numeric] The reader's name (another host's) (NAME)
            # @param commit [Boolean] Commit the organisation's secrets file in its source
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param org [String, Numeric] (required; the argument org)
            # @param host [String, Numeric] This host, its name, or another host's public key (the argument
            #   [host])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def add(
              org:,
              name: nil,
              commit: nil,
              yes: nil,
              host: nil,
              &
            )
              params = {
                "name" => name,
                "commit" => commit,
                "yes" => yes,
                "org" => org,
                "host" => host
              }
              _call("anfs.secret.reader.add", params, &)
            end

            # Stop a host reading an organisation's secrets; re-encrypt them
            #
            # Every secret is encrypted again to the readers left; the last reader stays.
            # What the host read before is not taken back (git keeps the old file):
            # change those secrets' values too
            #
            # Method anfs.secret.reader.remove (anfs secret reader remove; aliases: rm). Grant: terminal (it needs
            # a person at a terminal: raises NeedsTerminal).
            # Experimental: it may change or go in any release.
            #
            # @param commit [Boolean] Commit the organisation's secrets file in its source
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param org [String, Numeric] (required; the argument org)
            # @param reader [String, Numeric] Its name, or its public key (required; the argument reader)
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def remove(
              org:,
              reader:,
              commit: nil,
              yes: nil,
              &
            )
              params = {
                "commit" => commit,
                "yes" => yes,
                "org" => org,
                "reader" => reader
              }
              _call("anfs.secret.reader.remove", params, &)
            end
          end
        end

        # anfs updates: 2 methods
        class Updates < ::Anfs::SDK::Tool
          # The result of anfs.updates.show: the object with the fields available (String, nil), check (String,
          # nil), checked (String, nil), development (Boolean, nil), download (Boolean, nil), host (String,
          # nil), install (String, nil), last (String, nil), last_at (String, nil), layers (Hash), leaves_main
          # (Boolean, nil), notify (Boolean, nil), put_off (Numeric, nil), ready (Numeric, nil), ref (String,
          # nil), scheduled (String, nil), version (String, nil), window (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            available: nil,
            check: nil,
            checked: nil,
            development: nil,
            download: nil,
            host: nil,
            install: nil,
            last: nil,
            last_at: nil,
            layers: nil,
            leaves_main: nil,
            notify: nil,
            put_off: nil,
            ready: nil,
            ref: nil,
            scheduled: nil,
            version: nil,
            window: nil
          )

          # The host's update settings, each value with its layer
          #
          # The host's update settings, machine.yml's updates: merged over core's
          # defaults, each value with the layer it comes from; then the last check,
          # the upgrade scheduled (and how often a busy host put it off) and the
          # last upgrade; version is the anfs running, available the release the
          # last check found newer (empty: none)
          #
          # Method anfs.updates.show (anfs updates show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("anfs.updates.show", params, &)
          end

          # Set the host's update settings in machine.yml
          #
          # Each KEY=VALUE is checked first (none is written when one is not valid),
          # then written into machine.yml's updates:; KEY= takes it off, its default
          # again. The keys: check (never, hourly, daily, weekly or a schedule),
          # download (true or false), install (ask, or tonight: a new set is
          # scheduled for the window, never installed at once), window (HH:MM, two
          # hours, or HH:MM-HH:MM), notify (true or false), development (true: the
          # core source follows its default branch, main; false: it stays where it
          # is until a release's tag is newer, then follows tags). Homebrew's anfs
          # follows releases: development is not its to set. -n prints the rows and
          # changes nothing
          #
          # Method anfs.updates.update (anfs updates update; aliases: set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] The rows: each key, its value now and the new one; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] KEY=VALUE, or KEY= for the default
          #   (required; the argument assignment...; assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            assignment:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "assignment" => assignment
            }
            _call("anfs.updates.update", params, &)
          end
        end

        # anfs event: 3 methods
        class Event < ::Anfs::SDK::Tool
          # The result of anfs.event.list: a row with the fields actor (String, nil), by (String, nil), domain
          # (String, nil), event (String, nil), host (String, nil), severity (String, nil), source (String,
          # nil), space (String, nil), subject (String, nil), type (Array<String>).
          ListResult = ::Anfs::SDK::Result.define(
            actor: nil,
            by: nil,
            domain: nil,
            event: nil,
            host: nil,
            severity: nil,
            source: nil,
            space: nil,
            subject: nil,
            type: :array
          )

          # The result of anfs.event.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # The event log's events, oldest first
          #
          # The events of every space and the machine scope (no SPEC, or --all), or the
          # spaces SPEC names (resolved by wsm: an id is that space, x/ the subtree), oldest first: EVENT (time,
          # type), SUBJECT,
          # SPACE, BY, and HOST (where it was written) when the events shown come
          # from more than one host (a bus joining hosts). -f keeps printing new ones; -f --once ends at the
          # first match (how an agent waits: wsm event ls -f --once
          # --type run.completed --subject <run id>). The list flags filter
          # them: --type (short, package.*, or full, io.anfs.package.*), --domain
          # (the type without its verb: package, source), --severity (debug,
          # info, warn, error; warn+ is warn and above), --subject, --space,
          # --source, --by (who acted), --actor, --host; --json is
          # the lines as stored. An event with no severity has its verb's:
          # failed, refused and denied are error, the rest info. A page is by
          # id (--limit N, then --after a page's next_cursor or --offset N;
          # --json: {rows, total, offset, next_cursor}): ids, not log positions, so a line that arrives late
          # with an older id is not on a later page; to resume without a gap,
          # use --cursor FILE
          #
          # Method anfs.event.list (anfs event list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)
          #   (WHEN)
          # @param cursor [String, Numeric] Read from the log positions FILE holds (from the ends of the current
          #   files when it does not exist yet), in log order, and save the positions reached into it: resumes
          #   exactly, whatever the ids (FILE)
          # @param follow [Boolean] Keep printing new events as they are appended
          # @param once [Boolean] With -f, print the first match and exit 0
          # @param all [Boolean] Every space and the machine scope (what no SPEC means)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param event [String, Array<String>] Only the rows whose event matches: globs (--event=GLOBS)
          # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param host [String, Array<String>] Only the rows whose host matches: globs (--host=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param actor [String, Array<String>] Only the rows whose actor matches: globs (--actor=GLOBS)
          # @param domain [String, Array<String>] Only the rows whose domain matches: globs (--domain=GLOBS)
          # @param severity [String, Array<String>] Only the rows whose severity matches: globs
          #   (--severity=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric, Array<String, Numeric>] (the argument [spec...]; spec)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            since: nil,
            cursor: nil,
            follow: nil,
            once: nil,
            all: nil,
            yes: nil,
            event: nil,
            subject: nil,
            space: nil,
            by: nil,
            host: nil,
            type: nil,
            actor: nil,
            domain: nil,
            severity: nil,
            source: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "since" => since,
              "cursor" => cursor,
              "follow" => follow,
              "once" => once,
              "all" => all,
              "yes" => yes,
              "event" => event,
              "subject" => subject,
              "space" => space,
              "by" => by,
              "host" => host,
              "type" => type,
              "actor" => actor,
              "domain" => domain,
              "severity" => severity,
              "source" => source,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("anfs.event.list", params, &)
          end

          # One event, by its id: the line as it is stored
          #
          # One event of every space and the machine scope (no SPEC, or --all), or the
          # spaces SPEC names (resolved by wsm: an id is that space, x/ the subtree), by its id (event ls
          # --json's id): the line as
          # the log stores it (a CloudEvent), --json or not; 69 when no event has
          # it
          #
          # Method anfs.event.show (anfs event show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param event [String, Numeric] its id (required; the argument event; event)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            event:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "event" => event
            }
            _call("anfs.event.show", params, &)
          end

          # The event log against the event spec, through anfsd validate
          #
          # The event log of every space and the machine scope (no argument), of the
          # spaces SPEC names (resolved by wsm), or the FILEs given (- is stdin),
          # every month file, the recorder's .bus.jsonl too, against the event spec
          # (anfs-io/events: SPEC.md). anfsd validate is the engine (anfs/anfsd): a
          # row an invalid line (its file and line), noncanonical a warning (valid,
          # not the spool's form); a file with none, an ok row.
          #
          # Method anfs.event.validate (anfs event validate). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param staged [Boolean] Those the index changes, as staged
          # @param at [String, Numeric] As commit rev holds them (a tag, a branch, a sha) (rev)
          # @param repo [String, Numeric] --staged's and --at's repository (default: the current directory)
          #   (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec_or_file [String, Numeric, Array<String, Numeric>] A space (its id, x/ its subtree: wsm),
          #   or a file (- is stdin) (the argument [spec-or-file...])
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            staged: nil,
            at: nil,
            repo: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec_or_file: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "staged" => staged,
              "at" => at,
              "repo" => repo,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec_or_file" => spec_or_file
            }
            _call("anfs.event.validate", params, &)
          end
        end

        # anfs config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of anfs.config.list: a row with the fields class_ (String, nil; on the wire: class),
          # default (String, nil), file (String, nil), from (String, nil), name (String, nil), tool (String,
          # nil), value (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            class_: nil,
            default: nil,
            file: nil,
            from: nil,
            name: nil,
            tool: nil,
            value: nil
          )

          # The result of anfs.config.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # Every setting: its value and where it is from
          #
          # Every setting: its value and where it is from (env, local, shipped,
          # default)
          #
          # Method anfs.config.list (anfs config list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param export [Boolean] As export lines for eval (what is from the environment left out)
          # @param all [Boolean] Every public variable of every installed tool's, with CLASS (setting, path,
          #   context)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param class [String, Array<String>] Only the rows whose class matches: globs (--class=GLOBS)
          # @param default [String, Array<String>] Only the rows whose default matches: globs (--default=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            export: nil,
            all: nil,
            yes: nil,
            name: nil,
            value: nil,
            from: nil,
            tool: nil,
            file: nil,
            class: nil,
            default: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "export" => export,
              "all" => all,
              "yes" => yes,
              "name" => name,
              "value" => value,
              "from" => from,
              "tool" => tool,
              "file" => file,
              "class" => binding.local_variable_get(:class),
              "default" => default,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method anfs.config.show (anfs config show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting; setting)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            setting:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "setting" => setting
            }
            _call("anfs.config.show", params, &)
          end

          # Set settings in anfs.local.env (NAME=VALUE)
          #
          # Method anfs.config.update (anfs config update; aliases: set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be set, and where; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...;
          #   assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            assignment:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "assignment" => assignment
            }
            _call("anfs.config.update", params, &)
          end

          # Take settings out of anfs.local.env
          #
          # Method anfs.config.remove (anfs config remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be taken out; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...;
          #   setting)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            setting:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "setting" => setting
            }
            _call("anfs.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method anfs.config.validate (anfs config validate). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.config.validate", params, &)
          end
        end

        # anfs git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The anfs git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of anfs.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of anfs.git.status: a row with the fields files (Array<String>), record (String, nil),
          # status (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            files: :array,
            record: nil,
            status: nil
          )

          # The records a range changed, and what each needs
          #
          # What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
          # in the files its kinds declare: each record, its status and what it
          # needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
          # branch...HEAD.
          #
          # Method anfs.git.diff (anfs git diff). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
          # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param range [String, Numeric] (the argument [range])
          # @return [Array<DiffResult>, Anfs::SDK::Page] a row each: the fields are DiffResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def diff(
            repo: nil,
            yes: nil,
            record: nil,
            status: nil,
            note: nil,
            files: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            range: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "record" => record,
              "status" => status,
              "note" => note,
              "files" => files,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "range" => range
            }
            _call("anfs.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method anfs.git.status (anfs git status). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def status(
            repo: nil,
            yes: nil,
            record: nil,
            status: nil,
            files: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "record" => record,
              "status" => status,
              "files" => files,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method anfs.git.check (anfs git check). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
          # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            git_hook:,
            repo: nil,
            yes: nil,
            arg: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "git_hook" => git_hook,
              "arg" => arg
            }
            _call("anfs.git.check", params, &)
          end

          # anfs git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of anfs.git.history.list: a row with the fields author (String, nil), commit (String,
            # nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String, nil), subject
            # (String, nil), time (Numeric, nil), trailers (Hash, nil).
            ListResult = ::Anfs::SDK::Result.define(
              author: nil,
              commit: nil,
              date: nil,
              files: :array,
              records: :array,
              sha: nil,
              subject: nil,
              time: nil,
              trailers: nil
            )

            # The result of anfs.git.history.show: the object with the fields author (String, nil), body (String,
            # nil), commit (String, nil), date (String, nil), files (Array<String>), records (Array<Hash>), sha
            # (String, nil), subject (String, nil), trailers (Hash).
            #
            # ShowResult::RecordsItem: record (String, nil), status (String, nil), summary (String, nil).
            ShowResult = ::Anfs::SDK::Result.define(
              author: nil,
              body: nil,
              commit: nil,
              date: nil,
              files: :array,
              records: ::Anfs::SDK::Result.many(
                record: nil,
                status: nil,
                summary: nil
              ),
              sha: nil,
              subject: nil,
              trailers: nil
            )

            # The commits that touched its records, newest first
            #
            # The commits (no merges) that changed the files its kinds declare (their
            # files:, else a resource's folder), in the repository: COMMIT DATE BY
            # SUBJECT RECORDS, the records each changed. NAME: only that record's.
            # --rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
            # KEY[=VALUE]: only commits with that trailer (any value, or that one);
            # given again, every one. --since and --until: git's times (2026-12-01,
            # "2 weeks ago", @<epoch>). --json also: sha, time, trailers (an object:
            # each key's values), files.
            #
            # Method anfs.git.history.list (anfs git history list; aliases: ls). Grant: read.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
            # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
            #   KEY=VALUE (key; repeatable)
            # @param since [String, Numeric] Made at or after it (time)
            # @param until [String, Numeric] Made before it (time)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
            # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
            # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
            # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
            # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
            # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
            # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
            # @param trailers [String, Array<String>] Only the rows whose trailers matches: globs
            #   (--trailers=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param name [String, Numeric] (the argument [name]; name)
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              repo: nil,
              rev: nil,
              trailer: nil,
              since: nil,
              until: nil,
              yes: nil,
              commit: nil,
              date: nil,
              author: nil,
              subject: nil,
              records: nil,
              sha: nil,
              time: nil,
              trailers: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              name: nil,
              &
            )
              params = {
                "repo" => repo,
                "rev" => rev,
                "trailer" => trailer && Array(trailer),
                "since" => since,
                "until" => binding.local_variable_get(:until),
                "yes" => yes,
                "commit" => commit,
                "date" => date,
                "author" => author,
                "subject" => subject,
                "records" => records,
                "sha" => sha,
                "time" => time,
                "trailers" => trailers,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "name" => name
              }
              _call("anfs.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method anfs.git.history.show (anfs git history show). Grant: read.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param commit [String, Numeric] (required; the argument commit)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              commit:,
              repo: nil,
              yes: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "commit" => commit
              }
              _call("anfs.git.history.show", params, &)
            end
          end
        end

        # anfs installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of anfs.installation.validate: a row with the fields detail (String, nil), field (String,
          # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
          # (String, nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # What it put on this machine, against its records
          #
          # What it put on this machine (links, files, records), against what it
          # recorded, read-only: those of the names given, or all.
          #
          # Method anfs.installation.validate (anfs installation validate). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param name [String, Numeric, Array<String, Numeric>] (the argument [name...]; name)
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            name: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "name" => name
            }
            _call("anfs.installation.validate", params, &)
          end
        end

        # the bus: NATS with JetStream and anfsd, as services of yours
        #
        # The tool anfs bus (anfs/anfsd). anfs bus: 8 methods, the groups route, git, config.
        class Bus < ::Anfs::SDK::Tool
          # The anfs bus route commands
          def route
            @route ||= Route.new(@client)
          end

          # The anfs bus git commands
          def git
            @git ||= Git.new(@client)
          end

          # The anfs bus config commands
          def config
            @config ||= Config.new(@client)
          end

          # The result of anfs.bus.status: a row with the fields detail (String, nil), pid (String, nil), role
          # (String, nil), service (String, nil), status (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            detail: nil,
            pid: nil,
            role: nil,
            service: nil,
            status: nil
          )

          # Each part of the bus and whether it is ok
          #
          # Each part of the bus: nats, jetstream (the stream ANFS), anfsd, dsmd
          # (with anfs/dsmd installed: its socket), the shipper's lag, the recorder (direct publishes into the
          # log), dispatch (rules, runs), the harnesses the rules use, podman
          # when pcm is installed (its events followed), notify (OS notifications), linger on Linux, the inbox
          # (what waits on you), and a
          # post-merge row per source (the suite on main after it moved: running, the last result); exit 1
          # when one is not ok (podman off or away, notify off or unavailable, a failed post-merge suite, and
          # items
          # waiting, are not failures; only the rows shown count: anfs bus status nats). Service
          # names alone read only their rows (anfs bus status anfsd nats: fast). --json adds pid
          # (anfsd's row: its pid while it runs) and role (nats's row: this host's part on the
          # bus, hub, leaf or alone)
          #
          # Method anfs.bus.status (anfs bus status). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Array<String>] Only the rows whose service matches: globs (--service=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param pid [String, Array<String>] Only the rows whose pid matches: globs (--pid=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def status(
            yes: nil,
            service: nil,
            status: nil,
            detail: nil,
            pid: nil,
            role: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service,
              "status" => status,
              "detail" => detail,
              "pid" => pid,
              "role" => role,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.bus.status", params, &)
          end

          # Start NATS and anfsd, or the one named
          #
          # Start NATS and anfsd, or the one named: a row each (one running is
          # kept as it is). -n prints the plan and changes nothing
          #
          # Method anfs.bus.up (anfs bus up). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each service and whether it starts; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service]; service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            dry_run: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.bus.up", params, &)
          end

          # Stop anfsd and NATS, or the one named
          #
          # Stop anfsd and NATS, or the one named (they start again at the next
          # login): a row each. -n prints the plan and changes nothing
          #
          # Method anfs.bus.down (anfs bus down). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each service it stops; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service]; service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            dry_run: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.bus.down", params, &)
          end

          # Write the service again and restart it
          #
          # Write the service again and restart it (nats: server.conf from nats.env
          # first; anfsd: ANFS_ANFSD_BIN or the release), both when none is named. -n
          # prints the plan and changes nothing
          #
          # Method anfs.bus.restart (anfs bus restart). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each service it writes and restarts; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service]; service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def restart(
            dry_run: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.bus.restart", params, &)
          end

          # Ask anfsd to read the dispatch rules again; nats: settings and joins
          #
          # anfsd (the default): SIGHUP, it reads the dispatch rules again. nats:
          # server.conf rendered from nats.env and the device joins (anfs/dvm: dvm
          # approve and revoke run it), then SIGHUP to NATS, which takes it without
          # dropping a connection; anfsd is restarted when link.env changed (the
          # sources and hubs it reads at its start). -n prints the plan and changes
          # nothing
          #
          # Method anfs.bus.reload (anfs bus reload). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the service it asks to read again; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service]; service)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reload(
            dry_run: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.bus.reload", params, &)
          end

          # The services' log: the files (macOS) or the journal (Linux)
          #
          # Method anfs.bus.logs (anfs bus logs). Grant: read, write with follow. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep printing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service]; service)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            follow: nil,
            yes: nil,
            service: nil,
            &
          )
            params = {
              "follow" => follow,
              "yes" => yes,
              "service" => service
            }
            _call("anfs.bus.logs", params, &)
          end

          # Try a notification through the running anfsd
          #
          # Try a notification through the running anfsd: a bus.tested event in
          # the machine scope goes through the shipper, the stream and anfsd's notify
          # sink to anfs notification send, whatever the spaces' rules turn on. It waits for
          # what came of it: sent (exit 0), or dropped or failed and why (exit 1).
          # On a leaf the hub tells you: it is published, not waited for
          #
          # Method anfs.bus.test (anfs bus test). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param wait [String, Numeric] How long to wait for anfsd (default 30) (SECONDS)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def test(
            wait: nil,
            yes: nil,
            &
          )
            params = {
              "wait" => wait,
              "yes" => yes
            }
            _call("anfs.bus.test", params, &)
          end

          # The nats CLI as the admin user: anfs bus nats -- stream info ANFS
          #
          # Method anfs.bus.nats (anfs bus nats). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param args [String, Numeric, Array<String, Numeric>] (required; the argument args...)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def nats(
            args:,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "args" => args,
              "passthrough" => passthrough
            }
            _call("anfs.bus.nats", params, &)
          end

          # anfs bus route: 1 method
          class Route < ::Anfs::SDK::Tool
            # The result of anfs.bus.route.list: a row with the fields notify (String, nil), on (String, nil),
            # reason (String, nil), route (String, nil), space (String, nil), space_id (String, nil), status
            # (String, nil).
            ListResult = ::Anfs::SDK::Result.define(
              notify: nil,
              on: nil,
              reason: nil,
              route: nil,
              space: nil,
              space_id: nil,
              status: nil
            )

            # The notify routes of the installed spaces (space.yml's anfsd.routes)
            #
            # The notify routes of the installed spaces, anfsd's own (space.yml's
            # anfsd.routes: - {on: <event>, notify: person}): which events the person is
            # told of. ROUTE STATUS SPACE ON (ok, disabled, invalid; the reason in --json). The routes that wake a
            # coordinator are agm's: agm route list
            #
            # Method anfs.bus.route.list (anfs bus route list; aliases: ls). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param route [String, Array<String>] Only the rows whose route matches: globs (--route=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
            # @param on [String, Array<String>] Only the rows whose on matches: globs (--on=GLOBS)
            # @param notify [String, Array<String>] Only the rows whose notify matches: globs (--notify=GLOBS)
            # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
            # @param space_id [String, Array<String>] Only the rows whose space_id matches: globs
            #   (--space_id=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              yes: nil,
              route: nil,
              status: nil,
              space: nil,
              on: nil,
              notify: nil,
              reason: nil,
              space_id: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "yes" => yes,
                "route" => route,
                "status" => status,
                "space" => space,
                "on" => on,
                "notify" => notify,
                "reason" => reason,
                "space_id" => space_id,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.bus.route.list", params, &)
            end
          end

          # anfs bus git: 3 methods, the groups history
          class Git < ::Anfs::SDK::Tool
            # The anfs bus git history commands
            def history
              @history ||= History.new(@client)
            end

            # The result of anfs.bus.git.diff: a row with the fields files (Numeric, nil), note (String, nil),
            # record (String, nil), status (String, nil).
            DiffResult = ::Anfs::SDK::Result.define(
              files: nil,
              note: nil,
              record: nil,
              status: nil
            )

            # The result of anfs.bus.git.status: a row with the fields files (Array<String>), record (String,
            # nil), status (String, nil).
            StatusResult = ::Anfs::SDK::Result.define(
              files: :array,
              record: nil,
              status: nil
            )

            # The records a range changed, and what each needs
            #
            # What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
            # in the files its kinds declare: each record, its status and what it
            # needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
            # branch...HEAD.
            #
            # Method anfs.bus.git.diff (anfs bus git diff). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>, Anfs::SDK::Page] a row each: the fields are DiffResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def diff(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              note: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              range: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "note" => note,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "range" => range
              }
              _call("anfs.bus.git.diff", params, &)
            end

            # Its records with uncommitted changes
            #
            # Each record whose files have changes not committed, staged or not, or are
            # new: STATUS changed, new or removed; --json also its files.
            #
            # Method anfs.bus.git.status (anfs bus git status). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def status(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.bus.git.status", params, &)
            end

            # Its checks at a git hook: pre-commit, commit-msg, pre-push
            #
            # What it checks of a commit or a push being made, as the hook runner
            # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
            # the message's file). Most tools have none: nothing, exit 0. 1: refused.
            #
            # Method anfs.bus.git.check (anfs bus git check). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              git_hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "git_hook" => git_hook,
                "arg" => arg
              }
              _call("anfs.bus.git.check", params, &)
            end

            # anfs bus git history: 2 methods
            class History < ::Anfs::SDK::Tool
              # The result of anfs.bus.git.history.list: a row with the fields author (String, nil), commit (String,
              # nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String, nil), subject
              # (String, nil), time (Numeric, nil), trailers (Hash, nil).
              ListResult = ::Anfs::SDK::Result.define(
                author: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: :array,
                sha: nil,
                subject: nil,
                time: nil,
                trailers: nil
              )

              # The result of anfs.bus.git.history.show: the object with the fields author (String, nil), body
              # (String, nil), commit (String, nil), date (String, nil), files (Array<String>), records
              # (Array<Hash>), sha (String, nil), subject (String, nil), trailers (Hash).
              #
              # ShowResult::RecordsItem: record (String, nil), status (String, nil), summary (String, nil).
              ShowResult = ::Anfs::SDK::Result.define(
                author: nil,
                body: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: ::Anfs::SDK::Result.many(
                  record: nil,
                  status: nil,
                  summary: nil
                ),
                sha: nil,
                subject: nil,
                trailers: nil
              )

              # The commits that touched its records, newest first
              #
              # The commits (no merges) that changed the files its kinds declare (their
              # files:, else a resource's folder), in the repository: COMMIT DATE BY
              # SUBJECT RECORDS, the records each changed. NAME: only that record's.
              # --rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
              # KEY[=VALUE]: only commits with that trailer (any value, or that one);
              # given again, every one. --since and --until: git's times (2026-12-01,
              # "2 weeks ago", @<epoch>). --json also: sha, time, trailers (an object:
              # each key's values), files.
              #
              # Method anfs.bus.git.history.list (anfs bus git history list; aliases: ls). Grant: read. Package:
              # anfs/anfsd.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
              # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
              #   KEY=VALUE (key; repeatable)
              # @param since [String, Numeric] Made at or after it (time)
              # @param until [String, Numeric] Made before it (time)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
              # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
              # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
              # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
              # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
              # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
              # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
              # @param trailers [String, Array<String>] Only the rows whose trailers matches: globs
              #   (--trailers=GLOBS)
              # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
              # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
              # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
              # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
              #   result is then {rows, total, offset, next_cursor}
              # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
              # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
              #   not with after)
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
              # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def list(
                repo: nil,
                rev: nil,
                trailer: nil,
                since: nil,
                until: nil,
                yes: nil,
                commit: nil,
                date: nil,
                author: nil,
                subject: nil,
                records: nil,
                sha: nil,
                time: nil,
                trailers: nil,
                files: nil,
                sort: nil,
                columns: nil,
                limit: nil,
                after: nil,
                offset: nil,
                name: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "rev" => rev,
                  "trailer" => trailer && Array(trailer),
                  "since" => since,
                  "until" => binding.local_variable_get(:until),
                  "yes" => yes,
                  "commit" => commit,
                  "date" => date,
                  "author" => author,
                  "subject" => subject,
                  "records" => records,
                  "sha" => sha,
                  "time" => time,
                  "trailers" => trailers,
                  "files" => files,
                  "sort" => sort,
                  "columns" => columns,
                  "limit" => limit,
                  "after" => after,
                  "offset" => offset,
                  "name" => name
                }
                _call("anfs.bus.git.history.list", params, &)
              end

              # One commit as its records: what it changed of each
              #
              # The commit's subject, body and trailers, then each of its records it
              # changed: its status (added, changed, removed) and a summary.
              #
              # Method anfs.bus.git.history.show (anfs bus git history show). Grant: read. Package: anfs/anfsd.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Numeric] (required; the argument commit)
              # @return [ShowResult] a frozen Data: the fields are ShowResult's
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def show(
                commit:,
                repo: nil,
                yes: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "yes" => yes,
                  "commit" => commit
                }
                _call("anfs.bus.git.history.show", params, &)
              end
            end
          end

          # anfs bus config: 1 method
          class Config < ::Anfs::SDK::Tool
            # The result of anfs.bus.config.validate: a row with the fields detail (String, nil), field (String,
            # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
            # (String, nil), thing (String, nil), tool (String, nil).
            ValidateResult = ::Anfs::SDK::Result.define(
              detail: nil,
              field: nil,
              file: nil,
              fix: nil,
              line: nil,
              rule: nil,
              status: nil,
              thing: nil,
              tool: nil
            )

            # Its settings: each one declared; what the environment overrides
            #
            # Its settings: a name its local file or the environment sets that it does
            # not declare (a typo, a setting gone), and a setting the environment
            # overrides. Never a value.
            #
            # Method anfs.bus.config.validate (anfs bus config validate). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param all [Boolean] Every row, the ok ones too
            # @param strict [Boolean] A warning fails too (exit 1)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
            # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
            # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
            # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
            # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
            # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
            # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def validate(
              all: nil,
              strict: nil,
              yes: nil,
              thing: nil,
              rule: nil,
              status: nil,
              detail: nil,
              file: nil,
              line: nil,
              field: nil,
              fix: nil,
              tool: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "all" => all,
                "strict" => strict,
                "yes" => yes,
                "thing" => thing,
                "rule" => rule,
                "status" => status,
                "detail" => detail,
                "file" => file,
                "line" => line,
                "field" => field,
                "fix" => fix,
                "tool" => tool,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.bus.config.validate", params, &)
            end
          end
        end

        # callbacks: who listens to which tool's, with which handler
        #
        # The tool anfs callback (anfs/tool). anfs callback: 1 method, the groups git, config.
        class Callback < ::Anfs::SDK::Tool
          # The anfs callback git commands
          def git
            @git ||= Git.new(@client)
          end

          # The anfs callback config commands
          def config
            @config ||= Config.new(@client)
          end

          # The result of anfs.callback.list: a row with the fields handler (String, nil), listener (String,
          # nil), on (String, nil), status (String, nil), tool (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            handler: nil,
            listener: nil,
            on: nil,
            status: nil,
            tool: nil
          )

          # Who listens to which tool's callbacks
          #
          # Who listens to which tool's callbacks (ppm invokes
          # package.installed and package.removed, wsm space.installed
          # and space.removed): tool, listener, ok or stale, handler,
          # the callbacks it hears (-: every one)
          #
          # Method anfs.callback.list (anfs callback list; aliases: ls). Grant: read. Package: anfs/tool.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param listener [String, Array<String>] Only the rows whose listener matches: globs
          #   (--listener=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param handler [String, Array<String>] Only the rows whose handler matches: globs (--handler=GLOBS)
          # @param on [String, Array<String>] Only the rows whose on matches: globs (--on=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            tool: nil,
            listener: nil,
            status: nil,
            handler: nil,
            on: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "tool" => tool,
              "listener" => listener,
              "status" => status,
              "handler" => handler,
              "on" => on,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("anfs.callback.list", params, &)
          end

          # anfs callback git: 3 methods, the groups history
          class Git < ::Anfs::SDK::Tool
            # The anfs callback git history commands
            def history
              @history ||= History.new(@client)
            end

            # The result of anfs.callback.git.diff: a row with the fields files (Numeric, nil), note (String,
            # nil), record (String, nil), status (String, nil).
            DiffResult = ::Anfs::SDK::Result.define(
              files: nil,
              note: nil,
              record: nil,
              status: nil
            )

            # The result of anfs.callback.git.status: a row with the fields files (Array<String>), record (String,
            # nil), status (String, nil).
            StatusResult = ::Anfs::SDK::Result.define(
              files: :array,
              record: nil,
              status: nil
            )

            # The records a range changed, and what each needs
            #
            # What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
            # in the files its kinds declare: each record, its status and what it
            # needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
            # branch...HEAD.
            #
            # Method anfs.callback.git.diff (anfs callback git diff). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>, Anfs::SDK::Page] a row each: the fields are DiffResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def diff(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              note: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              range: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "note" => note,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "range" => range
              }
              _call("anfs.callback.git.diff", params, &)
            end

            # Its records with uncommitted changes
            #
            # Each record whose files have changes not committed, staged or not, or are
            # new: STATUS changed, new or removed; --json also its files.
            #
            # Method anfs.callback.git.status (anfs callback git status). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def status(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.callback.git.status", params, &)
            end

            # Its checks at a git hook: pre-commit, commit-msg, pre-push
            #
            # What it checks of a commit or a push being made, as the hook runner
            # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
            # the message's file). Most tools have none: nothing, exit 0. 1: refused.
            #
            # Method anfs.callback.git.check (anfs callback git check). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              git_hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "git_hook" => git_hook,
                "arg" => arg
              }
              _call("anfs.callback.git.check", params, &)
            end

            # anfs callback git history: 2 methods
            class History < ::Anfs::SDK::Tool
              # The result of anfs.callback.git.history.list: a row with the fields author (String, nil), commit
              # (String, nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String,
              # nil), subject (String, nil), time (Numeric, nil), trailers (Hash, nil).
              ListResult = ::Anfs::SDK::Result.define(
                author: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: :array,
                sha: nil,
                subject: nil,
                time: nil,
                trailers: nil
              )

              # The result of anfs.callback.git.history.show: the object with the fields author (String, nil), body
              # (String, nil), commit (String, nil), date (String, nil), files (Array<String>), records
              # (Array<Hash>), sha (String, nil), subject (String, nil), trailers (Hash).
              #
              # ShowResult::RecordsItem: record (String, nil), status (String, nil), summary (String, nil).
              ShowResult = ::Anfs::SDK::Result.define(
                author: nil,
                body: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: ::Anfs::SDK::Result.many(
                  record: nil,
                  status: nil,
                  summary: nil
                ),
                sha: nil,
                subject: nil,
                trailers: nil
              )

              # The commits that touched its records, newest first
              #
              # The commits (no merges) that changed the files its kinds declare (their
              # files:, else a resource's folder), in the repository: COMMIT DATE BY
              # SUBJECT RECORDS, the records each changed. NAME: only that record's.
              # --rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
              # KEY[=VALUE]: only commits with that trailer (any value, or that one);
              # given again, every one. --since and --until: git's times (2026-12-01,
              # "2 weeks ago", @<epoch>). --json also: sha, time, trailers (an object:
              # each key's values), files.
              #
              # Method anfs.callback.git.history.list (anfs callback git history list; aliases: ls). Grant: read.
              # Package: anfs/tool.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
              # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
              #   KEY=VALUE (key; repeatable)
              # @param since [String, Numeric] Made at or after it (time)
              # @param until [String, Numeric] Made before it (time)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
              # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
              # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
              # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
              # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
              # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
              # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
              # @param trailers [String, Array<String>] Only the rows whose trailers matches: globs
              #   (--trailers=GLOBS)
              # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
              # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
              # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
              # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
              #   result is then {rows, total, offset, next_cursor}
              # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
              # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
              #   not with after)
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
              # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def list(
                repo: nil,
                rev: nil,
                trailer: nil,
                since: nil,
                until: nil,
                yes: nil,
                commit: nil,
                date: nil,
                author: nil,
                subject: nil,
                records: nil,
                sha: nil,
                time: nil,
                trailers: nil,
                files: nil,
                sort: nil,
                columns: nil,
                limit: nil,
                after: nil,
                offset: nil,
                name: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "rev" => rev,
                  "trailer" => trailer && Array(trailer),
                  "since" => since,
                  "until" => binding.local_variable_get(:until),
                  "yes" => yes,
                  "commit" => commit,
                  "date" => date,
                  "author" => author,
                  "subject" => subject,
                  "records" => records,
                  "sha" => sha,
                  "time" => time,
                  "trailers" => trailers,
                  "files" => files,
                  "sort" => sort,
                  "columns" => columns,
                  "limit" => limit,
                  "after" => after,
                  "offset" => offset,
                  "name" => name
                }
                _call("anfs.callback.git.history.list", params, &)
              end

              # One commit as its records: what it changed of each
              #
              # The commit's subject, body and trailers, then each of its records it
              # changed: its status (added, changed, removed) and a summary.
              #
              # Method anfs.callback.git.history.show (anfs callback git history show). Grant: read. Package:
              # anfs/tool.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Numeric] (required; the argument commit)
              # @return [ShowResult] a frozen Data: the fields are ShowResult's
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def show(
                commit:,
                repo: nil,
                yes: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "yes" => yes,
                  "commit" => commit
                }
                _call("anfs.callback.git.history.show", params, &)
              end
            end
          end

          # anfs callback config: 1 method
          class Config < ::Anfs::SDK::Tool
            # The result of anfs.callback.config.validate: a row with the fields detail (String, nil), field
            # (String, nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil),
            # status (String, nil), thing (String, nil), tool (String, nil).
            ValidateResult = ::Anfs::SDK::Result.define(
              detail: nil,
              field: nil,
              file: nil,
              fix: nil,
              line: nil,
              rule: nil,
              status: nil,
              thing: nil,
              tool: nil
            )

            # Its settings: each one declared; what the environment overrides
            #
            # Its settings: a name its local file or the environment sets that it does
            # not declare (a typo, a setting gone), and a setting the environment
            # overrides. Never a value.
            #
            # Method anfs.callback.config.validate (anfs callback config validate). Grant: read. Package:
            # anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param all [Boolean] Every row, the ok ones too
            # @param strict [Boolean] A warning fails too (exit 1)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
            # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
            # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
            # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
            # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
            # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
            # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def validate(
              all: nil,
              strict: nil,
              yes: nil,
              thing: nil,
              rule: nil,
              status: nil,
              detail: nil,
              file: nil,
              line: nil,
              field: nil,
              fix: nil,
              tool: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "all" => all,
                "strict" => strict,
                "yes" => yes,
                "thing" => thing,
                "rule" => rule,
                "status" => status,
                "detail" => detail,
                "file" => file,
                "line" => line,
                "field" => field,
                "fix" => fix,
                "tool" => tool,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.callback.config.validate", params, &)
            end
          end
        end

        # tools: write a new one to the standard, and validate them
        #
        # The tool anfs tool (anfs/tool). anfs tool: 2 methods, the groups git, config.
        class Tool < ::Anfs::SDK::Tool
          # The anfs tool git commands
          def git
            @git ||= Git.new(@client)
          end

          # The anfs tool config commands
          def config
            @config ||= Config.new(@client)
          end

          # The result of anfs.tool.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # Write a new tool: a package that installs and passes its tests
          #
          # Write a new tool into a source's packages/<name>/ (the package
          # <org>/<name>): package.yml, the
          # command on core's libraries (a list, show, the config group; with
          # --records install and remove that record who asked, --by), its
          # <name>.env, completion, tests/<name>.bats and a README. It installs and
          # passes its tests as written; replace its example items with what it
          # manages. The anfs-tool skill has the rules. Refuses a package that is
          # there (73). --commit commits it in the source.
          #
          # Method anfs.tool.create (anfs tool create; aliases: new). Grant: write. Package: anfs/tool.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source to write into: its id (rjayroach, anfs/kernel), or a
          #   directory (default: your own) (SOURCE)
          # @param description [String, Numeric] One line, under 80 characters, for package.yml and the help
          #   (TEXT)
          # @param records [Boolean] With install and remove that record who asked (record.sh, --by)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] (required; the argument name)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            name:,
            source: nil,
            description: nil,
            records: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "source" => source,
              "description" => description,
              "records" => records,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "name" => name
            }
            _call("anfs.tool.create", params, &)
          end

          # Packages' tools against the standard: THING RULE STATUS DETAIL
          #
          # Each package's tools against the standard's mechanical rules, each tool
          # run in a temp HOME: package.yml and the description (ppm validate
          # package's rows), the libraries, settings, tests, completion, no Error:
          # lines, the help's levels and widths, the bare help's time, an unknown
          # command, --json, a list in 80 columns, its validate group, no colour
          # piped. ok, fail, warn, skip; exit 1 on a fail (--strict: a warn too).
          #
          # Method anfs.tool.validate (anfs tool validate). Grant: read. Package: anfs/tool.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param package [String, Numeric, Array<String, Numeric>] A package (a name, <org>/<name>, or its
          #   directory) (required; the argument package...)
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            package:,
            all: nil,
            strict: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "package" => package
            }
            _call("anfs.tool.validate", params, &)
          end

          # anfs tool git: 3 methods, the groups history
          class Git < ::Anfs::SDK::Tool
            # The anfs tool git history commands
            def history
              @history ||= History.new(@client)
            end

            # The result of anfs.tool.git.diff: a row with the fields files (Numeric, nil), note (String, nil),
            # record (String, nil), status (String, nil).
            DiffResult = ::Anfs::SDK::Result.define(
              files: nil,
              note: nil,
              record: nil,
              status: nil
            )

            # The result of anfs.tool.git.status: a row with the fields files (Array<String>), record (String,
            # nil), status (String, nil).
            StatusResult = ::Anfs::SDK::Result.define(
              files: :array,
              record: nil,
              status: nil
            )

            # The records a range changed, and what each needs
            #
            # What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
            # in the files its kinds declare: each record, its status and what it
            # needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
            # branch...HEAD.
            #
            # Method anfs.tool.git.diff (anfs tool git diff). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>, Anfs::SDK::Page] a row each: the fields are DiffResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def diff(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              note: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              range: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "note" => note,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "range" => range
              }
              _call("anfs.tool.git.diff", params, &)
            end

            # Its records with uncommitted changes
            #
            # Each record whose files have changes not committed, staged or not, or are
            # new: STATUS changed, new or removed; --json also its files.
            #
            # Method anfs.tool.git.status (anfs tool git status). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def status(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.tool.git.status", params, &)
            end

            # Its checks at a git hook: pre-commit, commit-msg, pre-push
            #
            # What it checks of a commit or a push being made, as the hook runner
            # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
            # the message's file). Most tools have none: nothing, exit 0. 1: refused.
            #
            # Method anfs.tool.git.check (anfs tool git check). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              git_hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "git_hook" => git_hook,
                "arg" => arg
              }
              _call("anfs.tool.git.check", params, &)
            end

            # anfs tool git history: 2 methods
            class History < ::Anfs::SDK::Tool
              # The result of anfs.tool.git.history.list: a row with the fields author (String, nil), commit
              # (String, nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String,
              # nil), subject (String, nil), time (Numeric, nil), trailers (Hash, nil).
              ListResult = ::Anfs::SDK::Result.define(
                author: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: :array,
                sha: nil,
                subject: nil,
                time: nil,
                trailers: nil
              )

              # The result of anfs.tool.git.history.show: the object with the fields author (String, nil), body
              # (String, nil), commit (String, nil), date (String, nil), files (Array<String>), records
              # (Array<Hash>), sha (String, nil), subject (String, nil), trailers (Hash).
              #
              # ShowResult::RecordsItem: record (String, nil), status (String, nil), summary (String, nil).
              ShowResult = ::Anfs::SDK::Result.define(
                author: nil,
                body: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: ::Anfs::SDK::Result.many(
                  record: nil,
                  status: nil,
                  summary: nil
                ),
                sha: nil,
                subject: nil,
                trailers: nil
              )

              # The commits that touched its records, newest first
              #
              # The commits (no merges) that changed the files its kinds declare (their
              # files:, else a resource's folder), in the repository: COMMIT DATE BY
              # SUBJECT RECORDS, the records each changed. NAME: only that record's.
              # --rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
              # KEY[=VALUE]: only commits with that trailer (any value, or that one);
              # given again, every one. --since and --until: git's times (2026-12-01,
              # "2 weeks ago", @<epoch>). --json also: sha, time, trailers (an object:
              # each key's values), files.
              #
              # Method anfs.tool.git.history.list (anfs tool git history list; aliases: ls). Grant: read. Package:
              # anfs/tool.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
              # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
              #   KEY=VALUE (key; repeatable)
              # @param since [String, Numeric] Made at or after it (time)
              # @param until [String, Numeric] Made before it (time)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
              # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
              # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
              # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
              # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
              # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
              # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
              # @param trailers [String, Array<String>] Only the rows whose trailers matches: globs
              #   (--trailers=GLOBS)
              # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
              # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
              # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
              # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
              #   result is then {rows, total, offset, next_cursor}
              # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
              # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
              #   not with after)
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
              # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def list(
                repo: nil,
                rev: nil,
                trailer: nil,
                since: nil,
                until: nil,
                yes: nil,
                commit: nil,
                date: nil,
                author: nil,
                subject: nil,
                records: nil,
                sha: nil,
                time: nil,
                trailers: nil,
                files: nil,
                sort: nil,
                columns: nil,
                limit: nil,
                after: nil,
                offset: nil,
                name: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "rev" => rev,
                  "trailer" => trailer && Array(trailer),
                  "since" => since,
                  "until" => binding.local_variable_get(:until),
                  "yes" => yes,
                  "commit" => commit,
                  "date" => date,
                  "author" => author,
                  "subject" => subject,
                  "records" => records,
                  "sha" => sha,
                  "time" => time,
                  "trailers" => trailers,
                  "files" => files,
                  "sort" => sort,
                  "columns" => columns,
                  "limit" => limit,
                  "after" => after,
                  "offset" => offset,
                  "name" => name
                }
                _call("anfs.tool.git.history.list", params, &)
              end

              # One commit as its records: what it changed of each
              #
              # The commit's subject, body and trailers, then each of its records it
              # changed: its status (added, changed, removed) and a summary.
              #
              # Method anfs.tool.git.history.show (anfs tool git history show). Grant: read. Package: anfs/tool.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Numeric] (required; the argument commit)
              # @return [ShowResult] a frozen Data: the fields are ShowResult's
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def show(
                commit:,
                repo: nil,
                yes: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "yes" => yes,
                  "commit" => commit
                }
                _call("anfs.tool.git.history.show", params, &)
              end
            end
          end

          # anfs tool config: 1 method
          class Config < ::Anfs::SDK::Tool
            # The result of anfs.tool.config.validate: a row with the fields detail (String, nil), field (String,
            # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
            # (String, nil), thing (String, nil), tool (String, nil).
            ValidateResult = ::Anfs::SDK::Result.define(
              detail: nil,
              field: nil,
              file: nil,
              fix: nil,
              line: nil,
              rule: nil,
              status: nil,
              thing: nil,
              tool: nil
            )

            # Its settings: each one declared; what the environment overrides
            #
            # Its settings: a name its local file or the environment sets that it does
            # not declare (a typo, a setting gone), and a setting the environment
            # overrides. Never a value.
            #
            # Method anfs.tool.config.validate (anfs tool config validate). Grant: read. Package: anfs/tool.
            # Experimental: it may change or go in any release.
            #
            # @param all [Boolean] Every row, the ok ones too
            # @param strict [Boolean] A warning fails too (exit 1)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
            # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
            # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
            # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
            # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
            # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
            # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def validate(
              all: nil,
              strict: nil,
              yes: nil,
              thing: nil,
              rule: nil,
              status: nil,
              detail: nil,
              file: nil,
              line: nil,
              field: nil,
              fix: nil,
              tool: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "all" => all,
                "strict" => strict,
                "yes" => yes,
                "thing" => thing,
                "rule" => rule,
                "status" => status,
                "detail" => detail,
                "file" => file,
                "line" => line,
                "field" => field,
                "fix" => fix,
                "tool" => tool,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.tool.config.validate", params, &)
            end
          end
        end

        # anfs's dashboard: core's app, its plugins and collections, as a service of yours
        #
        # The tool anfs ui (anfs/ui). anfs ui: 6 methods, the groups plugin, collection, config, git.
        class Ui < ::Anfs::SDK::Tool
          # The anfs ui plugin commands
          def plugin
            @plugin ||= Plugin.new(@client)
          end

          # The anfs ui collection commands
          def collection
            @collection ||= Collection.new(@client)
          end

          # The anfs ui config commands
          def config
            @config ||= Config.new(@client)
          end

          # The anfs ui git commands
          def git
            @git ||= Git.new(@client)
          end

          # The result of anfs.ui.status: the object with the fields answering (String, nil), app (String, nil),
          # bundle (String, nil), log (String, nil), pid (String, nil), plugins (Numeric, nil), ruby (String,
          # nil), service (String, nil), status (String, nil), url (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            answering: nil,
            app: nil,
            bundle: nil,
            log: nil,
            pid: nil,
            plugins: nil,
            ruby: nil,
            service: nil,
            status: nil,
            url: nil
          )

          # The service, where it listens and whether it answers
          #
          # The service (io.anfs.ui on macOS, anfs-ui.service on Linux): running and
          # its pid, or not; the address it listens on (ANFS_UI_BIND:ANFS_UI_PORT) and
          # whether it answers there; the app it runs, the Ruby it runs on (Homebrew's,
          # or ANFS_UI_RUBY) and its bundle; the plugins it loads. Exit 1 when it is
          # not running or does not answer
          #
          # Method anfs.ui.status (anfs ui status). Grant: read. Package: anfs/ui.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [StatusResult] a frozen Data: the fields are StatusResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def status(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("anfs.ui.status", params, &)
          end

          # Load the service: it starts, and at every login
          #
          # Method anfs.ui.up (anfs ui up). Grant: write. Package: anfs/ui.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be loaded; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("anfs.ui.up", params, &)
          end

          # Unload the service (it starts again at the next login)
          #
          # Method anfs.ui.down (anfs ui down). Grant: write. Package: anfs/ui.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be unloaded; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("anfs.ui.down", params, &)
          end

          # Write the service's unit again and load it
          #
          # Write the service's unit again and load it: the app starts again with the
          # plugins installed now (ppm list --meta ui.plugin), the settings in
          # anfs-ui.env, and the Ruby there is now (its bundle checked first)
          #
          # Method anfs.ui.restart (anfs ui restart). Grant: write. Package: anfs/ui.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be written and loaded; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def restart(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("anfs.ui.restart", params, &)
          end

          # The service's log: the file (macOS) or the journal (Linux)
          #
          # Method anfs.ui.logs (anfs ui logs). Grant: read, write with follow. Package: anfs/ui.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep printing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            follow: nil,
            yes: nil,
            &
          )
            params = {
              "follow" => follow,
              "yes" => yes
            }
            _call("anfs.ui.logs", params, &)
          end

          # An IRB console on the ui's models: a space's store, read only
          #
          # IRB with what the ui loads (the SDK, the models, the installed plugins, its
          # client of the toolkit API), run on the service's Ruby and bundle with the
          # plugins it loads (containers/ui/bin/console). SPACE (a space path or id;
          # default: ANFS_SPACE, else the current directory's) is what its helpers open
          # by default: space, the space; store, its store's models (store.items.where(
          # state: "ready"), item.unit, item.blocked_by, store.reports), loaded at start
          # so its classes (Anfs::Item, Anfs::Report) are there; registry, rpc, app,
          # reload! and help. Read only: a write (a model's save, a write call) is
          # refused unless --write, which sends it to its tool (wim, dsm: a commit to
          # the store). The history is in the ui's state
          #
          # Method anfs.ui.shell (anfs ui shell). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/ui.
          # Experimental: it may change or go in any release.
          #
          # @param write [Boolean] Let writes through: a save commits to the real store
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] A space path or id (default: ANFS_SPACE, else the directory's) (the
          #   argument [space])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def shell(
            write: nil,
            yes: nil,
            space: nil,
            &
          )
            params = {
              "write" => write,
              "yes" => yes,
              "space" => space
            }
            _call("anfs.ui.shell", params, &)
          end

          # anfs ui plugin: 2 methods
          class Plugin < ::Anfs::SDK::Tool
            # The result of anfs.ui.plugin.list: a row with the fields collection (String, nil), dir (String,
            # nil), layer (String, nil), package (String, nil).
            ListResult = ::Anfs::SDK::Result.define(
              collection: nil,
              dir: nil,
              layer: nil,
              package: nil
            )

            # The result of anfs.ui.plugin.show: the object with the fields collection (String, nil), dir (String,
            # nil), layer (String, nil), package (String, nil).
            ShowResult = ::Anfs::SDK::Result.define(
              collection: nil,
              dir: nil,
              layer: nil,
              package: nil
            )

            # The installed packages' ui plugins the dashboard loads
            #
            # The installed packages' ui plugins (meta: {ui: {plugin: <dir>}}, ppm list
            # --meta ui.plugin), in ppm's order: its layer and its directory; --json has
            # the collection its layer is in (the menu's section it shows in; none: Core's,
            # where a plugin whose collection is not installed goes)
            #
            # Method anfs.ui.plugin.list (anfs ui plugin list; aliases: ls). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
            # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
            # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
            # @param collection [String, Array<String>] Only the rows whose collection matches: globs
            #   (--collection=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              yes: nil,
              package: nil,
              layer: nil,
              dir: nil,
              collection: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "yes" => yes,
                "package" => package,
                "layer" => layer,
                "dir" => dir,
                "collection" => collection,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.ui.plugin.list", params, &)
            end

            # One package's ui plugin: its layer, directory and collection
            #
            # Method anfs.ui.plugin.show (anfs ui plugin show). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param package [String, Numeric] <org>/<name> (required; the argument package)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              package:,
              yes: nil,
              &
            )
              params = {
                "yes" => yes,
                "package" => package
              }
              _call("anfs.ui.plugin.show", params, &)
            end
          end

          # anfs ui collection: 2 methods
          class Collection < ::Anfs::SDK::Tool
            # The result of anfs.ui.collection.list: a row with the fields collection (String, nil), dashboard
            # (String, nil), door (String, nil), icon (String, nil), label (String, nil), layers (Array<String>),
            # order (Numeric, nil).
            ListResult = ::Anfs::SDK::Result.define(
              collection: nil,
              dashboard: nil,
              door: nil,
              icon: nil,
              label: nil,
              layers: :array,
              order: nil
            )

            # The result of anfs.ui.collection.show: the object with the fields collection (String, nil),
            # dashboard (String, nil), door (String, nil), icon (String, nil), label (String, nil), layers
            # (Array<String>), order (Numeric, nil).
            ShowResult = ::Anfs::SDK::Result.define(
              collection: nil,
              dashboard: nil,
              door: nil,
              icon: nil,
              label: nil,
              layers: :array,
              order: nil
            )

            # The installed collections: the menu's sections, in order
            #
            # The collections the installed door packages declare (meta: {ui:
            # {collection: ...}}, ppm list --meta ui.collection): each one's key, its
            # label (TITLE), its door package (FROM), the layers whose packages are its
            # members and its order (RANK: the menu's sections, lowest first); --json has
            # its icon and its dashboard's tiles. A collection whose door is not installed
            # is not listed: it has no section
            #
            # Method anfs.ui.collection.list (anfs ui collection list; aliases: ls). Grant: read. Package:
            # anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param collection [String, Array<String>] Only the rows whose collection matches: globs
            #   (--collection=GLOBS)
            # @param label [String, Array<String>] Only the rows whose label matches: globs (--label=GLOBS)
            # @param door [String, Array<String>] Only the rows whose door matches: globs (--door=GLOBS)
            # @param layers [String, Array<String>] Only the rows whose layers matches: globs (--layers=GLOBS)
            # @param order [String, Array<String>] Only the rows whose order matches: globs (--order=GLOBS)
            # @param icon [String, Array<String>] Only the rows whose icon matches: globs (--icon=GLOBS)
            # @param dashboard [String, Array<String>] Only the rows whose dashboard matches: globs
            #   (--dashboard=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              yes: nil,
              collection: nil,
              label: nil,
              door: nil,
              layers: nil,
              order: nil,
              icon: nil,
              dashboard: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "yes" => yes,
                "collection" => collection,
                "label" => label,
                "door" => door,
                "layers" => layers,
                "order" => order,
                "icon" => icon,
                "dashboard" => dashboard,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.ui.collection.list", params, &)
            end

            # One collection: its label, door, layers, order, icon and tiles
            #
            # Method anfs.ui.collection.show (anfs ui collection show). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param collection [String, Numeric] its key (required; the argument collection; collection)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              collection:,
              yes: nil,
              &
            )
              params = {
                "yes" => yes,
                "collection" => collection
              }
              _call("anfs.ui.collection.show", params, &)
            end
          end

          # anfs ui config: 5 methods
          class Config < ::Anfs::SDK::Tool
            # The result of anfs.ui.config.list: a row with the fields class_ (String, nil; on the wire: class),
            # default (String, nil), file (String, nil), from (String, nil), name (String, nil), tool (String,
            # nil), value (String, nil).
            ListResult = ::Anfs::SDK::Result.define(
              class_: nil,
              default: nil,
              file: nil,
              from: nil,
              name: nil,
              tool: nil,
              value: nil
            )

            # The result of anfs.ui.config.validate: a row with the fields detail (String, nil), field (String,
            # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
            # (String, nil), thing (String, nil), tool (String, nil).
            ValidateResult = ::Anfs::SDK::Result.define(
              detail: nil,
              field: nil,
              file: nil,
              fix: nil,
              line: nil,
              rule: nil,
              status: nil,
              thing: nil,
              tool: nil
            )

            # Every setting: its value and where it is from
            #
            # Every setting: its value and where it is from (env, local, shipped,
            # default)
            #
            # Method anfs.ui.config.list (anfs ui config list; aliases: ls). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param export [Boolean] As export lines for eval (what is from the environment left out)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
            # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
            # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
            # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
            # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
            # @param class [String, Array<String>] Only the rows whose class matches: globs (--class=GLOBS)
            # @param default [String, Array<String>] Only the rows whose default matches: globs (--default=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              export: nil,
              yes: nil,
              name: nil,
              value: nil,
              from: nil,
              tool: nil,
              file: nil,
              class: nil,
              default: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "export" => export,
                "yes" => yes,
                "name" => name,
                "value" => value,
                "from" => from,
                "tool" => tool,
                "file" => file,
                "class" => binding.local_variable_get(:class),
                "default" => default,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.ui.config.list", params, &)
            end

            # Print a setting's value; exit 1 when it has none
            #
            # Method anfs.ui.config.show (anfs ui config show). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param setting [String, Numeric] (required; the argument setting; setting)
            # @return [String] as the JSON has it (no result declared)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              setting:,
              yes: nil,
              &
            )
              params = {
                "yes" => yes,
                "setting" => setting
              }
              _call("anfs.ui.config.show", params, &)
            end

            # Set settings in anfs-ui.local.env (NAME=VALUE)
            #
            # Method anfs.ui.config.update (anfs ui config update; aliases: set). Grant: write. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param dry_run [Boolean] Say what would be set, and where; change nothing
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...;
            #   assignment)
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def update(
              assignment:,
              dry_run: nil,
              yes: nil,
              &
            )
              params = {
                "dry_run" => dry_run,
                "yes" => yes,
                "assignment" => assignment
              }
              _call("anfs.ui.config.update", params, &)
            end

            # Take settings out of anfs-ui.local.env
            #
            # Method anfs.ui.config.remove (anfs ui config remove; aliases: rm). Grant: write. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param dry_run [Boolean] Say what would be taken out; change nothing
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...;
            #   setting)
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def remove(
              setting:,
              dry_run: nil,
              yes: nil,
              &
            )
              params = {
                "dry_run" => dry_run,
                "yes" => yes,
                "setting" => setting
              }
              _call("anfs.ui.config.remove", params, &)
            end

            # Its settings: each one declared; what the environment overrides
            #
            # Its settings: a name its local file or the environment sets that it does
            # not declare (a typo, a setting gone), and a setting the environment
            # overrides. Never a value.
            #
            # Method anfs.ui.config.validate (anfs ui config validate). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param all [Boolean] Every row, the ok ones too
            # @param strict [Boolean] A warning fails too (exit 1)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
            # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
            # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
            # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
            # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
            # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
            # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def validate(
              all: nil,
              strict: nil,
              yes: nil,
              thing: nil,
              rule: nil,
              status: nil,
              detail: nil,
              file: nil,
              line: nil,
              field: nil,
              fix: nil,
              tool: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "all" => all,
                "strict" => strict,
                "yes" => yes,
                "thing" => thing,
                "rule" => rule,
                "status" => status,
                "detail" => detail,
                "file" => file,
                "line" => line,
                "field" => field,
                "fix" => fix,
                "tool" => tool,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.ui.config.validate", params, &)
            end
          end

          # anfs ui git: 3 methods, the groups history
          class Git < ::Anfs::SDK::Tool
            # The anfs ui git history commands
            def history
              @history ||= History.new(@client)
            end

            # The result of anfs.ui.git.diff: a row with the fields files (Numeric, nil), note (String, nil),
            # record (String, nil), status (String, nil).
            DiffResult = ::Anfs::SDK::Result.define(
              files: nil,
              note: nil,
              record: nil,
              status: nil
            )

            # The result of anfs.ui.git.status: a row with the fields files (Array<String>), record (String, nil),
            # status (String, nil).
            StatusResult = ::Anfs::SDK::Result.define(
              files: :array,
              record: nil,
              status: nil
            )

            # The records a range changed, and what each needs
            #
            # What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
            # in the files its kinds declare: each record, its status and what it
            # needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
            # branch...HEAD.
            #
            # Method anfs.ui.git.diff (anfs ui git diff). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>, Anfs::SDK::Page] a row each: the fields are DiffResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def diff(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              note: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              range: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "note" => note,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "range" => range
              }
              _call("anfs.ui.git.diff", params, &)
            end

            # Its records with uncommitted changes
            #
            # Each record whose files have changes not committed, staged or not, or are
            # new: STATUS changed, new or removed; --json also its files.
            #
            # Method anfs.ui.git.status (anfs ui git status). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
            # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def status(
              repo: nil,
              yes: nil,
              record: nil,
              status: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              pattern: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "record" => record,
                "status" => status,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "pattern" => pattern
              }
              _call("anfs.ui.git.status", params, &)
            end

            # Its checks at a git hook: pre-commit, commit-msg, pre-push
            #
            # What it checks of a commit or a push being made, as the hook runner
            # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
            # the message's file). Most tools have none: nothing, exit 0. 1: refused.
            #
            # Method anfs.ui.git.check (anfs ui git check). Grant: read. Package: anfs/ui.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              git_hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "git_hook" => git_hook,
                "arg" => arg
              }
              _call("anfs.ui.git.check", params, &)
            end

            # anfs ui git history: 2 methods
            class History < ::Anfs::SDK::Tool
              # The result of anfs.ui.git.history.list: a row with the fields author (String, nil), commit (String,
              # nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String, nil), subject
              # (String, nil), time (Numeric, nil), trailers (Hash, nil).
              ListResult = ::Anfs::SDK::Result.define(
                author: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: :array,
                sha: nil,
                subject: nil,
                time: nil,
                trailers: nil
              )

              # The result of anfs.ui.git.history.show: the object with the fields author (String, nil), body
              # (String, nil), commit (String, nil), date (String, nil), files (Array<String>), records
              # (Array<Hash>), sha (String, nil), subject (String, nil), trailers (Hash).
              #
              # ShowResult::RecordsItem: record (String, nil), status (String, nil), summary (String, nil).
              ShowResult = ::Anfs::SDK::Result.define(
                author: nil,
                body: nil,
                commit: nil,
                date: nil,
                files: :array,
                records: ::Anfs::SDK::Result.many(
                  record: nil,
                  status: nil,
                  summary: nil
                ),
                sha: nil,
                subject: nil,
                trailers: nil
              )

              # The commits that touched its records, newest first
              #
              # The commits (no merges) that changed the files its kinds declare (their
              # files:, else a resource's folder), in the repository: COMMIT DATE BY
              # SUBJECT RECORDS, the records each changed. NAME: only that record's.
              # --rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
              # KEY[=VALUE]: only commits with that trailer (any value, or that one);
              # given again, every one. --since and --until: git's times (2026-12-01,
              # "2 weeks ago", @<epoch>). --json also: sha, time, trailers (an object:
              # each key's values), files.
              #
              # Method anfs.ui.git.history.list (anfs ui git history list; aliases: ls). Grant: read. Package:
              # anfs/ui.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
              # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
              #   KEY=VALUE (key; repeatable)
              # @param since [String, Numeric] Made at or after it (time)
              # @param until [String, Numeric] Made before it (time)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
              # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
              # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
              # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
              # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
              # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
              # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
              # @param trailers [String, Array<String>] Only the rows whose trailers matches: globs
              #   (--trailers=GLOBS)
              # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
              # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
              # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
              # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
              #   result is then {rows, total, offset, next_cursor}
              # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
              # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
              #   not with after)
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
              # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def list(
                repo: nil,
                rev: nil,
                trailer: nil,
                since: nil,
                until: nil,
                yes: nil,
                commit: nil,
                date: nil,
                author: nil,
                subject: nil,
                records: nil,
                sha: nil,
                time: nil,
                trailers: nil,
                files: nil,
                sort: nil,
                columns: nil,
                limit: nil,
                after: nil,
                offset: nil,
                name: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "rev" => rev,
                  "trailer" => trailer && Array(trailer),
                  "since" => since,
                  "until" => binding.local_variable_get(:until),
                  "yes" => yes,
                  "commit" => commit,
                  "date" => date,
                  "author" => author,
                  "subject" => subject,
                  "records" => records,
                  "sha" => sha,
                  "time" => time,
                  "trailers" => trailers,
                  "files" => files,
                  "sort" => sort,
                  "columns" => columns,
                  "limit" => limit,
                  "after" => after,
                  "offset" => offset,
                  "name" => name
                }
                _call("anfs.ui.git.history.list", params, &)
              end

              # One commit as its records: what it changed of each
              #
              # The commit's subject, body and trailers, then each of its records it
              # changed: its status (added, changed, removed) and a summary.
              #
              # Method anfs.ui.git.history.show (anfs ui git history show). Grant: read. Package: anfs/ui.
              # Experimental: it may change or go in any release.
              #
              # @param repo [String, Numeric] The repository (default: the current directory) (dir)
              # @param yes [Boolean] Do not ask (-y): every command takes it
              # @param commit [String, Numeric] (required; the argument commit)
              # @return [ShowResult] a frozen Data: the fields are ShowResult's
              # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
              #   is then {"exit" => 0}
              def show(
                commit:,
                repo: nil,
                yes: nil,
                &
              )
                params = {
                  "repo" => repo,
                  "yes" => yes,
                  "commit" => commit
                }
                _call("anfs.ui.git.history.show", params, &)
              end
            end
          end
        end
      end
    end
  end
end
