# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # packages: your tools and their config, from the anfs sources
      #
      # The tool ppm. ppm: 0 methods, the groups package, software, category, dependency, file,
      # config, git, installation.
      class Ppm < ::Anfs::SDK::Tool
        # The ppm package commands
        def package
          @package ||= Package.new(@client)
        end

        # The ppm software commands
        def software
          @software ||= Software.new(@client)
        end

        # The ppm category commands
        def category
          @category ||= Category.new(@client)
        end

        # The ppm dependency commands
        def dependency
          @dependency ||= Dependency.new(@client)
        end

        # The ppm file commands
        def file
          @file ||= File.new(@client)
        end

        # The ppm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The ppm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The ppm installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # ppm package: 10 methods
        class Package < ::Anfs::SDK::Tool
          # The result of ppm.package.list: a row with the fields by (Array<String>), categories
          # (Array<String>), description (String, nil), dir (String, nil), latest (String, nil), meta (Hash,
          # nil), package (String, nil), status (String, nil), title (String, nil), value (String, nil), version
          # (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            by: :array,
            categories: :array,
            description: nil,
            dir: nil,
            latest: nil,
            meta: nil,
            package: nil,
            status: nil,
            title: nil,
            value: nil,
            version: nil
          )

          # The result of ppm.package.show: a row with the fields brew (Array<Hash>), by (Array<String>), cask
          # (Array<Hash>), categories (Array<String>), config_only (Boolean, nil), dependencies (Array<String>),
          # description (String, nil), files (Array<String>), installed_version (String, nil), kinds
          # (Array<Hash>), manifest_errors (Array<String>), package (String, nil), placed (Array<Hash>),
          # platforms (Array<String>), questions (String, nil), scripts (Array<String>), source_version (String,
          # nil), status (String, nil), stowed (Array<String>), system (Array<String>), title (String, nil),
          # upgraded (Array<Hash>), version (String, nil).
          #
          # ShowResult::BrewItem: by_ppm (Boolean, nil), declared (Boolean, nil), name (String, nil).
          #
          # ShowResult::CaskItem: by_ppm (Boolean, nil), declared (Boolean, nil), name (String, nil).
          #
          # ShowResult::KindsItem: manifest (String, nil), name (String, nil), noun (String, nil), tool (String,
          # nil), type (String, nil).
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
            kinds: ::Anfs::SDK::Result.many(
              manifest: nil,
              name: nil,
              noun: nil,
              tool: nil,
              type: nil
            ),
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
            questions: nil,
            scripts: :array,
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

          # The result of ppm.package.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # Method ppm.package.list (ppm list; aliases: ls). Grant: read.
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
            limit: nil,
            after: nil,
            offset: nil,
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
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("ppm.package.list", params, &)
          end

          # Install packages and their dependencies
          #
          # Method ppm.package.install (ppm install). Grant: write.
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
          #   (anfs/), or a category (@ai) (required; the argument package-spec...; package-spec)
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
            _call("ppm.package.install", params, &)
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
          # Method ppm.package.upgrade (ppm upgrade). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print what waits (ppm list, ppm software list); change nothing
          # @param greedy [Boolean] Casks that update themselves too (brew's --greedy)
          # @param system [Boolean] The system's packages too (apt, dnf): sudo, the whole host
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param installed [String, Numeric, Array<String, Numeric>] Installed packages (pcm, anfs/pcm); none:
          #   every one (the argument [installed...]; installed)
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
            _call("ppm.package.upgrade", params, &)
          end

          # Let go of packages; removed once nobody else asks for them
          #
          # Let go of packages: each is removed (with the software ppm installed
          # for it) once nobody else asks for it. Removing what installed packages
          # depend on is refused, naming them. -f removes it anyway. The plan comes
          # first, and -n prints only it: each package, the links it takes away, its
          # hooks, each brew formula and cask that goes or stays (and why), the mise
          # tools that stay, and what brew's autoremove would take after it. ppm's
          # brew never autoremoves (ANFS_PPM_BREW_AUTOREMOVE): what it would take is
          # named, and left. What a remove took comes back with ppm install (the
          # run ends saying the command): the links, and the software the packages
          # declare.
          #
          # Method ppm.package.remove (ppm remove; aliases: rm). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Even when others ask for it or depend on it, or its pre_remove hook objects
          # @param dry_run [Boolean] Print the plan: what would go and what stays, and why; change nothing
          # @param by [String, Numeric] Who lets go: the label install recorded (default manual) (CLAIM)
          # @param yes [Boolean] Do not ask before removing (and do not print the plan first)
          # @param installed [String, Numeric, Array<String, Numeric>] (required; the argument installed...;
          #   installed)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            installed:,
            force: nil,
            dry_run: nil,
            by: nil,
            yes: nil,
            &
          )
            params = {
              "force" => force,
              "dry_run" => dry_run,
              "by" => by,
              "yes" => yes,
              "installed" => installed
            }
            _call("ppm.package.remove", params, &)
          end

          # Remove the packages nobody asks for any more
          #
          # Method ppm.package.prune (ppm prune). Grant: write.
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
            _call("ppm.package.prune", params, &)
          end

          # A package: layers, dependencies, what is installed
          #
          # Method ppm.package.show (ppm show). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param files [Boolean] Its files too: what is linked, and the package's home/
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param package [String, Numeric, Array<String, Numeric>] A package (<org>/<name>, a name), or a
          #   checkout's by its directory (/, ., ~) (required; the argument package...; package)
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
            _call("ppm.package.show", params, &)
          end

          # Print a package's directory; none: the sources' directory
          #
          # Method ppm.package.path (ppm path). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Say every layer that has it (stderr)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param package [String, Numeric] (the argument [package]; package)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            all: nil,
            yes: nil,
            package: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "package" => package
            }
            _call("ppm.package.path", params, &)
          end

          # Go to a package's directory; none: the sources' directory
          #
          # Method ppm.package.cd (ppm cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal).
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param package [String, Numeric] (the argument [package]; package)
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
            _call("ppm.package.cd", params, &)
          end

          # Move a package to another source, with its history
          #
          # Move a package to another source, with its history (commits in both; nothing is
          # pushed): replayed when it replays exactly, else copied in one commit naming the origin
          #
          # Method ppm.package.move (ppm move; aliases: mv). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Despite other uncommitted changes, dependents it breaks, stacks naming it
          # @param dry_run [Boolean] Print the checks, the commits to replay and the steps; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param package [String, Numeric] (required; the argument package; package)
          # @param source [String, Numeric] (required; the argument source; source)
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
            _call("ppm.package.move", params, &)
          end

          # Packages against their rules: the manifest, the layer, no depends cycle
          #
          # Each package named (a name, <org>/<name>, <org>/ for an organisation's),
          # or every one: its package.yml (it parses, with a version; a description,
          # one quoted line under 80; anfs.min at or below the anfs it is developed
          # against) and its layer (meta: {layer: ...}): core, agents, common,
          # agents-extensions, fleet, fleet-extensions or person. A layer may depend
          # on: core on core; agents on core, common and agents; common on core and
          # common; agents-extensions on those and agents; fleet on core, common and
          # fleet; fleet-extensions on those and fleet; person on anything. Its
          # depends: across every source's packages have no cycle (a fail row names
          # the loop: ppm install cannot order one). A directory (a path: /, ., ~)
          # is a checkout's package, not installed: its package.yml's rows alone.
          # --staged: those git's index changes, as staged.
          #
          # Method ppm.package.validate (ppm validate). Grant: read.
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
          # @param package [String, Numeric, Array<String, Numeric>] (the argument [package...]; package)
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
            package: nil,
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
              "package" => package
            }
            _call("ppm.package.validate", params, &)
          end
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
            limit: nil,
            after: nil,
            offset: nil,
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
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("ppm.software.list", params, &)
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
            category: nil,
            packages: nil,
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
              "category" => category,
              "packages" => packages,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("ppm.category.list", params, &)
          end
        end

        # ppm dependency: 1 method
        class Dependency < ::Anfs::SDK::Tool
          # A package's dependency tree
          #
          # Method ppm.dependency.list (ppm dependency list; aliases: ls). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param package [String, Numeric, Array<String, Numeric>] (required; the argument package...;
          #   package)
          # @return [Object] as the JSON has it (no result declared) (a Hash)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            package:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "package" => package
            }
            _call("ppm.dependency.list", params, &)
          end
        end

        # ppm file: 5 methods
        class File < ::Anfs::SDK::Tool
          # Move files no package owns into <org/package> and stow them
          #
          # Move files no package owns into <org/package> (made when it is new) and
          # link them from there. -n prints the plan and changes nothing.
          #
          # Method ppm.file.adopt (ppm file adopt). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the package made, each file copied and linked, each claim
          #   recorded; change nothing
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param target [String, Numeric] (required; the argument target)
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def adopt(
            target:,
            file:,
            dry_run: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "target" => target,
              "file" => file
            }
            _call("ppm.file.adopt", params, &)
          end

          # Copy stowed files into your repo and stow them from there
          #
          # Copy each linked file into a package of your repo (made when it is new)
          # and link it from there. -n prints the plan and changes nothing.
          #
          # Method ppm.file.claim (ppm file claim). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the package made, each file copied and linked, each claim
          #   recorded; change nothing
          # @param repo [String, Numeric] Into that organisation's package (default: your own repo's
          #   organisation) (ORG)
          # @param package [String, Numeric] Into that package (org/package names both) (PACKAGE)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def claim(
            file:,
            dry_run: nil,
            repo: nil,
            package: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "repo" => repo,
              "package" => package,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "file" => file
            }
            _call("ppm.file.claim", params, &)
          end

          # Remove claimed files and restore the original links
          #
          # Remove each claimed copy and link the file from its owner again (a plain
          # copy when the owner no longer has it); a package left empty goes. -n
          # prints the plan and changes nothing; without -y the plan comes before
          # the question.
          #
          # Method ppm.file.release (ppm file release). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each link restored, each copy and empty package deleted;
          #   change nothing
          # @param yes [Boolean] Do not ask before deleting the claimed copies
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def release(
            file:,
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
              "file" => file
            }
            _call("ppm.file.release", params, &)
          end

          # Detach files from ppm; keep a local copy stow will not touch
          #
          # Detach each file from ppm: a link becomes a plain copy of what it shows,
          # and ppm never links or touches it again. -n prints the plan and changes
          # nothing.
          #
          # Method ppm.file.protect (ppm file protect). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each link made a plain file, each path protected; change
          #   nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def protect(
            file:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "file" => file
            }
            _call("ppm.file.protect", params, &)
          end

          # Let ppm manage the files again
          #
          # Let ppm manage each file again; it stays as it is until a package links
          # it (ppm install -f). -n prints the plan and changes nothing.
          #
          # Method ppm.file.unprotect (ppm file unprotect). Grant: write.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each path no longer protected; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def unprotect(
            file:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "file" => file
            }
            _call("ppm.file.unprotect", params, &)
          end
        end

        # ppm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of ppm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of ppm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
            _call("ppm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method ppm.config.show (ppm config show). Grant: read.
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
            _call("ppm.config.show", params, &)
          end

          # Set settings in ppm.local.env (NAME=VALUE)
          #
          # Method ppm.config.update (ppm config update; aliases: set). Grant: write.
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
            _call("ppm.config.update", params, &)
          end

          # Take settings out of ppm.local.env
          #
          # Method ppm.config.remove (ppm config remove; aliases: rm). Grant: write.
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
            _call("ppm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method ppm.config.validate (ppm config validate). Grant: read.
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
            _call("ppm.config.validate", params, &)
          end
        end

        # ppm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The ppm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of ppm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), package
          # (String, nil), source (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            package: nil,
            source: nil,
            status: nil
          )

          # The result of ppm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method ppm.git.diff (ppm git diff). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] A source (anfs/kernel; anfs: its default source) or a directory in its
          #   clone or a worktree (repo)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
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
            package: nil,
            status: nil,
            note: nil,
            source: nil,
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
              "package" => package,
              "status" => status,
              "note" => note,
              "source" => source,
              "files" => files,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "range" => range
            }
            _call("ppm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method ppm.git.status (ppm git status). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] A source (anfs/kernel; anfs: its default source) or a directory in its
          #   clone or a worktree (repo)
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
            _call("ppm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method ppm.git.check (ppm git check). Grant: read.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] A source (anfs/kernel; anfs: its default source) or a directory in its
          #   clone or a worktree (repo)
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
            _call("ppm.git.check", params, &)
          end

          # ppm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of ppm.git.history.list: a row with the fields author (String, nil), commit (String,
            # nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String, nil), subject
            # (String, nil), time (Numeric, nil), trailers (Hash, nil), versions (Array<String>), was
            # (Array<String>).
            ListResult = ::Anfs::SDK::Result.define(
              author: nil,
              commit: nil,
              date: nil,
              files: :array,
              records: :array,
              sha: nil,
              subject: nil,
              time: nil,
              trailers: nil,
              versions: :array,
              was: :array
            )

            # The result of ppm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method ppm.git.history.list (ppm git history list; aliases: ls). Grant: read.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] A source (anfs/kernel; anfs: its default source) or a directory in its
            #   clone or a worktree (repo)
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
            # @param versions [String, Array<String>] Only the rows whose versions matches: globs
            #   (--versions=GLOBS)
            # @param was [String, Array<String>] Only the rows whose was matches: globs (--was=GLOBS)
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
              versions: nil,
              was: nil,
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
                "versions" => versions,
                "was" => was,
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
              _call("ppm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method ppm.git.history.show (ppm git history show). Grant: read.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] A source (anfs/kernel; anfs: its default source) or a directory in its
            #   clone or a worktree (repo)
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
              _call("ppm.git.history.show", params, &)
            end
          end
        end

        # ppm installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of ppm.installation.validate: a row with the fields detail (String, nil), field (String,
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
          # Method ppm.installation.validate (ppm installation validate). Grant: read.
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
          # @param name [String, Numeric, Array<String, Numeric>] (the argument [name...])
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
            _call("ppm.installation.validate", params, &)
          end
        end
      end
    end
  end
end
