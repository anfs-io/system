# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # packages: your tools and their config, from the anfs sources
      #
      # The tool ppm. ppm: 13 methods, the groups software, category, file, container, user, vm,
      # config.
      class Ppm < ::Anfs::SDK::Tool
        # The ppm software commands
        def software
          @software ||= Software.new(@client)
        end

        # The ppm category commands
        def category
          @category ||= Category.new(@client)
        end

        # The ppm file commands
        def file
          @file ||= File.new(@client)
        end

        # The ppm container commands
        def container
          @container ||= Container.new(@client)
        end

        # The ppm user commands
        def user
          @user ||= User.new(@client)
        end

        # The ppm vm commands
        def vm
          @vm ||= Vm.new(@client)
        end

        # The ppm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The result of ppm.list: a row with the fields by (Array<String>), categories (Array<String>),
        # description (String, nil), dir (String, nil), latest (String, nil), package (String, nil), status
        # (String, nil), title (String, nil), value (String, nil), version (String, nil).
        ListResult = ::Anfs::SDK::Result.define(
          by: :array,
          categories: :array,
          description: nil,
          dir: nil,
          latest: nil,
          package: nil,
          status: nil,
          title: nil,
          value: nil,
          version: nil
        )

        # The result of ppm.show: a row with the fields brew (Array<Hash>), by (Array<String>), cask
        # (Array<Hash>), categories (Array<String>), config_only (Boolean, nil), dependencies (Array<String>),
        # description (String, nil), files (Array<String>), installed_version (String, nil), manifest_errors
        # (Array<String>), package (String, nil), placed (Array<Hash>), platforms (Array<String>),
        # source_version (String, nil), status (String, nil), stowed (Array<String>), system (Array<String>),
        # title (String, nil), upgraded (Array<Hash>), version (String, nil).
        #
        # ShowResult::BrewItem: by_ppm (Boolean, nil), declared (Boolean, nil), name (String, nil).
        #
        # ShowResult::CaskItem: by_ppm (Boolean, nil), declared (Boolean, nil), name (String, nil).
        #
        # ShowResult::PlacedItem: kind (String, nil), path (String, nil), platforms (String, nil), state
        # (String, nil), target (String, nil).
        #
        # ShowResult::UpgradedItem: at (String, nil), manager (String, nil), name (String, nil), version
        # (String, nil).
        ShowResult = ::Anfs::SDK::Result.define(
          brew: ::Anfs::SDK::Result.many(
            by_ppm: nil,
            declared: nil,
            name: nil
          ),
          by: :array,
          cask: ::Anfs::SDK::Result.many(
            by_ppm: nil,
            declared: nil,
            name: nil
          ),
          categories: :array,
          config_only: nil,
          dependencies: :array,
          description: nil,
          files: :array,
          installed_version: nil,
          manifest_errors: :array,
          package: nil,
          placed: ::Anfs::SDK::Result.many(
            kind: nil,
            path: nil,
            platforms: nil,
            state: nil,
            target: nil
          ),
          platforms: :array,
          source_version: nil,
          status: nil,
          stowed: :array,
          system: :array,
          title: nil,
          upgraded: ::Anfs::SDK::Result.many(
            at: nil,
            manager: nil,
            name: nil,
            version: nil
          ),
          version: nil
        )

        # The result of ppm.check: a row with the fields layer (String, nil), package (String, nil), path
        # (String, nil), status (String, nil), target (String, nil).
        CheckResult = ::Anfs::SDK::Result.define(
          layer: nil,
          package: nil,
          path: nil,
          status: nil,
          target: nil
        )

        # The result of ppm.changed: a row with the fields files (Numeric, nil), note (String, nil), package
        # (String, nil), source (String, nil), status (String, nil).
        ChangedResult = ::Anfs::SDK::Result.define(
          files: nil,
          note: nil,
          package: nil,
          source: nil,
          status: nil
        )

        # The result of ppm.validate: a row with the fields detail (String, nil), layer (String, nil), package
        # (String, nil), status (String, nil).
        ValidateResult = ::Anfs::SDK::Result.define(
          detail: nil,
          layer: nil,
          package: nil,
          status: nil
        )

        # Available packages, and the version installed
        #
        # Available packages, and the version installed; an installed package no
        # source has any more too (gone). --status=installed,outdated,gone: what is
        # installed; --categories=ai: a category's (ppm category list: the
        # categories). --json has who asked for each (by)
        #
        # What is installed (and outdated, and gone) by default; --all adds what the
        # sources have that is not installed. --json is every package, always. Inside
        # an organisation's folder with ANFS_SCOPE=directory, only its packages; --all,
        # every one's.
        #
        # Method ppm.list (ppm list; aliases: ls). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every package the sources have, installed or not; every organisation's
        # @param meta [String, Numeric] Only packages declaring meta.KEY (dotted), with its value (VALUE);
        #   --json adds each one's directory (dir) (KEY)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
        # @param latest [String, Array<String>] Only the rows whose latest matches: globs (--latest=GLOBS)
        # @param description [String, Array<String>] Only the rows whose description matches: globs
        #   (--description=GLOBS)
        # @param categories [String, Array<String>] Only the rows whose categories matches: globs
        #   (--categories=GLOBS)
        # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
        # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
        # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
        # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<ListResult>] a row each: the fields are ListResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def list(
          all: nil,
          meta: nil,
          yes: nil,
          package: nil,
          status: nil,
          version: nil,
          latest: nil,
          description: nil,
          categories: nil,
          by: nil,
          value: nil,
          title: nil,
          dir: nil,
          sort: nil,
          columns: nil,
          pattern: nil,
          &
        )
          params = {
            "all" => all,
            "meta" => meta,
            "yes" => yes,
            "package" => package,
            "status" => status,
            "version" => version,
            "latest" => latest,
            "description" => description,
            "categories" => categories,
            "by" => by,
            "value" => value,
            "title" => title,
            "dir" => dir,
            "sort" => sort,
            "columns" => columns,
            "pattern" => pattern
          }
          call("ppm.list", params, &)
        end

        # Install packages and their dependencies
        #
        # Method ppm.install (ppm install). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param config [Boolean] Config only: no hooks, no declared software
        # @param force [Boolean] Replace conflicting files
        # @param dry_run [Boolean] Print what would be linked, kept or in the way; change nothing
        # @param reinstall [Boolean] Re-stow what is installed
        # @param skip_deps [Boolean] Skip dependencies
        # @param by [String, Numeric] Who asks, a label recorded in by: (default manual) (CLAIM)
        # @param if_missing [Boolean] Leave what is installed as it is, and claim it
        # @param yes [Boolean] Do not ask before installing a whole <org>/ or @category, or upgrading anfs for
        #   a package that needs a newer one
        # @param package_spec [String, Numeric, Array<String, Numeric>] A package (pcm: every organisation's,
        #   as layers), one organisation's (anfs/pcm: whichever of its sources has it), all of an organisation's
        #   (anfs/), or a category (@ai) (required; the argument package-spec...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def install(
          package_spec:,
          config: nil,
          force: nil,
          dry_run: nil,
          reinstall: nil,
          skip_deps: nil,
          by: nil,
          if_missing: nil,
          yes: nil,
          &
        )
          params = {
            "config" => config,
            "force" => force,
            "dry_run" => dry_run,
            "reinstall" => reinstall,
            "skip_deps" => skip_deps,
            "by" => by,
            "if_missing" => if_missing,
            "yes" => yes,
            "package_spec" => package_spec
          }
          call("ppm.install", params, &)
        end

        # Bring what the installed packages brought in up to date
        #
        # Bring what the installed packages brought in up to date: a package whose
        # source has a newer version (installed again), the brew formulas and
        # casks they declare, the mise tools their tomls name, and what their own
        # upgrade hook brings (a vendor installer). With names, those packages and
        # their installed dependencies. brew software no package declares is
        # brew's (brew upgrade). Pinned formulas stay pinned; a mise version a
        # toml pins exactly stays. -n prints what waits as two lists, and changes
        # nothing: the packages as ppm list --status=outdated prints them, the
        # software as ppm software list --status=outdated (and pinned) does;
        # --json is one object, {packages, software}.
        #
        # Method ppm.upgrade (ppm upgrade). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print what waits (ppm list, ppm software list); change nothing
        # @param greedy [Boolean] Casks that update themselves too (brew's --greedy)
        # @param system [Boolean] The system's packages too (apt, dnf): sudo, the whole host
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param installed [String, Numeric, Array<String, Numeric>] Installed packages (pcm, anfs/pcm); none:
        #   every one (the argument [installed...])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def upgrade(
          dry_run: nil,
          greedy: nil,
          system: nil,
          yes: nil,
          installed: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "greedy" => greedy,
            "system" => system,
            "yes" => yes,
            "installed" => installed
          }
          call("ppm.upgrade", params, &)
        end

        # Let go of packages; removed once nobody else asks for them
        #
        # Let go of packages: each is removed (with the software ppm installed
        # for it) once nobody else asks for it. Removing what installed packages
        # depend on is refused, naming them. -f removes it anyway.
        #
        # Method ppm.remove (ppm remove; aliases: rm). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param force [Boolean] Even when others ask for it or depend on it, or its pre_remove hook objects
        # @param by [String, Numeric] Who lets go: the label install recorded (default manual) (CLAIM)
        # @param yes [Boolean] Do not ask before removing
        # @param installed [String, Numeric, Array<String, Numeric>] (required; the argument installed...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def remove(
          installed:,
          force: nil,
          by: nil,
          yes: nil,
          &
        )
          params = {
            "force" => force,
            "by" => by,
            "yes" => yes,
            "installed" => installed
          }
          call("ppm.remove", params, &)
        end

        # Remove the packages nobody asks for any more
        #
        # Method ppm.prune (ppm prune). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print what would be removed; change nothing
        # @param yes [Boolean] Do not ask before removing them
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def prune(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("ppm.prune", params, &)
        end

        # A package: layers, dependencies, what is installed
        #
        # Method ppm.show (ppm show). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param files [Boolean] Its files too: what is linked, and the package's home/
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Numeric] (required; the argument package)
        # @return [Array<ShowResult>] a row each: the fields are ShowResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def show(
          package:,
          files: nil,
          yes: nil,
          &
        )
          params = {
            "files" => files,
            "yes" => yes,
            "package" => package
          }
          call("ppm.show", params, &)
        end

        # Verify every installed package's links on this machine; read-only
        #
        # Verify every installed package's links on this machine: each path its
        # tracker holds is ok, missing, wrong (a link elsewhere), in the way (a
        # file or a directory there), missing src (the package no longer has the
        # file) or gone (no source has the package). A higher installed layer's
        # link is ok for a lower one (layer in --json). Changes nothing. On a
        # terminal only what is not ok is listed (--all: every path), then a
        # summary; --json is every path. Exit 1 when any is not ok.
        #
        # Method ppm.check (ppm check). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every path, the ok ones too
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
        # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
        # @param target [String, Array<String>] Only the rows whose target matches: globs (--target=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<CheckResult>] a row each: the fields are CheckResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def check(
          all: nil,
          yes: nil,
          package: nil,
          status: nil,
          path: nil,
          layer: nil,
          target: nil,
          sort: nil,
          columns: nil,
          pattern: nil,
          &
        )
          params = {
            "all" => all,
            "yes" => yes,
            "package" => package,
            "status" => status,
            "path" => path,
            "layer" => layer,
            "target" => target,
            "sort" => sort,
            "columns" => columns,
            "pattern" => pattern
          }
          call("ppm.check", params, &)
        end

        # The installed packages a commit range of a source touches
        #
        # The installed packages a commit range of a source touches, for the
        # install after a merge: each packages/<name>/ the range changes whose
        # package is installed here. <repo> is a source (anfs/kernel; anfs: its
        # default source) or a directory in its clone or a worktree of it; the
        # range is what <head> changes since its merge base with <base>. STATUS:
        # install (ppm install it), by hand (its package.yml says meta: {install:
        # {by_hand: <why>}}: installing it restarts the bus, anfsd or nats; the
        # person does it), gone (<head> no longer has it). Read-only.
        #
        # Method ppm.changed (ppm changed). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
        # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
        # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param repo [String, Numeric] A source (anfs/kernel) or a directory in its clone or a worktree
        #   (required; the argument repo)
        # @param range [String, Numeric] <base>..<head>: what <head> changes since its merge base with <base>
        #   (required; the argument range)
        # @return [Array<ChangedResult>] a row each: the fields are ChangedResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def changed(
          repo:,
          range:,
          yes: nil,
          package: nil,
          status: nil,
          note: nil,
          source: nil,
          files: nil,
          sort: nil,
          columns: nil,
          &
        )
          params = {
            "yes" => yes,
            "package" => package,
            "status" => status,
            "note" => note,
            "source" => source,
            "files" => files,
            "sort" => sort,
            "columns" => columns,
            "repo" => repo,
            "range" => range
          }
          call("ppm.changed", params, &)
        end

        # Check each package's layer against what it depends on
        #
        # Each package says its layer in its package.yml (meta: {layer: ...}): core,
        # agents, common, agents-extensions, fleet, fleet-extensions or person. A
        # layer may depend on: core on core; agents on core, common and agents;
        # common on core and common; agents-extensions on those and agents; fleet on
        # core, common and fleet; fleet-extensions on those and fleet; person on
        # anything. fail: no layer, an unknown one, or a dependency its layer may not
        # use; warn: a dependency no source has or with no layer, an extensions
        # package that depends on nothing of its own layer, a layer by its name
        # before (anfs, anfs-extensions). Every package of every source, or those named
        # (<org>/ for an organisation's). Exit 1 when any fails.
        #
        # Method ppm.validate (ppm validate). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
        # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param package_arg [String, Numeric, Array<String, Numeric>] (the argument [package...])
        # @return [Array<ValidateResult>] a row each: the fields are ValidateResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def validate(
          yes: nil,
          package: nil,
          status: nil,
          layer: nil,
          detail: nil,
          sort: nil,
          columns: nil,
          package_arg: nil,
          &
        )
          params = {
            "yes" => yes,
            "package" => package,
            "status" => status,
            "layer" => layer,
            "detail" => detail,
            "sort" => sort,
            "columns" => columns,
            "package_arg" => package_arg
          }
          call("ppm.validate", params, &)
        end

        # A package's dependency tree
        #
        # Method ppm.deps (ppm deps). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Numeric, Array<String, Numeric>] (required; the argument package...)
        # @return [Object] as the JSON has it (no result declared) (a Hash)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def deps(
          package:,
          yes: nil,
          &
        )
          params = {
            "yes" => yes,
            "package" => package
          }
          call("ppm.deps", params, &)
        end

        # Print a package's directory
        #
        # Method ppm.path (ppm path). Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Say every layer that has it (stderr)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Numeric] (required; the argument package)
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def path(
          package:,
          all: nil,
          yes: nil,
          &
        )
          params = {
            "all" => all,
            "yes" => yes,
            "package" => package
          }
          call("ppm.path", params, &)
        end

        # Change to a package directory (requires the ppm shell function)
        #
        # Method ppm.cd (ppm cd). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Numeric] (the argument [package])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def cd(
          yes: nil,
          package: nil,
          &
        )
          params = {
            "yes" => yes,
            "package" => package
          }
          call("ppm.cd", params, &)
        end

        # Move a package to another source, with its history
        #
        # Move a package to another source, with its history (commits in both; nothing is
        # pushed): replayed when it replays exactly, else copied in one commit naming the origin
        #
        # Method ppm.move (ppm move). Grant: write.
        # Experimental: it may change or go in any release.
        #
        # @param force [Boolean] Despite other uncommitted changes, dependents it breaks, stacks naming it
        # @param dry_run [Boolean] Print the checks, the commits to replay and the steps; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Numeric] (required; the argument package)
        # @param source [String, Numeric] (required; the argument source)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def move(
          package:,
          source:,
          force: nil,
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "force" => force,
            "dry_run" => dry_run,
            "yes" => yes,
            "package" => package,
            "source" => source
          }
          call("ppm.move", params, &)
        end

        # ppm software: 1 method
        class Software < ::Anfs::SDK::Tool
          # The result of ppm.software.list: a row with the fields by_ppm (String, nil), kind (String, nil),
          # latest (String, nil), packages (Array<String>), software (String, nil), status (String, nil),
          # version (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            by_ppm: nil,
            kind: nil,
            latest: nil,
            packages: :array,
            software: nil,
            status: nil,
            version: nil
          )

          # The software the installed packages bring in, and what waits
          #
          # The software the installed packages bring in, one row each: the brew
          # formulas and casks they declare, the mise tools their tomls name, what
          # their upgrade hooks bring, and their system packages. STATUS: current,
          # outdated (ppm upgrade brings it), missing (declared, not installed),
          # pinned (brew pin holds it), unknown. Asks only read-only questions (brew
          # outdated, mise outdated, upgrade_check, apt list --upgradable); no brew
          # update. --json has by_ppm: true when ppm installed it.
          #
          # Method ppm.software.list (ppm software list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param greedy [Boolean] Casks that update themselves count too (brew's --greedy)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param software [String, Array<String>] Only the rows whose software matches: globs
          #   (--software=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param latest [String, Array<String>] Only the rows whose latest matches: globs (--latest=GLOBS)
          # @param packages [String, Array<String>] Only the rows whose packages matches: globs
          #   (--packages=GLOBS)
          # @param by_ppm [String, Array<String>] Only the rows whose by_ppm matches: globs (--by_ppm=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            greedy: nil,
            yes: nil,
            software: nil,
            status: nil,
            kind: nil,
            version: nil,
            latest: nil,
            packages: nil,
            by_ppm: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "greedy" => greedy,
              "yes" => yes,
              "software" => software,
              "status" => status,
              "kind" => kind,
              "version" => version,
              "latest" => latest,
              "packages" => packages,
              "by_ppm" => by_ppm,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("ppm.software.list", params, &)
          end
        end

        # ppm category: 1 method
        class Category < ::Anfs::SDK::Tool
          # The result of ppm.category.list: a row with the fields category (String, nil), packages (String,
          # nil).
          ListResult = ::Anfs::SDK::Result.define(
            category: nil,
            packages: nil
          )

          # Each category, with its number of packages
          #
          # Method ppm.category.list (ppm category list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param category [String, Array<String>] Only the rows whose category matches: globs
          #   (--category=GLOBS)
          # @param packages [String, Array<String>] Only the rows whose packages matches: globs
          #   (--packages=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            category: nil,
            packages: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "category" => category,
              "packages" => packages,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("ppm.category.list", params, &)
          end
        end

        # ppm file: 5 methods
        class File < ::Anfs::SDK::Tool
          # Move files no package owns into <org/package> and stow them
          #
          # Method ppm.file.add (ppm file add). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            target:,
            file:,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "target" => target,
              "file" => file
            }
            call("ppm.file.add", params, &)
          end

          # Copy stowed files into your repo and stow them from there
          #
          # Method ppm.file.claim (ppm file claim). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] Into that organisation's package (default: your own repo's
          #   organisation) (ORG)
          # @param package [String, Numeric] Into that package (org/package names both) (PACKAGE)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def claim(
            file:,
            repo: nil,
            package: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "repo" => repo,
              "package" => package,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "file" => file
            }
            call("ppm.file.claim", params, &)
          end

          # Remove claimed files and restore the original links
          #
          # Method ppm.file.reset (ppm file reset). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting the claimed copies
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reset(
            file:,
            yes: nil,
            commit: nil,
            no_commit: nil,
            &
          )
            params = {
              "yes" => yes,
              "commit" => commit,
              "no_commit" => no_commit,
              "file" => file
            }
            call("ppm.file.reset", params, &)
          end

          # Detach files from ppm; keep a local copy stow will not touch
          #
          # Method ppm.file.protect (ppm file protect). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def protect(
            file:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "file" => file
            }
            call("ppm.file.protect", params, &)
          end

          # Let ppm manage the files again
          #
          # Method ppm.file.unprotect (ppm file unprotect). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def unprotect(
            file:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "file" => file
            }
            call("ppm.file.unprotect", params, &)
          end
        end

        # ppm container: 9 methods
        class Container < ::Anfs::SDK::Tool
          # The boxes and their snapshots
          #
          # Method ppm.container.list (ppm container list; aliases: ls). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("ppm.container.list", params, &)
          end

          # Build the box's image (up builds it when missing); options go to podman build
          #
          # Method ppm.container.build (ppm container build). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param distro [String, Numeric] (required; the argument distro)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def build(
            distro:,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro,
              "passthrough" => passthrough
            }
            call("ppm.container.build", params, &)
          end

          # Start it: pcm up anfs-test-<distro>
          #
          # Method ppm.container.up (ppm container up; aliases: start). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param distro [String, Numeric] (required; the argument distro)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            distro:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro
            }
            call("ppm.container.up", params, &)
          end

          # Stop it
          #
          # Method ppm.container.down (ppm container down; aliases: stop). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param distro [String, Numeric] (required; the argument distro)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            distro:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro
            }
            call("ppm.container.down", params, &)
          end

          # Login shell as a test user (owner or other)
          #
          # Method ppm.container.shell (ppm container shell). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param distro [String, Numeric] (required; the argument distro)
          # @param user [String, Numeric] (the argument [user])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def shell(
            distro:,
            yes: nil,
            user: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro,
              "user" => user
            }
            call("ppm.container.shell", params, &)
          end

          # Run install.sh from the working tree: [owner|other] [--pushed] [installer args]
          #
          # (--pushed: from GitHub)
          #
          # Method ppm.container.install (ppm container install). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param distro [String, Numeric] (required; the argument distro)
          # @param word [String, Numeric, Array<String, Numeric>] (the argument [word...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            distro:,
            yes: nil,
            word: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro,
              "word" => word,
              "passthrough" => passthrough
            }
            call("ppm.container.install", params, &)
          end

          # Save the box (no name lists its snapshots)
          #
          # Method ppm.container.snapshot (ppm container snapshot). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before replacing a snapshot of that name
          # @param distro [String, Numeric] (required; the argument distro)
          # @param snapshot [String, Numeric] (the argument [snapshot])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def snapshot(
            distro:,
            yes: nil,
            snapshot: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro,
              "snapshot" => snapshot
            }
            call("ppm.container.snapshot", params, &)
          end

          # Recreate it from a snapshot, or from scratch
          #
          # Method ppm.container.reset (ppm container reset). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before replacing its data
          # @param distro [String, Numeric] (required; the argument distro)
          # @param snapshot [String, Numeric] (the argument [snapshot])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reset(
            distro:,
            yes: nil,
            snapshot: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro,
              "snapshot" => snapshot
            }
            call("ppm.container.reset", params, &)
          end

          # Remove it and its snapshots
          #
          # Method ppm.container.remove (ppm container remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting
          # @param distro [String, Numeric] (required; the argument distro)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            distro:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "distro" => distro
            }
            call("ppm.container.remove", params, &)
          end
        end

        # ppm user: 5 methods
        class User < ::Anfs::SDK::Tool
          # Create a user with your authorized_keys
          #
          # Method ppm.user.add (ppm user add). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param sudo [Boolean] With passwordless sudo
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param user [String, Numeric] (required; the argument user)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            user:,
            sudo: nil,
            yes: nil,
            &
          )
            params = {
              "sudo" => sudo,
              "yes" => yes,
              "user" => user
            }
            call("ppm.user.add", params, &)
          end

          # Remove a non-system user and its home directory
          #
          # Method ppm.user.remove (ppm user remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param user [String, Numeric] (required; the argument user)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            user:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "user" => user
            }
            call("ppm.user.remove", params, &)
          end

          # Open a login shell as the user
          #
          # Method ppm.user.login (ppm user login). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param ssh [Boolean] Share your ssh agent
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param user [String, Numeric] (required; the argument user)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def login(
            user:,
            ssh: nil,
            yes: nil,
            &
          )
            params = {
              "ssh" => ssh,
              "yes" => yes,
              "user" => user
            }
            call("ppm.user.login", params, &)
          end

          # Run the ppm bootstrap installer as the user
          #
          # Method ppm.user.install (ppm user install). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param user [String, Numeric] (required; the argument user)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            user:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "user" => user
            }
            call("ppm.user.install", params, &)
          end

          # add --sudo (if needed), install, then login --ssh
          #
          # Method ppm.user.setup (ppm user setup). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param user [String, Numeric] (required; the argument user)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def setup(
            user:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "user" => user
            }
            call("ppm.user.setup", params, &)
          end
        end

        # ppm vm: 10 methods
        class Vm < ::Anfs::SDK::Tool
          # Running boxes
          #
          # Method ppm.vm.list (ppm vm list; aliases: ls). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("ppm.vm.list", params, &)
          end

          # Build the box's image (pmm image build; a first pull is ~25GB)
          #
          # Method ppm.vm.build (ppm vm build). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Rebuild
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def build(
            target:,
            force: nil,
            yes: nil,
            &
          )
            params = {
              "force" => force,
              "yes" => yes,
              "target" => target
            }
            call("ppm.vm.build", params, &)
          end

          # Start it: pmm up anfs-test-<target>; options go to pmm up (--volume H:G)
          #
          # Method ppm.vm.up (ppm vm up; aliases: start). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            target:,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target,
              "passthrough" => passthrough
            }
            call("ppm.vm.up", params, &)
          end

          # Shut it down
          #
          # Method ppm.vm.down (ppm vm down; aliases: stop). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            target:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target
            }
            call("ppm.vm.down", params, &)
          end

          # Login shell as a test user (owner or other)
          #
          # Method ppm.vm.shell (ppm vm shell). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @param user [String, Numeric] (the argument [user])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def shell(
            target:,
            yes: nil,
            user: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target,
              "user" => user
            }
            call("ppm.vm.shell", params, &)
          end

          # Run install.sh from the mounted sources: [owner|other] [--pushed] [installer args]
          #
          # (--pushed: from GitHub)
          #
          # Method ppm.vm.install (ppm vm install). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @param word [String, Numeric, Array<String, Numeric>] (the argument [word...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            target:,
            yes: nil,
            word: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target,
              "word" => word,
              "passthrough" => passthrough
            }
            call("ppm.vm.install", params, &)
          end

          # Save the box (no name lists its snapshots)
          #
          # Method ppm.vm.snapshot (ppm vm snapshot). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before replacing a snapshot of that name
          # @param target [String, Numeric] (required; the argument target)
          # @param snapshot [String, Numeric] (the argument [snapshot])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def snapshot(
            target:,
            yes: nil,
            snapshot: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target,
              "snapshot" => snapshot
            }
            call("ppm.vm.snapshot", params, &)
          end

          # Recreate it from a snapshot, or from its image's current build
          #
          # Method ppm.vm.reset (ppm vm reset). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before replacing its disk
          # @param target [String, Numeric] (required; the argument target)
          # @param snapshot [String, Numeric] (the argument [snapshot])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reset(
            target:,
            yes: nil,
            snapshot: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target,
              "snapshot" => snapshot
            }
            call("ppm.vm.reset", params, &)
          end

          # Remove it and its snapshots (the image's build stays: pmm image remove)
          #
          # Method ppm.vm.remove (ppm vm remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting
          # @param target [String, Numeric] (required; the argument target)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            target:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target
            }
            call("ppm.vm.remove", params, &)
          end

          # The box's address
          #
          # Method ppm.vm.ip (ppm vm ip). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ip(
            target:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "target" => target
            }
            call("ppm.vm.ip", params, &)
          end
        end

        # ppm config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of ppm.config.list: a row with the fields file (String, nil), from (String, nil), name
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
          # Method ppm.config.list (ppm config list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param export [Boolean] As export lines for eval (what is from the environment left out)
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
            call("ppm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method ppm.config.get (ppm config get). Grant: read.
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
            call("ppm.config.get", params, &)
          end

          # Set settings in ppm.local.env (NAME=VALUE)
          #
          # Method ppm.config.set (ppm config set). Grant: write.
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
            call("ppm.config.set", params, &)
          end

          # Take settings out of ppm.local.env
          #
          # Method ppm.config.unset (ppm config unset). Grant: write.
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
            call("ppm.config.unset", params, &)
          end
        end
      end
    end
  end
end
