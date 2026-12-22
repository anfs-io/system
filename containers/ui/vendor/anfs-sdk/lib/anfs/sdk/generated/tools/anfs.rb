# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0-dev.7) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the toolkit: stacks of packages, containers, VMs, skills and spaces
      #
      # The tool anfs. anfs: 12 methods, the groups organization, catalog, source, callback, shell,
      # tool, report, interaction, event, config, agent, bus, hook, inbox, work.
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

        # The anfs callback commands
        def callback
          @callback ||= Callback.new(@client)
        end

        # The anfs shell commands
        def shell
          @shell ||= Shell.new(@client)
        end

        # The anfs tool commands
        def tool
          @tool ||= Tool.new(@client)
        end

        # The anfs report commands
        def report
          @report ||= Report.new(@client)
        end

        # The anfs interaction commands
        def interaction
          @interaction ||= Interaction.new(@client)
        end

        # The anfs event commands
        def event
          @event ||= Event.new(@client)
        end

        # The anfs config commands
        def config
          @config ||= Config.new(@client)
        end

        # The anfs agent commands
        def agent
          @agent ||= Agent.new(@client)
        end

        # The anfs bus commands
        def bus
          @bus ||= Bus.new(@client)
        end

        # The anfs hook commands
        def hook
          @hook ||= Hook.new(@client)
        end

        # The anfs inbox commands
        def inbox
          @inbox ||= Inbox.new(@client)
        end

        # The anfs work commands
        def work
          @work ||= Work.new(@client)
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

        # The result of anfs.list: a row with the fields stack (String, nil), status (String, nil), version
        # (String, nil).
        ListResult = ::Anfs::SDK::Result.define(
          stack: nil,
          status: nil,
          version: nil
        )

        # The result of anfs.show: a row with the fields actual (String, nil), declared (String, nil), from
        # (String, nil), kind (String, nil), resource (String, nil).
        ShowResult = ::Anfs::SDK::Result.define(
          actual: nil,
          declared: nil,
          from: nil,
          kind: nil,
          resource: nil
        )

        # The result of anfs.onboard: a row with the fields detail (String, nil), package (String, nil),
        # status (String, nil), step (String, nil).
        OnboardResult = ::Anfs::SDK::Result.define(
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

        # Every stack in every source: STACK STATUS VERSION
        #
        # Every stack in every source: STACK STATUS VERSION (installed, partial, -)
        #
        # Method anfs.list (anfs list; aliases: ls). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param stack [String, Array<String>] Only the rows whose stack matches: globs (--stack=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<ListResult>] a row each: the fields are ListResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def list(
          yes: nil,
          stack: nil,
          status: nil,
          version: nil,
          sort: nil,
          columns: nil,
          pattern: nil,
          &
        )
          params = {
            "yes" => yes,
            "stack" => stack,
            "status" => status,
            "version" => version,
            "sort" => sort,
            "columns" => columns,
            "pattern" => pattern
          }
          call("anfs.list", params, &)
        end

        # A stack's resources, in install order, and their status
        #
        # A stack's resources through the stacks it depends on, in install
        # order: declared and actual status, and the stack that brought each in
        #
        # Method anfs.show (anfs show). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param resource [String, Array<String>] Only the rows whose resource matches: globs
        #   (--resource=GLOBS)
        # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
        # @param declared [String, Array<String>] Only the rows whose declared matches: globs
        #   (--declared=GLOBS)
        # @param actual [String, Array<String>] Only the rows whose actual matches: globs (--actual=GLOBS)
        # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param stack [String, Numeric] (required; the argument stack)
        # @return [Array<ShowResult>] a row each: the fields are ShowResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def show(
          stack:,
          yes: nil,
          resource: nil,
          kind: nil,
          declared: nil,
          actual: nil,
          from: nil,
          sort: nil,
          columns: nil,
          &
        )
          params = {
            "yes" => yes,
            "resource" => resource,
            "kind" => kind,
            "declared" => declared,
            "actual" => actual,
            "from" => from,
            "sort" => sort,
            "columns" => columns,
            "stack" => stack
          }
          call("anfs.show", params, &)
        end

        # Install stacks, and the stacks they depend on
        #
        # Install stacks: the stacks they depend on, then packages, skills,
        # spaces, containers and machines, each kind by its tool,
        # then the status: entries. Recorded, for remove.
        #
        # Method anfs.install (anfs install). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask before installing the plan
        # @param target [String, Numeric] Where: host (the default; the only one for now) (TARGET)
        # @param build [Boolean] Only what belongs in an image: packages and skills
        # @param stack [String, Numeric, Array<String, Numeric>] (required; the argument stack...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def install(
          stack:,
          yes: nil,
          target: nil,
          build: nil,
          &
        )
          params = {
            "yes" => yes,
            "target" => target,
            "build" => build,
            "stack" => stack
          }
          call("anfs.install", params, &)
        end

        # Undo stacks: what their install added
        #
        # Undo stacks: what their install put here that was not here before
        # and no other installed stack holds, in reverse order
        #
        # Method anfs.remove (anfs remove; aliases: rm). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask before removing
        # @param target [String, Numeric] Where: host (the default; the only one for now) (TARGET)
        # @param stack [String, Numeric, Array<String, Numeric>] (required; the argument stack...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def remove(
          stack:,
          yes: nil,
          target: nil,
          &
        )
          params = {
            "yes" => yes,
            "target" => target,
            "stack" => stack
          }
          call("anfs.remove", params, &)
        end

        # Print a stack's directory
        #
        # Method anfs.path (anfs path). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param stack [String, Numeric] (required; the argument stack)
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def path(
          stack:,
          yes: nil,
          &
        )
          params = {
            "yes" => yes,
            "stack" => stack
          }
          call("anfs.path", params, &)
        end

        # Make a fresh install yours, step by step
        #
        # Make a fresh install yours, step by step: the steps of the profile
        # onboard-full's packages (your name, an ssh key, GitHub, your repo, a
        # password manager) unless --profile names another (ask: pick one), and
        # of what is installed. Each looks at the machine first, so a rerun does
        # only what is missing. No step named means all of them.
        #
        # --collect asks the questions and writes the answers, acting on nothing;
        # --answers FILE applies them (-y: unattended; -n: says what it would do).
        #
        # Method anfs.onboard (anfs onboard). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param check [Boolean] Only report each step's state (exit 1: one is to do)
        # @param dry_run [Boolean] Say what applying would do; do nothing
        # @param yes [Boolean] Take every proposal and default without asking
        # @param collect [Boolean] Ask the questions, write the answers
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
        # @return [Array<OnboardResult>] a row each: the fields are OnboardResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def onboard(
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
          call("anfs.onboard", params, &)
        end

        # Make the installed anfs yours: core, its packages, the sources, the toolkit
        #
        # Make the installed anfs yours (install.sh runs it after brew install
        # anfs-io/tap/anfs; again is safe): GitHub's host keys, the source core
        # (cloned at the tag of this anfs's release, so the packages and anfs are
        # in step; a pre-release follows main), core's base packages (anfs/ppm,
        # anfs/anfs), your repo (--repo), the other sources, then the toolkit
        # (anfs install system) and any packages named. --dev makes this a
        # developer's machine: ~/.local/bin/{anfs,ppm} and ANFS_LIB are the core
        # checkout's distro/, so a pull of core is live (an installed formula is
        # then ignored). Writes nothing into your shell's config.
        #
        # Method anfs.setup (anfs setup). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param sources [String, Numeric] Link each source DIR has (DIR/<org>/anfs, DIR/<org>/<name>) instead
        #   of cloning it; never pulled (DIR)
        # @param repo [String, Numeric] Your customization repo (a git URL or a path), highest priority (URL)
        # @param as [String, Numeric] --repo's organisation name (default: its GitHub owner, or its
        #   directory's name); the name its organization.yml declares (NAME)
        # @param base [Boolean] Only core and its base packages: no other source, no toolkit
        # @param dev [Boolean] Run core's checkout: its distro/ commands and library (ANFS_LIB)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Numeric, Array<String, Numeric>] (the argument [package...])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def setup(
          sources: nil,
          repo: nil,
          as: nil,
          base: nil,
          dev: nil,
          yes: nil,
          package: nil,
          &
        )
          params = {
            "sources" => sources,
            "repo" => repo,
            "as" => as,
            "base" => base,
            "dev" => dev,
            "yes" => yes,
            "package" => package
          }
          call("anfs.setup", params, &)
        end

        # Print the log every tool writes; of one tool when named
        #
        # Method anfs.log (anfs log). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param follow [Boolean] Keep printing as it grows
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param tool [String, Numeric] (the argument [tool])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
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

        # anfs catalog: 1 method
        class Catalog < ::Anfs::SDK::Tool
          # The result of anfs.catalog.list: a row with the fields categories (Array<String>), description
          # (String, nil), error (String, nil), id (String, nil), implementations (Hash, nil), name (String,
          # nil), organization (String, nil), path (String, nil), provider (String, nil), source (String, nil),
          # spec (Hash, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            categories: :array,
            description: nil,
            error: nil,
            id: nil,
            implementations: nil,
            name: nil,
            organization: nil,
            path: nil,
            provider: nil,
            source: nil,
            spec: nil,
            status: nil
          )

          # Every blueprint or target, read from the sources
          #
          # Every resource of <kind> (blueprints, targets) in each organisation's
          # sources, in priority order (--organization=<org>: one's only): its id
          # <org>/<name>, its status (refused: two of its organisation's sources
          # define the name, or its file cannot be read), the source it comes from
          # and what it says of itself. --json has its file as JSON (spec), its
          # directory, why it is refused, and its implementations (each folder of
          # it that holds files, with them). Read only: applying them is another
          # tool's
          #
          # Method anfs.catalog.list (anfs catalog list). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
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
          # @param kind [String, Numeric] blueprints or targets (required; the argument kind)
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            kind:,
            yes: nil,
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
            &
          )
            params = {
              "yes" => yes,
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
              "kind" => kind
            }
            call("anfs.catalog.list", params, &)
          end
        end

        # anfs source: 9 methods
        class Source < ::Anfs::SDK::Tool
          # The result of anfs.source.list: a row with the fields ahead (Numeric, nil), behind (Numeric, nil),
          # branch (String, nil), clone (Boolean, nil), fetched (String, nil), fetched_ago (String, nil), layer
          # (String, nil), organization (String, nil), origin (String, nil), path (String, nil), priority
          # (Numeric, nil), provides (Array<String>), ref (String, nil), resolve (String, nil), source (String,
          # nil), status (String, nil), ui (Boolean, nil), upstream (String, nil), url (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            behind: nil,
            branch: nil,
            clone: nil,
            fetched: nil,
            fetched_ago: nil,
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
          # (Hash), fetched (String, nil), fetched_ago (String, nil), layer (String, nil), link (String, nil),
          # linked (Boolean, nil), organization (String, nil), origin (String, nil), path (String, nil),
          # priority (Numeric, nil), provides (Array<String>), ref (String, nil), resolve (String, nil), source
          # (String, nil), status (String, nil), ui (Boolean, nil), untracked (Numeric, nil), upstream (String,
          # nil), url (String, nil).
          #
          # ShowResult::Commit: date (String, nil), sha (String, nil), subject (String, nil).
          #
          # ShowResult::Counts: blueprints (Numeric, nil), containers (Numeric, nil), devices (Numeric, nil),
          # images (Numeric, nil), isos (Numeric, nil), machines (Numeric, nil), packages (Numeric, nil),
          # releases (Numeric, nil), reports (Numeric, nil), skills (Numeric, nil), spaces (Numeric, nil),
          # stacks (Numeric, nil), targets (Numeric, nil).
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
              devices: nil,
              images: nil,
              isos: nil,
              machines: nil,
              packages: nil,
              releases: nil,
              reports: nil,
              skills: nil,
              spaces: nil,
              stacks: nil,
              targets: nil
            ),
            fetched: nil,
            fetched_ago: nil,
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
          # the organisation's label on this machine is refused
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
          # changes still pushes its commits. Name sources, or --all. A push the
          # pre-push hook refused with "bumped: push again" (it committed the
          # version bumps) is pushed once more, once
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

        # anfs callback: 1 method
        class Callback < ::Anfs::SDK::Tool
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
          # Method anfs.callback.list (anfs callback list). Grant: write.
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

        # anfs tool: 2 methods
        class Tool < ::Anfs::SDK::Tool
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
          # there (73).
          #
          # Method anfs.tool.new (anfs tool new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source to write into: its id (rjayroach, anfs/kernel), or a
          #   directory (default: your own) (SOURCE)
          # @param description [String, Numeric] One line, under 80 characters, for package.yml and the help
          #   (TEXT)
          # @param records [Boolean] With install and remove that record who asked (record.sh, --by)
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
            yes: nil,
            &
          )
            params = {
              "source" => source,
              "description" => description,
              "records" => records,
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
          # Method anfs.tool.check (anfs tool check). Grant: write.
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
        end

        # anfs report: 10 methods
        class Report < ::Anfs::SDK::Tool
          # The result of anfs.report.check: a row with the fields check (String, nil), detail (String, nil),
          # status (String, nil).
          CheckResult = ::Anfs::SDK::Result.define(
            check: nil,
            detail: nil,
            status: nil
          )

          # The result of anfs.report.list: a row with the fields age (String, nil), id (String, nil), package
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
          # Method anfs.report.new (anfs report new). Grant: write.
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
            call("anfs.report.new", params, &)
          end

          # Print the diagnostics block only
          #
          # Print the diagnostics block only: versions, sources, packages, the log's failures
          #
          # Method anfs.report.diag (anfs report diag). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def diag(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("anfs.report.diag", params, &)
          end

          # Can this machine create a report
          #
          # Can this machine create a report: one ok or fail row per item; exit 1
          # when one fails
          #
          # Method anfs.report.check (anfs report check). Grant: write.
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
            call("anfs.report.check", params, &)
          end

          # A report's status: open, fixed or available
          #
          # open, fixed (not yet in this host's checkout) or available; exit 0
          # when available, 1 otherwise, 2 for an unknown id
          #
          # Method anfs.report.status (anfs report status). Grant: read.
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
            call("anfs.report.status", params, &)
          end

          # The reports: BUG STATUS PACKAGE TITLE AGE
          #
          # The reports where ANFS_REPORT_TO keeps them: BUG STATUS PACKAGE TITLE AGE,
          # STATUS as report status says. A file: its entries in order (AGE in days, from the
          # id). github: the issues of the package's source repo (gh issue list, read-only,
          # the newest 100), oldest first. --package=PKG (<org>/<name>, or a name): on the
          # repo of the source holding it (default anfs/kernel's); --status=open: only the open ones
          #
          # Method anfs.report.list (anfs report list; aliases: ls). Grant: read.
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
            call("anfs.report.list", params, &)
          end

          # Print a report: its record (a file's), or the GitHub issue
          #
          # Print a report: its record (a file's), or the GitHub issue. A report created on
          # another host (a bus joining hosts): from its report.created event in this host's
          # log (the title, package and summary; the diagnostics stay on that host)
          #
          # Method anfs.report.show (anfs report show). Grant: read.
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
            call("anfs.report.show", params, &)
          end

          # Record the commit that fixes a report and close it
          #
          # Record the commit that fixes a report and close it; with --reason and no
          # commit, close it with no fix (not a bug)
          #
          # Method anfs.report.close (anfs report close). Grant: write.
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
            call("anfs.report.close", params, &)
          end

          # Open a closed report again (a close that was wrong)
          #
          # Method anfs.report.reopen (anfs report reopen). Grant: write.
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
            call("anfs.report.reopen", params, &)
          end

          # Add a note to a report
          #
          # Add a note to a report: a file's record gets it at its end, under a
          # dated heading; github: an issue comment
          #
          # Method anfs.report.note (anfs report note). Grant: write.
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
            call("anfs.report.note", params, &)
          end

          # Wait until a report's fix is available here
          #
          # Wait until the fix is available here (exit 0), or the timeout (1); 2 for
          # an unknown id. Waits on events: the state is read again on the report's
          # report.closed and on each source.updated (anfs source update), never on a
          # timer. A GitHub issue closed by hand is seen at the next source.updated.
          # The bare form: wsm event ls -f --once --type report.closed --subject <id>
          #
          # Method anfs.report.wait (anfs report wait). Grant: write.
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
            call("anfs.report.wait", params, &)
          end
        end

        # anfs interaction: 2 methods
        class Interaction < ::Anfs::SDK::Tool
          # The result of anfs.interaction.list: a row with the fields at (String, nil), kind (String, nil),
          # layers (Array<String>), rot (String, nil), space (String, nil), what (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            at: nil,
            kind: nil,
            layers: :array,
            rot: nil,
            space: nil,
            what: nil
          )

          # Create one candidate
          #
          # Create one candidate: a line appended to
          # ~/.local/state/anfs/interactions/<YYYY-MM>.jsonl, with the space and role it
          # is run from and the session. Changes nothing else and asks nobody. In a
          # dispatched run it prints the line instead (a warning, exit 0)
          #
          # Method anfs.interaction.new (anfs interaction new). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param kind [String, Numeric] ask, dialogue, relay, workaround or other (required)
          #   (INTERACTION-KIND)
          # @param layers [String, Numeric] The layers it is between, comma-separated: anfs,cnfs (required)
          #   (LAYERS)
          # @param what [String, Numeric] What happened, one line (required) (TEXT)
          # @param why [String, Numeric] Why a structured exchange would pay (TEXT)
          # @param cost [String, Numeric] What it cost as it happened: person relays, days waiting, tokens,
          #   rework (TEXT)
          # @param rot [String, Numeric] Return on tokens of a structured exchange: high, medium or low (ROT)
          # @param link [String, Numeric, Array<String, Numeric>] A path, URL or id it is about; may be repeated
          #   (REF; repeatable)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            kind: nil,
            layers: nil,
            what: nil,
            why: nil,
            cost: nil,
            rot: nil,
            link: nil,
            yes: nil,
            &
          )
            params = {
              "kind" => kind,
              "layers" => layers,
              "what" => what,
              "why" => why,
              "cost" => cost,
              "rot" => rot,
              "link" => link && Array(link),
              "yes" => yes
            }
            call("anfs.interaction.new", params, &)
          end

          # The candidates created, newest last
          #
          # The candidates created, newest last: INTERACTION (when it was created) SPACE
          # KIND LAYERS ROT WHAT, then N candidates on a terminal. --json: the records
          # as written
          #
          # Method anfs.interaction.list (anfs interaction list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)
          #   (WHEN)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param at [String, Array<String>] Only the rows whose at matches: globs (--at=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param layers [String, Array<String>] Only the rows whose layers matches: globs (--layers=GLOBS)
          # @param rot [String, Array<String>] Only the rows whose rot matches: globs (--rot=GLOBS)
          # @param what [String, Array<String>] Only the rows whose what matches: globs (--what=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            since: nil,
            yes: nil,
            at: nil,
            space: nil,
            kind: nil,
            layers: nil,
            rot: nil,
            what: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "since" => since,
              "yes" => yes,
              "at" => at,
              "space" => space,
              "kind" => kind,
              "layers" => layers,
              "rot" => rot,
              "what" => what,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.interaction.list", params, &)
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
          # Method anfs.config.get (anfs config get). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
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

        # the runs anfsd's dispatch started, and the rules that start them
        #
        # The tool anfs agent (anfs/anfsd). anfs agent: 11 methods.
        class Agent < ::Anfs::SDK::Tool
          # The result of anfs.agent.list: a row with the fields age (String, nil), harness (String, nil), id
          # (String, nil), job (String, nil), reason (String, nil), role (String, nil), rule (String, nil), run
          # (String, nil), space (String, nil), spent (String, nil), spent_usd (String, nil), state (String,
          # nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            harness: nil,
            id: nil,
            job: nil,
            reason: nil,
            role: nil,
            rule: nil,
            run: nil,
            space: nil,
            spent: nil,
            spent_usd: nil,
            state: nil,
            status: nil
          )

          # The result of anfs.agent.unhandled: a row with the fields age (String, nil), event (String, nil),
          # reason (String, nil), rule (String, nil), space (String, nil), subject (String, nil).
          UnhandledResult = ::Anfs::SDK::Result.define(
            age: nil,
            event: nil,
            reason: nil,
            rule: nil,
            space: nil,
            subject: nil
          )

          # The result of anfs.agent.rules: a row with the fields as (String, nil), harness (String, nil), job
          # (String, nil), on (String, nil), reason (String, nil), rule (String, nil), space (String, nil),
          # space_id (String, nil), status (String, nil), tools (String, nil), tools_from (String, nil).
          RulesResult = ::Anfs::SDK::Result.define(
            as: nil,
            harness: nil,
            job: nil,
            on: nil,
            reason: nil,
            rule: nil,
            space: nil,
            space_id: nil,
            status: nil,
            tools: nil,
            tools_from: nil
          )

          # The result of anfs.agent.status: the object with the fields by (String, nil), paused (Boolean, nil),
          # reason (String, nil), since (String, nil), status (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            by: nil,
            paused: nil,
            reason: nil,
            since: nil,
            status: nil
          )

          # The runs: RUN STATUS RULE ROLE SPACE HARNESS JOB SPENT AGE
          #
          # The runs: RUN STATUS RULE ROLE SPACE HARNESS JOB SPENT AGE. Without --all, the
          # runs not ended and those that ended in the last day; a held run is held:rate or
          # held:queue (anfs agent unhandled: the events no run took). SPENT is what the
          # run cost in USD (~: estimated, its whole allowance; -: nothing recorded)
          #
          # Method anfs.agent.list (anfs agent list; aliases: ls). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every run
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param run [String, Array<String>] Only the rows whose run matches: globs (--run=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param spent [String, Array<String>] Only the rows whose spent matches: globs (--spent=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param spent_usd [String, Array<String>] Only the rows whose spent_usd matches: globs
          #   (--spent_usd=GLOBS)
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
            run: nil,
            status: nil,
            rule: nil,
            role: nil,
            space: nil,
            harness: nil,
            job: nil,
            spent: nil,
            age: nil,
            id: nil,
            state: nil,
            reason: nil,
            spent_usd: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "run" => run,
              "status" => status,
              "rule" => rule,
              "role" => role,
              "space" => space,
              "harness" => harness,
              "job" => job,
              "spent" => spent,
              "age" => age,
              "id" => id,
              "state" => state,
              "reason" => reason,
              "spent_usd" => spent_usd,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.agent.list", params, &)
          end

          # The events a rule rejected for its queue or rate, never run
          #
          # The events a rule rejected for its queue or its rate and never ran: EVENT
          # SUBJECT RULE (space/rule) REASON AGE (anfs agent redispatch takes them)
          #
          # Method anfs.agent.unhandled (anfs agent unhandled). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param event [String, Array<String>] Only the rows whose event matches: globs (--event=GLOBS)
          # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<UnhandledResult>] a row each: the fields are UnhandledResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def unhandled(
            yes: nil,
            event: nil,
            subject: nil,
            rule: nil,
            reason: nil,
            age: nil,
            space: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "event" => event,
              "subject" => subject,
              "rule" => rule,
              "reason" => reason,
              "age" => age,
              "space" => space,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.agent.unhandled", params, &)
          end

          # A run: its record, the event that started it, its command line, its job
          #
          # Method anfs.agent.show (anfs agent show). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param run [String, Numeric] (required; the argument run)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            run:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "run" => run
            }
            call("anfs.agent.show", params, &)
          end

          # A run's output as text (claude's stream rendered; --json: as written)
          #
          # Method anfs.agent.logs (anfs agent logs). Grant: read, write with follow. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep printing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param run [String, Numeric] (required; the argument run)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            run:,
            follow: nil,
            yes: nil,
            &
          )
            params = {
              "follow" => follow,
              "yes" => yes,
              "run" => run
            }
            call("anfs.agent.logs", params, &)
          end

          # Stop a run
          #
          # Stop a run: the cancel marker, SIGTERM to its process group (a run that is a
          # systemd unit: to every process of the unit), SIGKILL 30 s later; anfsd says
          # run.canceled. A run that has not started is canceled before it starts
          #
          # Method anfs.agent.stop (anfs agent stop). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every run not ended
          # @param yes [Boolean] Do not ask
          # @param run [String, Numeric] (the argument [run])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def stop(
            all: nil,
            yes: nil,
            run: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "run" => run
            }
            call("anfs.agent.stop", params, &)
          end

          # The dispatch rules of the installed spaces
          #
          # The dispatch rules of the installed spaces: RULE STATUS SPACE ON AS HARNESS TOOLS
          # (ok, invalid, disabled, unavailable: valid, but this machine lacks its harness or
          # anfs work, or its harness cannot be held to a tool set; off: the space's
          # dispatcher is none; the reason, overflow and hold in --json). TOOLS is what a run
          # may use: the rule's or its role's tools:, or the read-only default
          #
          # Method anfs.agent.rules (anfs agent rules). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param on [String, Array<String>] Only the rows whose on matches: globs (--on=GLOBS)
          # @param as [String, Array<String>] Only the rows whose as matches: globs (--as=GLOBS)
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param tools [String, Array<String>] Only the rows whose tools matches: globs (--tools=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param space_id [String, Array<String>] Only the rows whose space_id matches: globs
          #   (--space_id=GLOBS)
          # @param tools_from [String, Array<String>] Only the rows whose tools_from matches: globs
          #   (--tools_from=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<RulesResult>] a row each: the fields are RulesResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def rules(
            yes: nil,
            rule: nil,
            status: nil,
            space: nil,
            on: nil,
            as: nil,
            harness: nil,
            tools: nil,
            reason: nil,
            job: nil,
            space_id: nil,
            tools_from: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "rule" => rule,
              "status" => status,
              "space" => space,
              "on" => on,
              "as" => as,
              "harness" => harness,
              "tools" => tools,
              "reason" => reason,
              "job" => job,
              "space_id" => space_id,
              "tools_from" => tools_from,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.agent.rules", params, &)
          end

          # A run for an event after all, found by its id in the log
          #
          # A run for an event after all: the event found by its id in the log,
          # what the rules would do shown, then a request left for anfsd and SIGHUP. The run
          # skips stale, rate and loop (it may still wait for its role's queue). Refused by
          # anfsd: a disabled rule, a space whose dispatcher is none, an event the rule handled
          # (unless --again) or has a run of not ended. With anfsd down the request waits for
          # its start
          #
          # Method anfs.agent.redispatch (anfs agent redispatch). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param again [Boolean] Also when the rule already handled the event (a failed run's second try)
          # @param note [String, Numeric] Appended to the run's prompt (TEXT)
          # @param yes [Boolean] Do not ask
          # @param event [String, Numeric] (required; the argument event)
          # @param rule [String, Numeric] (the argument [rule])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def redispatch(
            event:,
            again: nil,
            note: nil,
            yes: nil,
            rule: nil,
            &
          )
            params = {
              "again" => again,
              "note" => note,
              "yes" => yes,
              "event" => event,
              "rule" => rule
            }
            call("anfs.agent.redispatch", params, &)
          end

          # Start no run until resume (queued runs wait; working ones go on)
          #
          # Pause dispatch: anfsd starts no run until anfs agent resume; what is queued
          # waits, nothing is dropped, working runs go on (anfs agent stop for them). The
          # flag is ~/.local/state/anfsd/paused; anfsd's breaker writes it too, after
          # ANFSD_BREAKER runs failing in a row
          #
          # Method anfs.agent.pause (anfs agent pause). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param reason [String, Numeric] Why (said by anfs bus status and anfsd's log) (TEXT)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def pause(
            reason: nil,
            yes: nil,
            &
          )
            params = {
              "reason" => reason,
              "yes" => yes
            }
            call("anfs.agent.pause", params, &)
          end

          # Start runs again after a pause (or the breaker)
          #
          # Method anfs.agent.resume (anfs agent resume). Grant: write. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def resume(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("anfs.agent.resume", params, &)
          end

          # Whether dispatch is paused, and why
          #
          # Method anfs.agent.status (anfs agent status). Grant: read. Package: anfs/anfsd.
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
            call("anfs.agent.status", params, &)
          end

          # What each rule would do with an event, writing nothing
          #
          # What each rule would do with an event, starting and writing nothing: an event
          # line (--event FILE, - for stdin) or one built from --type, --subject, --data K=V
          # (again for more) and --space; the space.yml files to read instead of the installed
          # spaces' may follow
          #
          # Method anfs.agent.match (anfs agent match). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param args [String, Numeric, Array<String, Numeric>] (the argument [args...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def match(
            yes: nil,
            args: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "args" => args,
              "passthrough" => passthrough
            }
            call("anfs.agent.match", params, &)
          end
        end

        # the bus: NATS with JetStream and anfsd, as services of yours
        #
        # The tool anfs bus (anfs/anfsd). anfs bus: 8 methods.
        class Bus < ::Anfs::SDK::Tool
          # The result of anfs.bus.status: a row with the fields detail (String, nil), service (String, nil),
          # status (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            detail: nil,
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
          # waiting, are not failures; only the rows shown count: anfs bus status nats)
          #
          # Method anfs.bus.status (anfs bus status). Grant: read. Package: anfs/anfsd.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param service [String, Array<String>] Only the rows whose service matches: globs (--service=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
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
        end

        # git hooks: core's hook runner wired into repos, one repo at a time
        #
        # The tool anfs hook (anfs/anfs). anfs hook: 3 methods.
        class Hook < ::Anfs::SDK::Tool
          # The result of anfs.hook.status: a row with the fields hooks (String, nil), path (String, nil), repo
          # (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            hooks: nil,
            path: nil,
            repo: nil
          )

          # Which repos are wired: REPO PATH HOOKS
          #
          # Without names: ANFS_HOOKS_REPOS's. HOOKS is wired, not wired, the old
          # hooks (anfs-dev/dev's: install moves it) or the repo's own core.hooksPath.
          #
          # Method anfs.hook.status (anfs hook status). Grant: read. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Array<String>] Only the rows whose repo matches: globs (--repo=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param hooks [String, Array<String>] Only the rows whose hooks matches: globs (--hooks=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param repo_arg [String, Numeric, Array<String, Numeric>] (the argument [repo...])
          # @return [Array<StatusResult>] a row each: the fields are StatusResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def status(
            yes: nil,
            repo: nil,
            path: nil,
            hooks: nil,
            sort: nil,
            columns: nil,
            repo_arg: nil,
            &
          )
            params = {
              "yes" => yes,
              "repo" => repo,
              "path" => path,
              "hooks" => hooks,
              "sort" => sort,
              "columns" => columns,
              "repo_arg" => repo_arg
            }
            call("anfs.hook.status", params, &)
          end

          # Point each repo's own core.hooksPath at core's hook runner
          #
          # A repo is a source's alias or a path; without names, ANFS_HOOKS_REPOS's.
          # A repo with a core.hooksPath of its own is left alone. Never global.
          #
          # Method anfs.hook.install (anfs hook install). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Numeric, Array<String, Numeric>] (the argument [repo...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "repo" => repo
            }
            call("anfs.hook.install", params, &)
          end

          # Unset it again, only where it is the runner's (or the old hooks')
          #
          # Method anfs.hook.uninstall (anfs hook uninstall). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Numeric, Array<String, Numeric>] (the argument [repo...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def uninstall(
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "repo" => repo
            }
            call("anfs.hook.uninstall", params, &)
          end
        end

        # what waits on the person: approvals and unhandled dispatch work
        #
        # The tool anfs inbox (anfs/anfsd). anfs inbox: 7 methods.
        class Inbox < ::Anfs::SDK::Tool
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
          # @param log [Boolean] The run's log (anfs agent logs)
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
          # Unhandled work: a run of the event after all (anfs agent redispatch: stale,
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
        end

        # jobs: one piece of work on the toolkit, in its own git worktrees
        #
        # The tool anfs work (anfs/anfs). anfs work: 9 methods.
        class Work < ::Anfs::SDK::Tool
          # The result of anfs.work.list: a row with the fields branch (String, nil), job (String, nil), number
          # (String, nil), repos (Array<String>), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            branch: nil,
            job: nil,
            number: nil,
            repos: :array,
            status: nil
          )

          # The result of anfs.work.show: the object with the fields created (String, nil), dir (String, nil),
          # env (Array<String>), job (String, nil), number (Numeric, nil), repos (Array<Hash>), status (String,
          # nil).
          #
          # ShowResult::ReposItem: ahead (String, nil), branch (String, nil), main (String, nil), name (String,
          # nil), origin (String, nil), path (String, nil), state (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            created: nil,
            dir: nil,
            env: :array,
            job: nil,
            number: nil,
            repos: ::Anfs::SDK::Result.many(
              ahead: nil,
              branch: nil,
              main: nil,
              name: nil,
              origin: nil,
              path: nil,
              state: nil
            ),
            status: nil
          )

          # Make a job: a worktree of each repo on a new branch <job>
          #
          # The branches are cut from REF (default: each repo's main). A repo is a source,
          # by its id (anfs/kernel, rjayroach/anfs) or by its label alone when one source
          # has it (kernel), or a repository an installed space clones (docs). A source's
          # worktree is named for it: its label (kernel), its organisation's name for an
          # organisation's default source (rjayroach). With no repo: anfs/kernel
          #
          # Method anfs.work.new (anfs work new). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param from [String, Numeric] Cut the branches from REF (REF)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric, Array<String, Numeric>] (the argument [repo...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            job:,
            from: nil,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "from" => from,
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            call("anfs.work.new", params, &)
          end

          # Another repo joins a job: a worktree on the job's branch
          #
          # Method anfs.work.add (anfs work add). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric, Array<String, Numeric>] (required; the argument repo...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            job:,
            repo:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            call("anfs.work.add", params, &)
          end

          # Every job: its branch, repos, status and number
          #
          # A job's status is the worst of its repos': missing, dirty, ahead N, clean, merged
          #
          # Method anfs.work.list (anfs work list; aliases: ls). Grant: read. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
          # @param repos [String, Array<String>] Only the rows whose repos matches: globs (--repos=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param number [String, Array<String>] Only the rows whose number matches: globs (--number=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            job: nil,
            branch: nil,
            repos: nil,
            status: nil,
            number: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "branch" => branch,
              "repos" => repos,
              "status" => status,
              "number" => number,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("anfs.work.list", params, &)
          end

          # One job: its repos' worktrees and branches, its number and variables
          #
          # Each repo: its worktree, branch, commits ahead of main and whether it is dirty.
          #
          # Method anfs.work.show (anfs work show). Grant: read. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            job:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job
            }
            call("anfs.work.show", params, &)
          end

          # The job's directory, or one repo's worktree in it
          #
          # Method anfs.work.path (anfs work path). Grant: read. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric] (the argument [repo])
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            job:,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            call("anfs.work.path", params, &)
          end

          # Go to the job's directory, or a repo's worktree
          #
          # It needs the anfs shell function (~/.config/sh/10-lib/anfs.sh).
          #
          # Method anfs.work.cd (anfs work cd). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric] (the argument [repo])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            job:,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            call("anfs.work.cd", params, &)
          end

          # The job's isolation variables as export lines
          #
          # After unset ANFS_WORK ANFS_WORK_SAID ANFS_EVENT_SPOOL:
          # eval "$(anfs work env <job>)"
          #
          # Method anfs.work.env (anfs work env). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def env(
            job:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job
            }
            call("anfs.work.env", params, &)
          end

          # Run a command with the job's variables set
          #
          # In the job's directory, or in one repo's worktree; the command's exit status is
          # run's: anfs work run <job> [repo] -- <cmd...>
          #
          # Method anfs.work.run (anfs work run). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param cmd [String, Numeric, Array<String, Numeric>] (required; the argument cmd...)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            job:,
            cmd:,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            call("anfs.work.run", params, &)
          end

          # Remove the worktrees, the branches merged into main, and the directory
          #
          # Refuses a dirty worktree, a branch with commits not in main, or files in the job's
          # directory that are in no worktree (empty directories and Claude Code's .claude/.cc-writes
          # are none)
          #
          # Method anfs.work.remove (anfs work remove; aliases: rm). Grant: write. Package: anfs/anfs.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Remove anyway, after saying what would be lost
          # @param yes [Boolean] With -f, do not ask before losing the work
          # @param job [String, Numeric] (required; the argument job)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            job:,
            force: nil,
            yes: nil,
            &
          )
            params = {
              "force" => force,
              "yes" => yes,
              "job" => job
            }
            call("anfs.work.remove", params, &)
          end
        end
      end
    end
  end
end
