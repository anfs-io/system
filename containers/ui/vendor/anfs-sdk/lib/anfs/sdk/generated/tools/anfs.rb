# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the toolkit: stacks of packages, containers, VMs, skills and spaces
      #
      # The tool anfs. anfs: 7 methods, the groups organization, catalog, source, shell, bug, event,
      # config, git, bus, callback, inbox, tool.
      class Anfs < ::Anfs::SDK::Tool
        # The anfs organization commands
        def organization
          @organization ||= Organization.new(@client)
        end

        # The anfs catalog commands
        def catalog
          @catalog ||= Catalog.new(@client)
        end

        # The anfs source commands
        def source
          @source ||= Source.new(@client)
        end

        # The anfs shell commands
        def shell
          @shell ||= Shell.new(@client)
        end

        # The anfs bug commands
        def bug
          @bug ||= Bug.new(@client)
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

        # The anfs bus commands
        def bus
          @bus ||= Bus.new(@client)
        end

        # The anfs callback commands
        def callback
          @callback ||= Callback.new(@client)
        end

        # The anfs inbox commands
        def inbox
          @inbox ||= Inbox.new(@client)
        end

        # The anfs tool commands
        def tool
          @tool ||= Tool.new(@client)
        end

        # The result of anfs.version: the object with the fields anfs (String), release (String, nil), tools
        # (Hash), version (String).
        VersionResult = ::Anfs::SDK::Result.define(
          anfs: nil,
          release: nil,
          tools: nil,
          version: nil
        )

        # The result of anfs.detach: the object with the fields detached (String).
        DetachResult = ::Anfs::SDK::Result.define(
          detached: nil
        )

        # The result of anfs.detached: the object with the fields command (Array<String>), detached (String),
        # ended (Integer), error (String), exit (Integer), status (Object).
        DetachedResult = ::Anfs::SDK::Result.define(
          command: :array,
          detached: nil,
          ended: nil,
          error: nil,
          exit: nil,
          status: nil
        )

        # The result of anfs.setup: a row with the fields detail (String, nil), package (String, nil), status
        # (String, nil), step (String, nil).
        SetupResult = ::Anfs::SDK::Result.define(
          detail: nil,
          package: nil,
          status: nil,
          step: nil
        )

        # The API's version (an SDK's check), anfs's, the release's and each installed tool's
        #
        # Method anfs.version. Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @return [VersionResult] a frozen Data: the fields are VersionResult's
        def version
          call("anfs.version", {})
        end

        # Start calls that outlive the request, in order, each only when the one before exited 0
        #
        # Method anfs.detach. Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param calls [Array<Hash>] Each a {method, params} (required)
        # @param name [String] Lowercase letters, digits and -: anfs.detached asks by it
        # @param yes [Boolean] Do not ask: -y on every run
        # @return [DetachResult] a frozen Data: the fields are DetachResult's
        def detach(
          calls:,
          name: nil,
          yes: nil
        )
          params = {
            "calls" => calls,
            "name" => name,
            "yes" => yes
          }
          call("anfs.detach", params)
        end

        # How a detached call went: running, ok or failed
        #
        # Method anfs.detached. Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param name [String] (required)
        # @return [DetachedResult] a frozen Data: the fields are DetachedResult's
        def detached(
          name:
        )
          params = {
            "name" => name
          }
          call("anfs.detached", params)
        end

        # Make the installed anfs yours: the install, then your steps
        #
        # Make the installed anfs yours (install.sh runs it after brew install
        # anfs-io/tap/anfs-agents; again is safe), then ask your steps. The install:
        # GitHub's host keys, the source core (cloned at the tag of this anfs's
        # release, so the packages and anfs are in step; a pre-release follows
        # main), core's base packages (anfs/ppm, anfs/core), your repo (--repo
        # URL), the other sources, then the toolkit (stm install system) and what
        # --install names. --dev makes this a developer's machine: ~/.local/bin/
        # {anfs,ppm,stm} and ANFS_LIB are the core checkout's distro/, so a pull
        # of core is live. Writes nothing into your shell's config.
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
        # @param base [Boolean] Only core and its base packages: no other source, no toolkit, no steps
        # @param dev [Boolean] Run core's checkout: its distro/ commands and library (ANFS_LIB)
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
        # @param step_arg [String, Numeric, Array<String, Numeric>] (the argument [step...])
        # @return [Array<SetupResult>] a row each: the fields are SetupResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def setup(
          sources: nil,
          repo: nil,
          as: nil,
          base: nil,
          dev: nil,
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
          step_arg: nil,
          &
        )
          params = {
            "sources" => sources,
            "repo" => repo,
            "as" => as,
            "base" => base,
            "dev" => dev,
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
            "step_arg" => step_arg
          }
          call("anfs.setup", params, &)
        end

        # Print the log every tool writes; of one tool when named
        #
        # Method anfs.log (anfs log). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param follow [Boolean] Keep printing as it grows
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param tool [String, Numeric] (the argument [tool])
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def log(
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
          call("anfs.log", params, &)
        end

        # Notify the person at this machine: one OS notification
        #
        # Notify the person at this machine: an OS notification, through
        # ANFS_NOTIFY_CMD when it is set, else terminal-notifier or osascript
        # (macOS) or notify-send (Linux). ANFS_NOTIFY=off drops it. One line
        # says what happened (sent, dropped, failed) and the log keeps it with
        # the reason. Which of the bus's events reach you is each space's
        # rules: (on: <type>, notify: person); anfs bus test-notify tries that
        # path through the running anfsd
        #
        # Method anfs.notify (anfs notify). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param group [String, Numeric] A group a newer notification replaces (terminal-notifier's) (GROUP)
        # @param from [String, Numeric] Who asks, for the log (anfsd, a tool's name) (WHO)
        # @param dry_run [Boolean] Say how it would be sent, and send nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param title [String, Numeric] (required; the argument title)
        # @param message [String, Numeric] (required; the argument message)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def notify(
          title:,
          message:,
          group: nil,
          from: nil,
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "group" => group,
            "from" => from,
            "dry_run" => dry_run,
            "yes" => yes,
            "title" => title,
            "message" => message
          }
          call("anfs.notify", params, &)
        end

        # What is ready to upgrade, and the upgrade when you say
        #
        # What is ready to upgrade on this machine and what each brings, after a
        # fetch: anfs itself (Homebrew's tap, or a checkout's upstream; the
        # release's notes), the sources behind their upstream, the packages and
        # software ppm upgrade would bring. Nothing is installed unless you say:
        # --now upgrades (before hooks, brew where anfs is Homebrew's, anfs source
        # update, ppm upgrade, a health check, after hooks; on a failure the way
        # back, said and recorded), --tonight once in the policy's window (the
        # timer, anfs/updates, runs it). -n says what --now would do. The policy
        # is machine.yml's updates: (check, download, window, notify): --policy
        # shows it with each value's layer, --set writes it
        #
        # Method anfs.upgrade (anfs upgrade). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param now [Boolean] Upgrade now
        # @param tonight [Boolean] Upgrade once, in tonight's window (the timer runs it)
        # @param cancel [Boolean] Drop the upgrade --tonight scheduled
        # @param dry_run [Boolean] Say what --now would do, from what is known: fetch and change nothing
        # @param policy [Boolean] The policy, each value with the layer it comes from
        # @param set [String, Numeric, Array<String, Numeric>] Set a key of the policy in machine.yml (an
        #   empty value: the default) (KEY=VALUE; repeatable)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def upgrade(
          now: nil,
          tonight: nil,
          cancel: nil,
          dry_run: nil,
          policy: nil,
          set: nil,
          yes: nil,
          &
        )
          params = {
            "now" => now,
            "tonight" => tonight,
            "cancel" => cancel,
            "dry_run" => dry_run,
            "policy" => policy,
            "set" => set && Array(set),
            "yes" => yes
          }
          call("anfs.upgrade", params, &)
        end

        # anfs organization: 6 methods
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
              "pattern" => pattern
            }
            call("anfs.organization.list", params, &)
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
          # @param organization [String, Numeric] (the argument [organization])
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
            call("anfs.organization.show", params, &)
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
          # auto says otherwise: only full names (<name>/<resource>) reach it.
          #
          # Method anfs.organization.add (anfs organization add). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param resolve [String, Numeric] auto (a bare name may reach it) or explicit (the default) (MODE)
          # @param priority [String, Numeric] Its priority, a plain number (1 wins over 2) (N)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] (required; the argument name)
          # @param origin [String, Numeric] (the argument [origin])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            name:,
            resolve: nil,
            priority: nil,
            yes: nil,
            origin: nil,
            &
          )
            params = {
              "resolve" => resolve,
              "priority" => priority,
              "yes" => yes,
              "name" => name,
              "origin" => origin
            }
            call("anfs.organization.add", params, &)
          end

          # Take an organisation (or this machine's override of one) off the list
          #
          # Its entry goes from this machine's list, and the link of its
          # organization.yml; its checkouts under sources/<name>/ are left as they
          # are. The tool's own organisation stays: only this machine's override of
          # it goes
          #
          # Method anfs.organization.remove (anfs organization remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before taking it off
          # @param organization [String, Numeric] (required; the argument organization)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            organization:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "organization" => organization
            }
            call("anfs.organization.remove", params, &)
          end

          # Set an organisation's origin, resolve, priority or ui
          #
          # origin: its GitHub owner; resolve: auto or explicit; priority: a plain
          # number (lower wins); ui: true or false. Written in this machine's list
          # (an override entry for the tool's own organisation). An empty value
          # takes the key off
          #
          # Method anfs.organization.set (anfs organization set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param organization [String, Numeric] (required; the argument organization)
          # @param key [String, Numeric] origin, resolve, priority or ui (required; the argument key)
          # @param value [String, Numeric] (required; the argument value)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def set(
            organization:,
            key:,
            value:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "organization" => organization,
              "key" => key,
              "value" => value
            }
            call("anfs.organization.set", params, &)
          end

          # Move a machine onto the organisations
          #
          # On a machine set up before the organisations: user.yml's entries become
          # ~/.config/anfs/machine.yml's organisations, in their order as
          # priorities 1..n, resolve: auto for each that was active; an entry for
          # anfs-io's .anfs, system or stack (or the names core and stack) is a
          # source of the tool's own organisation anfs (kernel, extensions), its
          # ref kept. user.yml and system.yml go (a link is taken away, a plain
          # file kept under ~/.local/state/anfs/migrated/). Then each checkout at
          # sources/<label> moves to its organisation's place (sources/<org>/anfs,
          # sources/anfs/kernel, sources/anfs/extensions), and the links and
          # records that name the old place or label follow it. Safe to run again:
          # a second run moves what is left.
          #
          # Method anfs.organization.migrate (anfs organization migrate). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def migrate(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("anfs.organization.migrate", params, &)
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

          # The result of anfs.catalog.kinds: a row with the fields flags (Array<String>), kind (String, nil),
          # manifest (String, nil), noun (String, nil), package (String, nil), tool (String, nil), type (String,
          # nil).
          KindsResult = ::Anfs::SDK::Result.define(
            flags: :array,
            kind: nil,
            manifest: nil,
            noun: nil,
            package: nil,
            tool: nil,
            type: nil
          )

          # Every resource of every kind, or of the kinds named
          #
          # Every resource of each kind named (none: every resource kind of the
          # kinds register, anfs catalog kinds) in each organisation's sources, in
          # priority order (--organization=<org>: one's only): its kind, its id
          # <org>/<name>, its status (refused: two of its organisation's sources
          # define the name, or its manifest cannot be read), the source it comes
          # from and what it says of itself. --json has its manifest as JSON (spec),
          # its directory, why it is refused, and its implementations (each folder
          # of it that holds files, with them). What the sources hold: installed,
          # running or deployed is the kind's tool's list (ppm list, pcm list)
          #
          # Method anfs.catalog.list (anfs catalog list). Grant: read.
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
          # @param kind_arg [String, Numeric, Array<String, Numeric>] Resource kinds (anfs catalog kinds); none:
          #   every one (the argument [kind...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
              "kind_arg" => kind_arg
            }
            call("anfs.catalog.list", params, &)
          end

          # The kinds register: every kind, its class, tool and manifest
          #
          # Every kind anfs keeps, core's (lib/anfs/kinds) then those the installed
          # packages declare (package.yml meta: kinds): its name (a source's folder,
          # or a docs store's word), its class (resource: a definition in a source,
          # one folder each holding its manifest; record: a dsm type in a space's
          # docs store), the noun of one, the tool that owns it, its manifest, its
          # flags (installed, nested, entries) and the package that declares it.
          # Every name is a space's resource in the ui's URLs: no space may be
          # called one
          #
          # Method anfs.catalog.kinds (anfs catalog kinds). Grant: read.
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
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<KindsResult>] a row each: the fields are KindsResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def kinds(
            yes: nil,
            kind: nil,
            type: nil,
            noun: nil,
            tool: nil,
            manifest: nil,
            package: nil,
            flags: nil,
            sort: nil,
            columns: nil,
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
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.catalog.kinds", params, &)
          end
        end

        # anfs source: 9 methods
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
          # ShowResult::Counts: agents (Numeric, nil), blueprints (Numeric, nil), containers (Numeric, nil),
          # images (Numeric, nil), isos (Numeric, nil), machines (Numeric, nil), nodes (Numeric, nil), packages
          # (Numeric, nil), people (Numeric, nil), releases (Numeric, nil), reports (Numeric, nil), skills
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
              agents: nil,
              blueprints: nil,
              containers: nil,
              images: nil,
              isos: nil,
              machines: nil,
              nodes: nil,
              packages: nil,
              people: nil,
              releases: nil,
              reports: nil,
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
              "pattern" => pattern
            }
            call("anfs.source.list", params, &)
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
          # @param source [String, Numeric] <org>/<label> (required; the argument source)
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
            call("anfs.source.show", params, &)
          end

          # Add a source to an organisation on this machine
          #
          # A source of <org> only this machine has: [origin] is its repository at
          # the organisation's owner (default: <label>), a git URL, or a directory
          # (linked at sources/<org>/<label>, never pulled). A source the
          # organisation declares but this machine does not clone (clone: false) is
          # cloned again. Cloned by the next source update
          #
          # Method anfs.source.add (anfs source add). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label> (required; the argument source)
          # @param origin [String, Numeric] (the argument [origin])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            source:,
            yes: nil,
            origin: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source,
              "origin" => origin
            }
            call("anfs.source.add", params, &)
          end

          # Take a source off this machine
          #
          # A source only this machine's list has goes off it; one the organisation
          # (or the tool's own list) declares is no longer cloned here (clone:
          # false). The default source goes with its organisation. The checkout is
          # left as it is
          #
          # Method anfs.source.remove (anfs source remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask
          # @param source [String, Numeric] <org>/<label> (required; the argument source)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            source:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source
            }
            call("anfs.source.remove", params, &)
          end

          # Set a source's origin, ref or clone
          #
          # origin: its repository's name at the organisation's owner, a git URL or
          # a directory (a clone's origin follows); ref: a tag or a branch the next
          # source update checks out (a tag detached at it, a branch tracking
          # origin's; empty: its default branch); clone: false to not clone it
          # here. Written in this machine's list (an override entry for a declared
          # source). An empty value takes the key off
          #
          # Method anfs.source.set (anfs source set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] <org>/<label> (required; the argument source)
          # @param key [String, Numeric] origin, ref or clone (required; the argument key)
          # @param value [String, Numeric] (required; the argument value)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def set(
            source:,
            key:,
            value:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source,
              "key" => key,
              "value" => value
            }
            call("anfs.source.set", params, &)
          end

          # Switch the sources' GitHub HTTPS remotes to SSH
          #
          # Method anfs.source.ssh (anfs source ssh). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric] (the argument [source])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ssh(
            yes: nil,
            source: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source
            }
            call("anfs.source.ssh", params, &)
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
          # one on a runner core left is moved to it, a path of its own is left
          #
          # Method anfs.source.update (anfs source update). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param source [String, Numeric, Array<String, Numeric>] (the argument [source...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            yes: nil,
            source: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source
            }
            call("anfs.source.update", params, &)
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
          # @param source_arg [String, Numeric, Array<String, Numeric>] (the argument [source...])
          # @return [Array<PushResult>] a row each: the fields are PushResult's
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
              "source_arg" => source_arg
            }
            call("anfs.source.push", params, &)
          end

          # Install everything a source holds
          #
          # Install everything a source (<org>/<label>) or a whole organisation
          # (<org>) holds: its packages (ppm), containers (pcm), machines (pmm),
          # skills (psm) and spaces (wsm), in that order, each resource by its
          # address (<org>/<resource>). To pick single resources use the tool
          # itself.
          #
          # Method anfs.source.install (anfs source install). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before installing whole sources
          # @param source [String, Numeric, Array<String, Numeric>] (required; the argument source...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            source:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "source" => source
            }
            call("anfs.source.install", params, &)
          end
        end

        # anfs shell: 1 method
        class Shell < ::Anfs::SDK::Tool
          # What a shell's rc evals: Homebrew, PATH and the tools' snippets
          #
          # What a shell's rc evals: Homebrew's environment when the shell has
          # none, ~/.local/bin on PATH, and the snippets the packages put under
          # ~/.config ({sh,<shell>}/<band>/), band by band, through core's shell
          # loader (lib/anfs/shell.sh: anfs_shell_load): 00-env in every shell,
          # the rest in an interactive one. Optional: anfs writes into no rc. Add
          # eval "$(anfs shell init <shell>)" to your rc, or let your shell's
          # package carry it
          #
          # Method anfs.shell.init (anfs shell init). Grant: read.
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
            call("anfs.shell.init", params, &)
          end
        end

        # anfs bug: 10 methods
        class Bug < ::Anfs::SDK::Tool
          # The result of anfs.bug.check: a row with the fields check (String, nil), detail (String, nil),
          # status (String, nil).
          CheckResult = ::Anfs::SDK::Result.define(
            check: nil,
            detail: nil,
            status: nil
          )

          # The result of anfs.bug.list: a row with the fields age (String, nil), id (String, nil), package
          # (String, nil), status (String, nil), title (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            id: nil,
            package: nil,
            status: nil,
            title: nil
          )

          # Create a report and print its id
          #
          # Build the report (title, expected, actual, steps, and the diagnostics),
          # create it, and print its id. No sub-command: these options go here
          #
          # Method anfs.bug.new (anfs bug new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param package [String, Numeric] The package it is about (<org>/<name>, or an installed name); the
          #   source holding it owns it (default anfs/kernel). report.created's data has package and source
          #   (anfs/kernel) (PACKAGE)
          # @param title [String, Numeric] One line (TEXT)
          # @param expected [String, Numeric] What was expected (TEXT)
          # @param actual [String, Numeric] What happened (TEXT)
          # @param steps [String, Numeric] The steps to reproduce (TEXT)
          # @param body_file [String, Numeric] More text, placed first (- reads stdin) (FILE)
          # @param dry_run [Boolean] Print the report and where it would go; file nothing (no gh call)
          # @param yes [Boolean] Do not ask before creating it on GitHub
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            package: nil,
            title: nil,
            expected: nil,
            actual: nil,
            steps: nil,
            body_file: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "package" => package,
              "title" => title,
              "expected" => expected,
              "actual" => actual,
              "steps" => steps,
              "body_file" => body_file,
              "dry_run" => dry_run,
              "yes" => yes
            }
            call("anfs.bug.new", params, &)
          end

          # Print the diagnostics block only
          #
          # Print the diagnostics block only: versions, sources, packages, the log's failures
          #
          # Method anfs.bug.diag (anfs bug diag). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def diag(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("anfs.bug.diag", params, &)
          end

          # Can this machine create a report
          #
          # Can this machine create a report: one ok or fail row per item; exit 1
          # when one fails
          #
          # Method anfs.bug.check (anfs bug check). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param check [String, Array<String>] Only the rows whose check matches: globs (--check=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<CheckResult>] a row each: the fields are CheckResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            yes: nil,
            check: nil,
            status: nil,
            detail: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "check" => check,
              "status" => status,
              "detail" => detail,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.bug.check", params, &)
          end

          # A report's status: open, fixed or available
          #
          # open, fixed (not yet in this host's checkout) or available; exit 0
          # when available, 1 otherwise, 2 for an unknown id
          #
          # Method anfs.bug.status (anfs bug status). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def status(
            id:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "id" => id
            }
            call("anfs.bug.status", params, &)
          end

          # The reports: BUG STATUS PACKAGE TITLE AGE
          #
          # The reports where ANFS_REPORT_TO keeps them: BUG STATUS PACKAGE TITLE AGE,
          # STATUS as report status says. A file: its entries in order (AGE in days, from the
          # id). github: the issues of the package's source repo (gh issue list, read-only,
          # the newest 100), oldest first. --package=PKG (<org>/<name>, or a name): on the
          # repo of the source holding it (default anfs/kernel's); --status=open: only the open ones
          #
          # Method anfs.bug.list (anfs bug list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            id: nil,
            status: nil,
            package: nil,
            title: nil,
            age: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "id" => id,
              "status" => status,
              "package" => package,
              "title" => title,
              "age" => age,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.bug.list", params, &)
          end

          # Print a report: its record (a file's), or the GitHub issue
          #
          # Print a report: its record (a file's), or the GitHub issue. A report created on
          # another host (a bus joining hosts): from its report.created event in this host's
          # log (the title, package and summary; the diagnostics stay on that host)
          #
          # Method anfs.bug.show (anfs bug show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param host [String, Numeric] The host it was created on (default: this one, else the one whose
          #   event names it) (HOST)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            id:,
            host: nil,
            yes: nil,
            &
          )
            params = {
              "host" => host,
              "yes" => yes,
              "id" => id
            }
            call("anfs.bug.show", params, &)
          end

          # Record the commit that fixes a report and close it
          #
          # Record the commit that fixes a report and close it; with --reason and no
          # commit, close it with no fix (not a bug)
          #
          # Method anfs.bug.close (anfs bug close). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param commit [String, Numeric] The fix (SHA)
          # @param source [String, Numeric] The source the commit is in, its id (default: the report's repo's,
          #   or anfs/kernel) (SOURCE)
          # @param reason [String, Numeric] Why, one line (required without --commit) (TEXT)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def close(
            id:,
            commit: nil,
            source: nil,
            reason: nil,
            yes: nil,
            &
          )
            params = {
              "commit" => commit,
              "source" => source,
              "reason" => reason,
              "yes" => yes,
              "id" => id
            }
            call("anfs.bug.close", params, &)
          end

          # Open a closed report again (a close that was wrong)
          #
          # Method anfs.bug.reopen (anfs bug reopen). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param reason [String, Numeric] Why, one line (TEXT)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reopen(
            id:,
            reason: nil,
            yes: nil,
            &
          )
            params = {
              "reason" => reason,
              "yes" => yes,
              "id" => id
            }
            call("anfs.bug.reopen", params, &)
          end

          # Add a note to a report
          #
          # Add a note to a report: a file's record gets it at its end, under a
          # dated heading; github: an issue comment
          #
          # Method anfs.bug.note (anfs bug note). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param body_file [String, Numeric] The note (- reads stdin) (FILE)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def note(
            id:,
            body_file: nil,
            yes: nil,
            &
          )
            params = {
              "body_file" => body_file,
              "yes" => yes,
              "id" => id
            }
            call("anfs.bug.note", params, &)
          end

          # Wait until a report's fix is available here
          #
          # Wait until the fix is available here (exit 0), or the timeout (1); 2 for
          # an unknown id. Waits on events: the state is read again on the report's
          # report.closed and on each source.updated (anfs source update), never on a
          # timer. A GitHub issue closed by hand is seen at the next source.updated.
          # The bare form: wsm event ls -f --once --type report.closed --subject <id>
          #
          # Method anfs.bug.wait (anfs bug wait). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param timeout [String, Numeric] Give up after this long (default 3600) (SECS)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def wait(
            id:,
            timeout: nil,
            yes: nil,
            &
          )
            params = {
              "timeout" => timeout,
              "yes" => yes,
              "id" => id
            }
            call("anfs.bug.wait", params, &)
          end
        end

        # anfs event: 2 methods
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

          # The event log's events, oldest first
          #
          # The events of every space and the machine scope (no SPEC, or --all), or the
          # spaces SPEC names (resolved by wsm: an id is that space, x/ the subtree), oldest first: EVENT (time,
          # type), SUBJECT,
          # SPACE, BY, and HOST (where it was written) when the events shown come
          # from more than one host (a bus joining hosts). -f keeps printing new ones; -f --once ends at the
          # first match (how an agent waits: wsm event ls -f --once
          # --type report.closed --subject <report id>). The list flags filter
          # them: --type (short, report.*, or full, io.anfs.report.*), --domain
          # (the type without its verb: package, report), --severity (debug,
          # info, warn, error; warn+ is warn and above), --subject, --space,
          # --source, --by (the actor and its role), --actor, --host; --json is
          # the lines as stored. An event with no severity has its verb's:
          # failed, refused and denied are error, the rest info
          #
          # Method anfs.event.list (anfs event list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)
          #   (WHEN)
          # @param after [String, Numeric] Only events after this event id, by id order, not log position: a
          #   line can arrive late with an older id (a run's own events, another layer's); to resume without a
          #   gap, use --cursor (ID)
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
          # @param spec [String, Numeric, Array<String, Numeric>] (the argument [spec...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            since: nil,
            after: nil,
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
            spec: nil,
            &
          )
            params = {
              "since" => since,
              "after" => after,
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
              "spec" => spec
            }
            call("anfs.event.list", params, &)
          end

          # Check the event log against the event spec
          #
          # Check the event log of every space and the machine scope (no
          # argument, or --all), of the spaces SPEC names, against the event spec (anfs-io/events:
          # SPEC.md), every month file, the recorder's .bus.jsonl included, or the FILEs
          # given (- is stdin): FILE:LINE RULE message per problem, then a count. Exit 1
          # when a line is invalid (noncanonical only flags one). Runs anfsd validate:
          # the validator is anfsd's (anfs/anfsd)
          #
          # Method anfs.event.validate (anfs event validate). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every space and the machine scope (what no argument means)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec_or_file [String, Numeric, Array<String, Numeric>] (the argument [spec-or-file...])
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            yes: nil,
            spec_or_file: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "spec_or_file" => spec_or_file
            }
            call("anfs.event.validate", params, &)
          end
        end

        # anfs config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of anfs.config.list: a row with the fields file (String, nil), from (String, nil), name
          # (String, nil), tool (String, nil), value (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            file: nil,
            from: nil,
            name: nil,
            tool: nil,
            value: nil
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
          # @param all [Boolean] Every installed tool's, with a TOOL column
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
            sort: nil,
            columns: nil,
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
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method anfs.config.get (anfs config get). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def get(
            setting:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "setting" => setting
            }
            call("anfs.config.get", params, &)
          end

          # Set settings in anfs.local.env (NAME=VALUE)
          #
          # Method anfs.config.set (anfs config set). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def set(
            assignment:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "assignment" => assignment
            }
            call("anfs.config.set", params, &)
          end

          # Take settings out of anfs.local.env
          #
          # Method anfs.config.unset (anfs config unset). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def unset(
            setting:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "setting" => setting
            }
            call("anfs.config.unset", params, &)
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
          # @param range [String, Numeric] (the argument [range])
          # @return [Array<DiffResult>] a row each: the fields are DiffResult's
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
              "range" => range
            }
            call("anfs.git.diff", params, &)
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<StatusResult>] a row each: the fields are StatusResult's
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
              "pattern" => pattern
            }
            call("anfs.git.status", params, &)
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
          # @param hook [String, Numeric] (required; the argument hook)
          # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            hook:,
            repo: nil,
            yes: nil,
            arg: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "hook" => hook,
              "arg" => arg
            }
            call("anfs.git.check", params, &)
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
            # @param name [String, Numeric] (the argument [name])
            # @return [Array<ListResult>] a row each: the fields are ListResult's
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
                "name" => name
              }
              call("anfs.git.history.list", params, &)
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
              call("anfs.git.history.show", params, &)
            end
          end
        end

        # the bus: NATS with JetStream and anfsd, as services of yours
        #
        # The tool anfs bus (anfs/anfsd). anfs bus: 8 methods, the groups git.
        class Bus < ::Anfs::SDK::Tool
          # The anfs bus git commands
          def git
            @git ||= Git.new(@client)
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
          # Each part of the bus: nats, jetstream (the stream ANFS), anfsd, the
          # shipper's lag, the recorder (direct publishes into the log), dispatch (rules, runs), the harnesses
          # the rules use, podman
          # when pcm is installed (its events followed), notify (OS notifications), linger on Linux, the inbox
          # (what waits on you), and a
          # post-merge row per source (the suite on main after it moved: running, the last result, its report);
          # exit 1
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<StatusResult>] a row each: the fields are StatusResult's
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
              "pattern" => pattern
            }
            call("anfs.bus.status", params, &)
          end

          # Start NATS and anfsd, or the one named
          #
          # Method anfs.bus.start (anfs bus start). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def start(
            yes: nil,
            service: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service
            }
            call("anfs.bus.start", params, &)
          end

          # Stop anfsd and NATS, or the one named
          #
          # Stop anfsd and NATS, or the one named (they start again at the next login)
          #
          # Method anfs.bus.stop (anfs bus stop). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def stop(
            yes: nil,
            service: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service
            }
            call("anfs.bus.stop", params, &)
          end

          # Write the service again and restart it
          #
          # Write the service again and restart it (nats: server.conf from nats.env
          # first; anfsd: ANFSD_BIN or the release), both when none is named
          #
          # Method anfs.bus.restart (anfs bus restart). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def restart(
            yes: nil,
            service: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service
            }
            call("anfs.bus.restart", params, &)
          end

          # Ask anfsd to read the dispatch rules again; nats: settings and joins
          #
          # anfsd (the default): SIGHUP, it reads the dispatch rules again. nats:
          # server.conf rendered from nats.env and the device joins (anfs/dvm: dvm
          # approve and revoke run it), then SIGHUP to NATS, which takes it without
          # dropping a connection; anfsd is restarted when link.env changed (the
          # sources and hubs it reads at its start)
          #
          # Method anfs.bus.reload (anfs bus reload). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reload(
            yes: nil,
            service: nil,
            &
          )
            params = {
              "yes" => yes,
              "service" => service
            }
            call("anfs.bus.reload", params, &)
          end

          # The services' log: the files (macOS) or the journal (Linux)
          #
          # Method anfs.bus.logs (anfs bus logs). Grant: read, write with follow. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep printing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Numeric] (the argument [service])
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
            call("anfs.bus.logs", params, &)
          end

          # Try a notification through the running anfsd
          #
          # Try a notification through the running anfsd: a notify.test event in
          # the machine scope goes through the shipper, the stream and anfsd's notify
          # sink to anfs notify, whatever the spaces' rules turn on. It waits for
          # what came of it: sent (exit 0), or dropped or failed and why (exit 1).
          # On a leaf the hub tells you: it is published, not waited for
          #
          # Method anfs.bus.test_notify (anfs bus test-notify). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param wait [String, Numeric] How long to wait for anfsd (default 30) (SECONDS)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def test_notify(
            wait: nil,
            yes: nil,
            &
          )
            params = {
              "wait" => wait,
              "yes" => yes
            }
            call("anfs.bus.test_notify", params, &)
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
            call("anfs.bus.nats", params, &)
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
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>] a row each: the fields are DiffResult's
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
                "range" => range
              }
              call("anfs.bus.git.diff", params, &)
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
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>] a row each: the fields are StatusResult's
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
                "pattern" => pattern
              }
              call("anfs.bus.git.status", params, &)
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
            # @param hook [String, Numeric] (required; the argument hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "hook" => hook,
                "arg" => arg
              }
              call("anfs.bus.git.check", params, &)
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
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>] a row each: the fields are ListResult's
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
                  "name" => name
                }
                call("anfs.bus.git.history.list", params, &)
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
                call("anfs.bus.git.history.show", params, &)
              end
            end
          end
        end

        # callbacks: who listens to which tool's, with which handler
        #
        # The tool anfs callback (anfs/tool). anfs callback: 1 method, the groups git.
        class Callback < ::Anfs::SDK::Tool
          # The anfs callback git commands
          def git
            @git ||= Git.new(@client)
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
              "pattern" => pattern
            }
            call("anfs.callback.list", params, &)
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
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>] a row each: the fields are DiffResult's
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
                "range" => range
              }
              call("anfs.callback.git.diff", params, &)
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
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>] a row each: the fields are StatusResult's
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
                "pattern" => pattern
              }
              call("anfs.callback.git.status", params, &)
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
            # @param hook [String, Numeric] (required; the argument hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "hook" => hook,
                "arg" => arg
              }
              call("anfs.callback.git.check", params, &)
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
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>] a row each: the fields are ListResult's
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
                  "name" => name
                }
                call("anfs.callback.git.history.list", params, &)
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
                call("anfs.callback.git.history.show", params, &)
              end
            end
          end
        end

        # what waits on the person: approvals and unhandled dispatch work
        #
        # The tool anfs inbox (anfs/anfsd). anfs inbox: 8 methods, the groups git.
        class Inbox < ::Anfs::SDK::Tool
          # The anfs inbox git commands
          def git
            @git ||= Git.new(@client)
          end

          # The result of anfs.inbox.list: a row with the fields age (String, nil), full_id (String, nil), id
          # (String, nil), kind (String, nil), run (String, nil), space (String, nil), state (String, nil),
          # status (String, nil), step (String, nil), what (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            full_id: nil,
            id: nil,
            kind: nil,
            run: nil,
            space: nil,
            state: nil,
            status: nil,
            step: nil,
            what: nil
          )

          # What waits on you: approvals and unhandled dispatch work
          #
          # What waits on you: ITEM STEP SPACE WHAT RUN AGE STATUS. Approvals (merge,
          # install, push, policy) and unhandled dispatch work (STEP dispatch: an event a rule
          # rejected for stale, loop, its queue or rate, or still holds; a run whose verify:
          # failed again, or that needs your decision). --all: the last 30 days, answered and
          # dismissed too. On a terminal a count follows (3 waiting)
          #
          # Method anfs.inbox.list (anfs inbox list; aliases: ls). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] The last 30 days
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param step [String, Array<String>] Only the rows whose step matches: globs (--step=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param what [String, Array<String>] Only the rows whose what matches: globs (--what=GLOBS)
          # @param run [String, Array<String>] Only the rows whose run matches: globs (--run=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param full_id [String, Array<String>] Only the rows whose full_id matches: globs (--full_id=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            id: nil,
            step: nil,
            space: nil,
            what: nil,
            run: nil,
            age: nil,
            status: nil,
            full_id: nil,
            kind: nil,
            state: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "id" => id,
              "step" => step,
              "space" => space,
              "what" => what,
              "run" => run,
              "age" => age,
              "status" => status,
              "full_id" => full_id,
              "kind" => kind,
              "state" => state,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.inbox.list", params, &)
          end

          # One item: why it is yours, its run, its commits
          #
          # One item: the step and why it is yours, the trigger, the run and its summary,
          # per repo the commits and the diffstat, verify:'s result, the exact commands approve
          # runs, then what follows
          #
          # Method anfs.inbox.show (anfs inbox show). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param diff [Boolean] The full diff
          # @param log [Boolean] The run's log (agm run logs)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            id:,
            diff: nil,
            log: nil,
            yes: nil,
            &
          )
            params = {
              "diff" => diff,
              "log" => log,
              "yes" => yes,
              "id" => id
            }
            call("anfs.inbox.show", params, &)
          end

          # Give approvals: anfsd performs each step
          #
          # Give approvals: anfsd performs each with the commands show lists, then this
          # says what happened per step (merged, installed, the failure and its log), what is left
          # by hand and what follows (the next approval). Exit 1 when a step failed. A policy
          # change, a push under push: person and --through push are typed back at the terminal
          # (never with -y)
          #
          # Method anfs.inbox.approve (anfs inbox approve). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param through [String, Numeric] Also give the run's later steps now (install, push) (STEP)
          # @param via [String, Numeric] Who answers through (cli; ui: the ui's grant) (VIA)
          # @param wait [String, Numeric] How long to wait for anfsd to perform it (default 60; 0: do not wait)
          #   (SECONDS)
          # @param yes [Boolean] Do not ask
          # @param id [String, Numeric, Array<String, Numeric>] (required; the argument id...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def approve(
            id:,
            through: nil,
            via: nil,
            wait: nil,
            yes: nil,
            &
          )
            params = {
              "through" => through,
              "via" => via,
              "wait" => wait,
              "yes" => yes,
              "id" => id
            }
            call("anfs.inbox.approve", params, &)
          end

          # Refuse an approval: the run ends canceled, its job stays
          #
          # Method anfs.inbox.refuse (anfs inbox refuse). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param reason [String, Numeric] Why (TEXT)
          # @param via [String, Numeric] cli or ui (VIA)
          # @param wait [String, Numeric] How long to wait for anfsd to record it (default 60; 0: do not wait)
          #   (SECONDS)
          # @param yes [Boolean] Do not ask
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def refuse(
            id:,
            reason: nil,
            via: nil,
            wait: nil,
            yes: nil,
            &
          )
            params = {
              "reason" => reason,
              "via" => via,
              "wait" => wait,
              "yes" => yes,
              "id" => id
            }
            call("anfs.inbox.refuse", params, &)
          end

          # Ask for a step of a job worked in by hand
          #
          # Ask for a step of a job worked in by hand (no run, no verify:): merge, install
          # or push, the person's to answer. Asked in a space (at or below its directory), it is
          # that space's: its events are in the space's log, where its coordinator listens
          #
          # Method anfs.inbox.ask (anfs inbox ask). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job (anfs work list) (JOB)
          # @param repo [String, Numeric, Array<String, Numeric>] One of its repos (again for more) (REPO;
          #   repeatable)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param step [String, Numeric] (required; the argument step)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ask(
            step:,
            job: nil,
            repo: nil,
            yes: nil,
            &
          )
            params = {
              "job" => job,
              "repo" => repo && Array(repo),
              "yes" => yes,
              "step" => step
            }
            call("anfs.inbox.ask", params, &)
          end

          # Unhandled work: a run of the event after all
          #
          # Unhandled work: a run of the event after all (agm redispatch: stale,
          # rate and loop skipped; a run held for the rate leaves that hold; after a failed
          # verify: or a decision, it continues in the job)
          #
          # Method anfs.inbox.redispatch (anfs inbox redispatch). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param note [String, Numeric] Appended to the run's prompt (what you decided) (TEXT)
          # @param yes [Boolean] Do not ask
          # @param id [String, Numeric, Array<String, Numeric>] (required; the argument id...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def redispatch(
            id:,
            note: nil,
            yes: nil,
            &
          )
            params = {
              "note" => note,
              "yes" => yes,
              "id" => id
            }
            call("anfs.inbox.redispatch", params, &)
          end

          # Unhandled work: nobody will handle it
          #
          # Unhandled work: nobody will handle it (recorded with you; a held run is
          # canceled)
          #
          # Method anfs.inbox.dismiss (anfs inbox dismiss). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param reason [String, Numeric] Why (TEXT)
          # @param via [String, Numeric] cli or ui (VIA)
          # @param yes [Boolean] Do not ask
          # @param id [String, Numeric, Array<String, Numeric>] (required; the argument id...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def dismiss(
            id:,
            reason: nil,
            via: nil,
            yes: nil,
            &
          )
            params = {
              "reason" => reason,
              "via" => via,
              "yes" => yes,
              "id" => id
            }
            call("anfs.inbox.dismiss", params, &)
          end

          # What waits, counted per space (anfsd's summary of the inbox)
          #
          # What waits on you, counted per space: the total, and per space its
          # approvals, its unhandled work, the oldest and the first two items. --json is
          # anfsd's summary as it keeps it, one line: {"v":1,"total":N,"spaces":{"<space id>":
          # {"space","approvals","unhandled","oldest","items"}}}, its keys in that order (a
          # session's prompt hook reads it without a JSON parser)
          #
          # Method anfs.inbox.summary (anfs inbox summary). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def summary(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("anfs.inbox.summary", params, &)
          end

          # anfs inbox git: 3 methods, the groups history
          class Git < ::Anfs::SDK::Tool
            # The anfs inbox git history commands
            def history
              @history ||= History.new(@client)
            end

            # The result of anfs.inbox.git.diff: a row with the fields files (Numeric, nil), note (String, nil),
            # record (String, nil), status (String, nil).
            DiffResult = ::Anfs::SDK::Result.define(
              files: nil,
              note: nil,
              record: nil,
              status: nil
            )

            # The result of anfs.inbox.git.status: a row with the fields files (Array<String>), record (String,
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
            # Method anfs.inbox.git.diff (anfs inbox git diff). Grant: read. Package: anfs/anfsd.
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
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>] a row each: the fields are DiffResult's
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
                "range" => range
              }
              call("anfs.inbox.git.diff", params, &)
            end

            # Its records with uncommitted changes
            #
            # Each record whose files have changes not committed, staged or not, or are
            # new: STATUS changed, new or removed; --json also its files.
            #
            # Method anfs.inbox.git.status (anfs inbox git status). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
            # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>] a row each: the fields are StatusResult's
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
                "pattern" => pattern
              }
              call("anfs.inbox.git.status", params, &)
            end

            # Its checks at a git hook: pre-commit, commit-msg, pre-push
            #
            # What it checks of a commit or a push being made, as the hook runner
            # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
            # the message's file). Most tools have none: nothing, exit 0. 1: refused.
            #
            # Method anfs.inbox.git.check (anfs inbox git check). Grant: read. Package: anfs/anfsd.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param hook [String, Numeric] (required; the argument hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "hook" => hook,
                "arg" => arg
              }
              call("anfs.inbox.git.check", params, &)
            end

            # anfs inbox git history: 2 methods
            class History < ::Anfs::SDK::Tool
              # The result of anfs.inbox.git.history.list: a row with the fields author (String, nil), commit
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

              # The result of anfs.inbox.git.history.show: the object with the fields author (String, nil), body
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
              # Method anfs.inbox.git.history.list (anfs inbox git history list; aliases: ls). Grant: read. Package:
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
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>] a row each: the fields are ListResult's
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
                  "name" => name
                }
                call("anfs.inbox.git.history.list", params, &)
              end

              # One commit as its records: what it changed of each
              #
              # The commit's subject, body and trailers, then each of its records it
              # changed: its status (added, changed, removed) and a summary.
              #
              # Method anfs.inbox.git.history.show (anfs inbox git history show). Grant: read. Package: anfs/anfsd.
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
                call("anfs.inbox.git.history.show", params, &)
              end
            end
          end
        end

        # tools: write a new one to the standard, and check them
        #
        # The tool anfs tool (anfs/tool). anfs tool: 2 methods, the groups git.
        class Tool < ::Anfs::SDK::Tool
          # The anfs tool git commands
          def git
            @git ||= Git.new(@client)
          end

          # The result of anfs.tool.check: a row with the fields check (String, nil), detail (String, nil),
          # package (String, nil), rule (String, nil), status (String, nil).
          CheckResult = ::Anfs::SDK::Result.define(
            check: nil,
            detail: nil,
            package: nil,
            rule: nil,
            status: nil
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
          # Method anfs.tool.new (anfs tool new). Grant: write. Package: anfs/tool.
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
          def new(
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
            call("anfs.tool.new", params, &)
          end

          # Check tools against the standard: CHECK STATUS DETAIL
          #
          # Check packages' tools against the standard's mechanical rules, each
          # tool run in a temp HOME: package.yml, the description, the libraries,
          # settings, tests, completion, no Error: lines, the help's levels and
          # widths, the bare help's time, an unknown command, --json, a list in
          # 80 columns, no colour piped. ok, fail, warn, skip; exit 1 on a fail.
          #
          # Method anfs.tool.check (anfs tool check). Grant: read. Package: anfs/tool.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param check [String, Array<String>] Only the rows whose check matches: globs (--check=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param package_arg [String, Numeric, Array<String, Numeric>] A package (a name, <org>/<name>, or its
          #   directory) (required; the argument package...)
          # @return [Array<CheckResult>] a row each: the fields are CheckResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            package_arg:,
            yes: nil,
            check: nil,
            status: nil,
            detail: nil,
            package: nil,
            rule: nil,
            sort: nil,
            columns: nil,
            &
          )
            params = {
              "yes" => yes,
              "check" => check,
              "status" => status,
              "detail" => detail,
              "package" => package,
              "rule" => rule,
              "sort" => sort,
              "columns" => columns,
              "package_arg" => package_arg
            }
            call("anfs.tool.check", params, &)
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
            # @param range [String, Numeric] (the argument [range])
            # @return [Array<DiffResult>] a row each: the fields are DiffResult's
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
                "range" => range
              }
              call("anfs.tool.git.diff", params, &)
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
            # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
            #   argument [pattern...])
            # @return [Array<StatusResult>] a row each: the fields are StatusResult's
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
                "pattern" => pattern
              }
              call("anfs.tool.git.status", params, &)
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
            # @param hook [String, Numeric] (required; the argument hook)
            # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
            # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def check(
              hook:,
              repo: nil,
              yes: nil,
              arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "hook" => hook,
                "arg" => arg
              }
              call("anfs.tool.git.check", params, &)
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
              # @param name [String, Numeric] (the argument [name])
              # @return [Array<ListResult>] a row each: the fields are ListResult's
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
                  "name" => name
                }
                call("anfs.tool.git.history.list", params, &)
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
                call("anfs.tool.git.history.show", params, &)
              end
            end
          end
        end
      end
    end
  end
end
