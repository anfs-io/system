# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # skills: agent skills from your sources (linked, live) or npx
      #
      # The tool psm (anfs/psm). psm: 0 methods, the groups skill, agent, pointer, section, git,
      # config, installation.
      class Psm < ::Anfs::SDK::Tool
        # The psm skill commands
        def skill
          @skill ||= Skill.new(@client)
        end

        # The psm agent commands
        def agent
          @agent ||= Agent.new(@client)
        end

        # The psm pointer commands
        def pointer
          @pointer ||= Pointer.new(@client)
        end

        # The psm section commands
        def section
          @section ||= Section.new(@client)
        end

        # The psm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The psm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The psm installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # psm skill: 10 methods
        class Skill < ::Anfs::SDK::Tool
          # The result of psm.skill.list: a row with the fields asked (Array<String>), by (String, nil), how
          # (String, nil), meta (Hash, nil), name (String, nil), path (String, nil), ref (String, nil), skill
          # (String, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            asked: :array,
            by: nil,
            how: nil,
            meta: nil,
            name: nil,
            path: nil,
            ref: nil,
            skill: nil,
            status: nil
          )

          # The result of psm.skill.show: the object with the fields asked (Array<String>), by (Array<String>),
          # how (String, nil), kind (String, nil), links (Array<Hash>), name (String, nil), path (String, nil),
          # ref (String, nil), requires (Array<String>), skill (String, nil), skill_md (String, nil), status
          # (String, nil).
          #
          # ShowResult::LinksItem: path (String, nil), state (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            asked: :array,
            by: :array,
            how: nil,
            kind: nil,
            links: ::Anfs::SDK::Result.many(
              path: nil,
              state: nil
            ),
            name: nil,
            path: nil,
            ref: nil,
            requires: :array,
            skill: nil,
            skill_md: nil,
            status: nil
          )

          # The result of psm.skill.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Install skills at the user scope, and record who asked
          #
          # Install each address at the user scope and record it. A source's
          # skill (<source>/<name>, or a bare name: the highest-priority source's)
          # is linked: ~/.agents/skills/<name> and each harness's skills folder.
          # Anything else (owner/repo, owner/repo:<skill>, a URL) is the skills CLI's.
          # <org>/, a glob or a --<key> filter selects as psm list --all does (asks).
          # Installing again puts a link back that npx replaced. -n prints the plan
          # and changes nothing; without -y a selection's plan comes before the question.
          #
          # Method psm.skill.install (psm install). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each link made, each skills CLI add, each record; change
          #   nothing
          # @param yes [Boolean] Do not ask before installing a selection (<org>/, a glob, a filter)
          # @param by [String, Numeric] Who asks, a label recorded in by: (default manual) (CLAIM)
          # @param address [String, Numeric, Array<String, Numeric>] (required; the argument address...;
          #   address)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            address:,
            dry_run: nil,
            yes: nil,
            by: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "by" => by,
              "address" => address
            }
            _call("psm.skill.install", params, &)
          end

          # Each recorded skill: ok, partial, missing, replaced, moved, waiting
          #
          # Method psm.skill.list (psm list; aliases: ls). Grant: read. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every source's skill too, recorded or not; every organisation's
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param skill [String, Array<String>] Only the rows whose skill matches: globs (--skill=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param how [String, Array<String>] Only the rows whose how matches: globs (--how=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param asked [String, Array<String>] Only the rows whose asked matches: globs (--asked=GLOBS)
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param meta [String, Array<String>] Only the rows whose meta matches: globs (--meta=GLOBS)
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
            yes: nil,
            skill: nil,
            status: nil,
            how: nil,
            by: nil,
            name: nil,
            path: nil,
            asked: nil,
            ref: nil,
            meta: nil,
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
              "yes" => yes,
              "skill" => skill,
              "status" => status,
              "how" => how,
              "by" => by,
              "name" => name,
              "path" => path,
              "asked" => asked,
              "ref" => ref,
              "meta" => meta,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("psm.skill.list", params, &)
          end

          # One recorded skill: its record, where it is linked, its SKILL.md
          #
          # The skill as psm list lists it, each place it is linked (~/.agents/skills
          # and every installed harness's folder) with the link's state, and its
          # SKILL.md as written. A skill is its address, an address it was asked
          # for by, or its name.
          #
          # Method psm.skill.show (psm show). Grant: read. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param skill [String, Numeric] (required; the argument skill; skill)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            skill:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "skill" => skill
            }
            _call("psm.skill.show", params, &)
          end

          # Let go of skills; removed once nobody asks for them
          #
          # Drop the claim --by names from each skill; one nobody else asks for is
          # unlinked from ~/.agents/skills and each harness's folder (an npx skill:
          # the skills CLI removes it) and forgotten. -n prints the plan and changes
          # nothing; without -y the plan comes before the question.
          #
          # Method psm.skill.remove (psm remove; aliases: rm). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: what goes, what stays and why; change nothing
          # @param yes [Boolean] Do not ask before removing
          # @param by [String, Numeric] Who lets go: the label install recorded (default manual) (CLAIM)
          # @param skill [String, Numeric, Array<String, Numeric>] (required; the argument skill...; skill)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            skill:,
            dry_run: nil,
            yes: nil,
            by: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "by" => by,
              "skill" => skill
            }
            _call("psm.skill.remove", params, &)
          end

          # Put every recorded skill in place for every harness
          #
          # Put every recorded skill in place for every harness: a linked skill
          # moved to another source is linked from there, a missing link made, an
          # npx skill added for an agent it is missing for. -n prints the plan and
          # changes nothing.
          #
          # Method psm.skill.apply (psm apply). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each skill moved, each link made, each skills CLI add;
          #   change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def apply(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("psm.skill.apply", params, &)
          end

          # Upgrade the npx skills, then apply
          #
          # Upgrade the npx skills (the skills CLI's update), then apply. -n prints
          # the plan and changes nothing.
          #
          # Method psm.skill.upgrade (psm upgrade). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the skills CLI's update, then apply's plan; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def upgrade(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("psm.skill.upgrade", params, &)
          end

          # Remove npx skills nobody recorded, and links whose skill is gone
          #
          # Remove what nobody asks for any more: an npx skill the record does
          # not name (unrecorded), and a recorded link whose skill no source has
          # (dead): its entry, every claim on it, and its links in ~/.agents/skills
          # and each harness's folder. A skill moved to another source is not dead:
          # psm apply links it from there.
          #
          # Method psm.skill.prune (psm prune). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before removing them
          # @param dry_run [Boolean] Say what would be removed; change nothing
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def prune(
            yes: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run
            }
            _call("psm.skill.prune", params, &)
          end

          # Print a recorded skill's directory; none: psm's config directory
          #
          # Print a recorded skill's directory: a linked one's source, an npx one's copy in
          # ~/.agents/skills (a skill as show takes it: its address, an address it was asked
          # for by, or its name). None: psm's config directory.
          #
          # Method psm.skill.path (psm path). Grant: read. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param skill [String, Numeric] (the argument [skill]; skill)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            skill: nil,
            &
          )
            params = {
              "yes" => yes,
              "skill" => skill
            }
            _call("psm.skill.path", params, &)
          end

          # Go to a recorded skill's directory; none: psm's config directory
          #
          # Method psm.skill.cd (psm cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param skill [String, Numeric] (the argument [skill]; skill)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            skill: nil,
            &
          )
            params = {
              "yes" => yes,
              "skill" => skill
            }
            _call("psm.skill.cd", params, &)
          end

          # Its skills against their rules: those named, or every one
          #
          # Each skill named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method psm.skill.validate (psm validate). Grant: read. Package: anfs/psm.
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
          # @param skill [String, Numeric, Array<String, Numeric>] (the argument [skill...]; skill)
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
            skill: nil,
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
              "skill" => skill
            }
            _call("psm.skill.validate", params, &)
          end
        end

        # psm agent: 2 methods
        class Agent < ::Anfs::SDK::Tool
          # The result of psm.agent.list: a row with the fields agent (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            agent: nil
          )

          # Agent ids detected from installed ppm packages
          #
          # Method psm.agent.list (psm agent list; aliases: ls). Grant: read. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param agent [String, Array<String>] Only the rows whose agent matches: globs (--agent=GLOBS)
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
            agent: nil,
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
              "agent" => agent,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("psm.agent.list", params, &)
          end

          # Unlink every installed skill from these agents
          #
          # Unlink every installed skill from these agents, leaving it in place
          # for the others: each linked skill in the agent's own folder, and the
          # npx skills (the skills CLI's remove for the agent). -n prints the plan
          # and changes nothing; without -y the plan comes before the question.
          #
          # Method psm.agent.remove (psm agent remove; aliases: rm). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each link unlinked, each skills CLI remove; change nothing
          # @param yes [Boolean] Do not ask before unlinking
          # @param agent [String, Numeric, Array<String, Numeric>] (required; the argument agent...; agent)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            agent:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "agent" => agent
            }
            _call("psm.agent.remove", params, &)
          end
        end

        # psm pointer: 1 method
        class Pointer < ::Anfs::SDK::Tool
          # Two lines for a session's start: load the anfs skill first
          #
          # Two lines a session's start reads (agm's start hook, its machine
          # default): this host runs anfs, so load the anfs skill before building
          # anything, and search the catalog first. Nothing when no anfs skill is
          # there: the user scope's, or the space's (wsm links it into every space).
          #
          # Method psm.pointer.show (psm pointer show). Grant: read. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("psm.pointer.show", params, &)
          end
        end

        # psm section: 1 method
        class Section < ::Anfs::SDK::Tool
          # This tool's block of a new space's space.yml
          #
          # The space-sections contract (lib/anfs/sections.sh): wsm create calls it
          # for its block, keyed by its package's name; the ui's wizard calls it
          # over RPC. --questions prints what it asks and the block its defaults
          # make; otherwise it prints the block from --answers, or asked at the
          # terminal with -i. It writes nothing.
          #
          # Method psm.section.show (psm section show). Grant: read. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The new space's id (ID)
          # @param defaults [String, Numeric] The default in force, the cascade's (null: the tool's own) (JSON)
          # @param answers [String, Numeric] The answers, by question id (a JSON object) (JSON)
          # @param questions [Boolean] Print the questions and the defaults' block
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            space: nil,
            defaults: nil,
            answers: nil,
            questions: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "defaults" => defaults,
              "answers" => answers,
              "questions" => questions,
              "yes" => yes
            }
            _call("psm.section.show", params, &)
          end
        end

        # psm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The psm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of psm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of psm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method psm.git.diff (psm git diff). Grant: read. Package: anfs/psm.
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
            _call("psm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method psm.git.status (psm git status). Grant: read. Package: anfs/psm.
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
            _call("psm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method psm.git.check (psm git check). Grant: read. Package: anfs/psm.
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
            _call("psm.git.check", params, &)
          end

          # psm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of psm.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of psm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method psm.git.history.list (psm git history list; aliases: ls). Grant: read. Package: anfs/psm.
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
              _call("psm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method psm.git.history.show (psm git history show). Grant: read. Package: anfs/psm.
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
              _call("psm.git.history.show", params, &)
            end
          end
        end

        # psm config: 1 method
        class Config < ::Anfs::SDK::Tool
          # The result of psm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method psm.config.validate (psm config validate). Grant: read. Package: anfs/psm.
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
            _call("psm.config.validate", params, &)
          end
        end

        # psm installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of psm.installation.validate: a row with the fields detail (String, nil), field (String,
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
          # Method psm.installation.validate (psm installation validate). Grant: read. Package: anfs/psm.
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
            _call("psm.installation.validate", params, &)
          end
        end
      end
    end
  end
end
