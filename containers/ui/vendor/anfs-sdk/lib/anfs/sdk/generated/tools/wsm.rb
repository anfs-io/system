# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # spaces: directories of your sources, linked into place with their repositories
      #
      # The tool wsm (anfs/wsm). wsm: 1 method, the groups space, section, file, repo, skill, mcp, id,
      # event, policy, projection, config, git, installation.
      class Wsm < ::Anfs::SDK::Tool
        # The wsm space commands
        def space
          @space ||= Space.new(@client)
        end

        # The wsm section commands
        def section
          @section ||= Section.new(@client)
        end

        # The wsm file commands
        def file
          @file ||= File.new(@client)
        end

        # The wsm repo commands
        def repo
          @repo ||= Repo.new(@client)
        end

        # The wsm skill commands
        def skill
          @skill ||= Skill.new(@client)
        end

        # The wsm mcp commands
        def mcp
          @mcp ||= Mcp.new(@client)
        end

        # The wsm id commands
        def id
          @id ||= Id.new(@client)
        end

        # The wsm event commands
        def event
          @event ||= Event.new(@client)
        end

        # The wsm policy commands
        def policy
          @policy ||= Policy.new(@client)
        end

        # The wsm projection commands
        def projection
          @projection ||= Projection.new(@client)
        end

        # The wsm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The wsm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The wsm installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # Rewrite space.yml from the old shape to the new
        #
        # Rewrite each space.yml SPEC names (none: the space at ., a prefix: every
        # space under it) in its source, into the shape by package (anfs-98gdy): the
        # space's own keys at the top (id, description, repositories, sections), then one block per
        # package that reads a part, keyed by the package (wsm, psm, dsm, pcm, pmm,
        # agm, anfsd, telemetry, hrm, in that order), each under its
        # package's one-line comment: skills: becomes psm.skills (wsm.inherit_skills
        # psm.inherit), stores: and notices: dsm's, containers: pcm's, machines:
        # pmm's, coordinator: agm.coordinator ({harness: X} for X), agents: its
        # coordinator agm.coordinator, its hooks agm.hooks (its other entries,
        # roles, are dropped and said: anfs-5biq8; so are agm.agents': its
        # coordinator becomes agm.coordinator), mcp: agm.mcp, anfs: wsm.anfs, approvals:,
        # access:, rules:, post_merge: and dispatcher: anfsd's, reports: rsm's,
        # context: cxm's, people: hrm's. Each comment moves with its key (a
        # commented-out key with it too), as written: nothing is reflowed. A file of
        # two YAML documents becomes one; a space with no id gets one (as wsm id create
        # writes it). Before that, the older shape: a repository's role: docs or
        # register becomes stores by its name (role: reference is dropped and said);
        # policy: becomes notices: and approvals: (its guard dropped and said);
        # stores.also, guard.also, policy's governs and links: become repositories
        # entries with source:; dispatch: becomes rules: (as: is wake:). A skill no
        # source has (an anfs/ address no source holds) is dropped, and said.
        # --commit commits them in their sources. A space already in the new shape is
        # left as it is
        #
        # Method wsm.migrate (wsm migrate). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print each file's diff, write nothing
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param spec [String, Numeric] (the argument [spec]; spec)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def migrate(
          dry_run: nil,
          commit: nil,
          no_commit: nil,
          yes: nil,
          spec: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "commit" => commit,
            "no_commit" => no_commit,
            "yes" => yes,
            "spec" => spec
          }
          _call("wsm.migrate", params, &)
        end

        # wsm space: 11 methods
        class Space < ::Anfs::SDK::Tool
          # The result of wsm.space.list: a row with the fields coordinator (String, nil), coordinator_holder
          # (Hash, nil), coordinator_kind (String, nil), description (String, nil), dir (String, nil), file
          # (String, nil), harness (String, nil), id (String, nil), in_the_way (String, nil), lease (Hash, nil),
          # lease_summary (String, nil), leftover (String, nil), missing (String, nil), next (String, nil),
          # next_summary (String, nil), note (String, nil), parent (String, nil), reason (String, nil), sections
          # (Hash, nil), sources (Hash, nil), space (String, nil), stamp (String, nil), state (String, nil),
          # status (String, nil), version (String, nil), wrong (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            coordinator: nil,
            coordinator_holder: nil,
            coordinator_kind: nil,
            description: nil,
            dir: nil,
            file: nil,
            harness: nil,
            id: nil,
            in_the_way: nil,
            lease: nil,
            lease_summary: nil,
            leftover: nil,
            missing: nil,
            next: nil,
            next_summary: nil,
            note: nil,
            parent: nil,
            reason: nil,
            sections: nil,
            sources: nil,
            space: nil,
            stamp: nil,
            state: nil,
            status: nil,
            version: nil,
            wrong: nil
          )

          # The result of wsm.space.show: the object with the fields coordinator (String, nil), description
          # (String, nil), dir (String, nil), files (Array<Hash>), id (String, nil), links (Array<Hash>), merged
          # (String, nil), next (String, nil), note (String, nil), parent (String, nil), reason (String, nil),
          # recorded (Array<Hash>), repos (Array<Hash>), sections (String, nil), settings (String, nil), skills
          # (Array<Hash>), space (String, nil), space_yml (String, nil), stamp (String, nil), state (String,
          # nil), status (String, nil), version (String, nil).
          #
          # ShowResult::FilesItem: file (String, nil), status (String, nil).
          #
          # ShowResult::LinksItem: dest (String, nil), src (String, nil), status (String, nil).
          #
          # ShowResult::RecordedItem: recorded (String, nil), wanted (String, nil), what (String, nil).
          #
          # ShowResult::ReposItem: ahead (String, nil), dir (String, nil), name (String, nil), path (String,
          # nil), repository (String, nil), source (String, nil), status (String, nil), url (String, nil).
          #
          # ShowResult::SkillsItem: from (String, nil), name (String, nil), repo (String, nil), skill (String,
          # nil), status (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            coordinator: nil,
            description: nil,
            dir: nil,
            files: ::Anfs::SDK::Result.many(
              file: nil,
              status: nil
            ),
            id: nil,
            links: ::Anfs::SDK::Result.many(
              dest: nil,
              src: nil,
              status: nil
            ),
            merged: nil,
            next: nil,
            note: nil,
            parent: nil,
            reason: nil,
            recorded: ::Anfs::SDK::Result.many(
              recorded: nil,
              wanted: nil,
              what: nil
            ),
            repos: ::Anfs::SDK::Result.many(
              ahead: nil,
              dir: nil,
              name: nil,
              path: nil,
              repository: nil,
              source: nil,
              status: nil,
              url: nil
            ),
            sections: nil,
            settings: nil,
            skills: ::Anfs::SDK::Result.many(
              from: nil,
              name: nil,
              repo: nil,
              skill: nil,
              status: nil
            ),
            space: nil,
            space_yml: nil,
            stamp: nil,
            state: nil,
            status: nil,
            version: nil
          )

          # The result of wsm.space.use: the object with the fields directory (String, nil), from (String, nil),
          # id (String, nil), space (String, nil).
          UseResult = ::Anfs::SDK::Result.define(
            directory: nil,
            from: nil,
            id: nil,
            space: nil
          )

          # The result of wsm.space.validate: a row with the fields description (String, nil), field (String,
          # nil), level (String, nil), message (String, nil), space (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            description: nil,
            field: nil,
            level: nil,
            message: nil,
            space: nil
          )

          # The spaces at and below here: each one's state, and what fixes it
          #
          # The spaces the sources define, at and below the active space (the current
          # directory's, as ls: in a space, it and the spaces below it; outside every
          # organisation, all). --space SPACES lists those in its place (a comma list:
          # ids, names, an organisation's; all: every space). --json's sources are the
          # sources each space works on (its source: entries, linked in), by path:
          # source, name, dir (the source's clone), status (the link's); version its
          # space.yml's blob (what a command that rewrites it takes as --if).
          # HARNESS is the kind of the coordinator lease's holder (the word its
          # adapter gives, or shell; agm coordinator show <space>), LEASE that lease: live and its last renewal,
          # expired and
          # when, dead (its holder's process is gone), - (never held, or free). NEXT is
          # the command that fixes the row, why in parentheses. STATE:
          #   ok             installed as space.yml says
          #   not installed  not in its organisation's spaces/: wsm install SPACE
          #   incomplete     installed, and something space.yml declares is missing or
          #                  wrong on disk (a link, a clone, a source's or a skill's link,
          #                  a leftover, a path in the way, no id): wsm install (-f moves
          #                  what is in the way aside), wsm id create for an id
          #   stale          installed from an older space.yml: what install records
          #                  beside it (coordinator policy, wsm.anfs) differs: wsm install
          #   invalid        space.yml does not validate: wsm validate SPACE (or migrate)
          #   not in the source  installed, its source dropped it: wsm remove SPACE
          # Incomplete and stale: incomplete, NEXT naming both (wsm help spaces: --json)
          #
          # Method wsm.space.list (wsm list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param lease_summary [String, Array<String>] Only the rows whose lease_summary matches: globs
          #   (--lease_summary=GLOBS)
          # @param next_summary [String, Array<String>] Only the rows whose next_summary matches: globs
          #   (--next_summary=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param coordinator_kind [String, Array<String>] Only the rows whose coordinator_kind matches: globs
          #   (--coordinator_kind=GLOBS)
          # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param missing [String, Array<String>] Only the rows whose missing matches: globs (--missing=GLOBS)
          # @param wrong [String, Array<String>] Only the rows whose wrong matches: globs (--wrong=GLOBS)
          # @param in_the_way [String, Array<String>] Only the rows whose in_the_way matches: globs
          #   (--in_the_way=GLOBS)
          # @param leftover [String, Array<String>] Only the rows whose leftover matches: globs
          #   (--leftover=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param coordinator [String, Array<String>] Only the rows whose coordinator matches: globs
          #   (--coordinator=GLOBS)
          # @param coordinator_holder [String, Array<String>] Only the rows whose coordinator_holder matches:
          #   globs (--coordinator_holder=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param lease [String, Array<String>] Only the rows whose lease matches: globs (--lease=GLOBS)
          # @param next [String, Array<String>] Only the rows whose next matches: globs (--next=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param parent [String, Array<String>] Only the rows whose parent matches: globs (--parent=GLOBS)
          # @param stamp [String, Array<String>] Only the rows whose stamp matches: globs (--stamp=GLOBS)
          # @param sections [String, Array<String>] Only the rows whose sections matches: globs
          #   (--sections=GLOBS)
          # @param sources [String, Array<String>] Only the rows whose sources matches: globs (--sources=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] A space, a prefix (lgat/), or a directory (., ../lgat) as ls takes one
          #   (the argument [spec]; spec)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            state: nil,
            harness: nil,
            lease_summary: nil,
            next_summary: nil,
            status: nil,
            coordinator_kind: nil,
            note: nil,
            dir: nil,
            missing: nil,
            wrong: nil,
            in_the_way: nil,
            leftover: nil,
            id: nil,
            coordinator: nil,
            coordinator_holder: nil,
            file: nil,
            lease: nil,
            next: nil,
            reason: nil,
            parent: nil,
            stamp: nil,
            sections: nil,
            sources: nil,
            version: nil,
            description: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "state" => state,
              "harness" => harness,
              "lease_summary" => lease_summary,
              "next_summary" => next_summary,
              "status" => status,
              "coordinator_kind" => coordinator_kind,
              "note" => note,
              "dir" => dir,
              "missing" => missing,
              "wrong" => wrong,
              "in_the_way" => in_the_way,
              "leftover" => leftover,
              "id" => id,
              "coordinator" => coordinator,
              "coordinator_holder" => coordinator_holder,
              "file" => file,
              "lease" => lease,
              "next" => binding.local_variable_get(:next),
              "reason" => reason,
              "parent" => parent,
              "stamp" => stamp,
              "sections" => sections,
              "sources" => sources,
              "version" => version,
              "description" => description,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("wsm.space.list", params, &)
          end

          # One space: its state, its space.yml, its skills and repositories
          #
          # One space by its id (as wsm ls names it, not a prefix): wsm ls's keys and
          # its files and links, then each skill and repository it declares (as skill ls
          # and repo ls list them, a repository by its name), its policy
          # (agm.coordinator and wsm.anfs, each value's layer named: space.yml,
          # ANFS_WSM_ANFS or wsm's default; --json merged: values, provenance, layers), its
          # settings (wsm:, inherited down the spaces, each value's layer named; --json
          # settings), the policy wsm install recorded beside that policy, and its
          # space.yml as written, and its version (--json: space.yml's blob). The other
          # packages' blocks are theirs (sections: dsm.stores, agm.hooks, ...); parent,
          # stamp, sections and version are wsm ls --json's too
          #
          # Method wsm.space.show (wsm show). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (required; the argument space; space)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            space:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space
            }
            _call("wsm.space.show", params, &)
          end

          # Link spaces and clone their repositories
          #
          # Link spaces into ~/.local/share/anfs/organizations/<org>/spaces/<rest> (the
          # space <org>/<rest>; its root space's: spaces/) and clone their repositories,
          # dependencies first. SPEC is an id (org, org/path, or a path) or a
          # prefix ending in / (org/, org/path/); none is the space at .
          #
          # Method wsm.space.install (wsm install). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param force [Boolean] Move what is in the way aside ($ANFS_WSM_STATE_HOME/backup) and link
          # @param yes [Boolean] Do not ask before installing a prefix
          # @param spec [String, Numeric, Array<String, Numeric>] (the argument [spec...]; spec)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            dry_run: nil,
            force: nil,
            yes: nil,
            spec: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "force" => force,
              "yes" => yes,
              "spec" => spec
            }
            _call("wsm.space.install", params, &)
          end

          # Unlink installed spaces; clones and your files stay
          #
          # Unlink each installed space, the deepest first: its skills and their
          # links, its links, its files' links and leftovers, its MCP servers in its
          # harnesses' files, its coordinator's policy, its space.yml. Clones and
          # your files stay. -n prints the plan and changes nothing; without -y the
          # plan comes before the question.
          #
          # Method wsm.space.remove (wsm remove; aliases: rm). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each link, file and record that goes; change nothing
          # @param yes [Boolean] Do not ask before unlinking
          # @param space [String, Numeric, Array<String, Numeric>] (required; the argument space...; space)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            space:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "space" => space
            }
            _call("wsm.space.remove", params, &)
          end

          # Create a space in a source
          #
          # Create a space in a source: SOURCE/PATH anywhere, or a PATH below
          # where you are. With ANFS_SCOPE=directory a bare NAME is a child of the
          # active space (anfs/marketing in wsm path anfs), and show, path, cd,
          # install and remove take one the same way. Installed too when the space
          # around it is. --commit commits its space.yml in the source.
          #
          # Every package that owns a block of space.yml (package.yml meta:
          # section:, the block keyed by its name) and has a command gives its part:
          # with -i each asks its questions at the terminal; without, each takes its
          # defaults, from the machine's, the organisation's and the ancestors'
          # sections: maps (by block). wsm writes the blocks in their order, each under
          # its package's one-line comment, checks the result against the schemas and
          # writes the file once, silent but for what comes next (-v says which
          # package wrote what). wsm section list shows what would be asked; --answers
          # gives the answers, by block
          #
          # Method wsm.space.create (wsm create; aliases: new). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param answers [String, Numeric] The answers, a JSON object by block: {"dsm": {"store": "own"}}
          #   (JSON)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (required; the argument space; space)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            space:,
            answers: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "answers" => answers,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "space" => space
            }
            _call("wsm.space.create", params, &)
          end

          # Go to an installed space; none: the active one
          #
          # Method wsm.space.cd (wsm cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [Boolean] Its directory in the source
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param query [String, Numeric] (the argument [query]; query)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            source: nil,
            yes: nil,
            query: nil,
            &
          )
            params = {
              "source" => source,
              "yes" => yes,
              "query" => query
            }
            _call("wsm.space.cd", params, &)
          end

          # Make a space the active one in this shell (the wsm shell function)
          #
          # The active space is the one every tool acts in: the command line's
          # (--space), else ANFS_SPACE, else the current directory's (wsm help
          # entering). wsm space use SPACE sets ANFS_SPACE in this shell to the space's
          # path (SPACE: a path, a space id, or a bare name from the directory); - clears
          # it. With none, the active space and where it comes from. Setting it needs
          # the wsm shell function: a program cannot change its shell's environment
          #
          # Method wsm.space.use (wsm use). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
          # @return [UseResult] a frozen Data: the fields are UseResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def use(
            yes: nil,
            space: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space
            }
            _call("wsm.space.use", params, &)
          end

          # Complete a space, as its on_enter says, then run CMD in it
          #
          # What entering a space does (wsm cd runs it, as an agent session's start
          # does): what wsm ls calls incomplete or stale is completed by wsm install's
          # own steps, as the space's wsm.on_enter says: auto, all of it; ask, the links,
          # and at a terminal it asks before a clone or the coordinator's setup; off,
          # nothing. Then CMD, when given, runs in the space's directory with ANFS_SPACE
          # set to its id; the exit status is CMD's, and what the completion said goes
          # to stderr. No SPACE: the active one, installed (wsm help entering)
          #
          # Method wsm.space.exec (wsm exec). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what the completion would do (no CMD)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
          # @param cmd [String, Numeric, Array<String, Numeric>] The command, after -- (the argument [cmd...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def exec(
            dry_run: nil,
            yes: nil,
            space: nil,
            cmd: nil,
            passthrough: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "space" => space,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("wsm.space.exec", params, &)
          end

          # Print that path; no QUERY means the active space (ANFS_SPACE, else .'s)
          #
          # Method wsm.space.path (wsm path). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [Boolean] Its directory in the source
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param query [String, Numeric] (the argument [query]; query)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            source: nil,
            yes: nil,
            query: nil,
            &
          )
            params = {
              "source" => source,
              "yes" => yes,
              "query" => query
            }
            _call("wsm.space.path", params, &)
          end

          # Check space.yml against its schema
          #
          # Check each space.yml SPEC names (none: the space at .) against its schema
          # (~/.local/share/anfs/tools/wsm/space.schema.yml, with each installed package's block
          # schema): a row per finding, naming the field,
          # with the schema's description; ok when there is none. Errors are what wsm
          # refuses or the schema does not allow; warnings, what is kept and read as none
          # or not read at all. Each package's block is checked against its package's
          # schema (package.yml meta: section:); a block whose package is not installed
          # here is a warning, kept; the old shape is an error (wsm migrate). Two checks
          # down the tree (anfs-r43pk): the guard's except names only the space's own
          # repositories (another space's is an error: its own space.yml states it, wsm
          # migrate moves it), and a policy (lib/anfs/policies: the guard's level,
          # anfsd.approvals) a child space tightens only: a looser value than a space above
          # states is a warning (not applied: the stricter stands, wsm policy ls), an
          # error where its reader takes each space's own yet. Exit 1 on an error
          #
          # Method wsm.space.validate (wsm validate). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param level [String, Array<String>] Only the rows whose level matches: globs (--level=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param message [String, Array<String>] Only the rows whose message matches: globs (--message=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] (the argument [spec]; spec)
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            yes: nil,
            space: nil,
            level: nil,
            field: nil,
            message: nil,
            description: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "level" => level,
              "field" => field,
              "message" => message,
              "description" => description,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("wsm.space.validate", params, &)
          end

          # Move a space to another source, with its history
          #
          # Move a space to another source, with its history (commits in both; nothing is
          # pushed): replayed when it replays exactly, else copied in one commit naming the origin
          #
          # Method wsm.space.move (wsm move; aliases: mv). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Despite other uncommitted changes, dependents it breaks, stacks naming it
          # @param dry_run [Boolean] Print the checks, the commits to replay and the steps; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec [String, Numeric] (required; the argument spec; spec)
          # @param source [String, Numeric] (required; the argument source; source)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def move(
            spec:,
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
              "spec" => spec,
              "source" => source
            }
            _call("wsm.space.move", params, &)
          end
        end

        # wsm section: 2 methods
        class Section < ::Anfs::SDK::Tool
          # The result of wsm.section.list: a row with the fields default (String, nil), from (String, nil), key
          # (String, nil), package (String, nil), questions (Numeric, nil), section (Hash, nil), space (String,
          # nil), tool (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            default: nil,
            from: nil,
            key: nil,
            package: nil,
            questions: nil,
            section: nil,
            space: nil,
            tool: nil
          )

          # What wsm create would ask for a space: each package's block
          #
          # Each package's block of a new space's space.yml: KEY (the block: the
          # package's name) TOOL FROM DEFAULT QUESTIONS, how many it asks (--json:
          # them, for a form) and the default in force, with the layer it comes from
          # (machine.yml, the organisation, an ancestor's sections:) or the tool's
          # own. A package with no command (its schema alone) is not listed. Nothing
          # is written
          #
          # Method wsm.section.list (wsm section list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param key [String, Array<String>] Only the rows whose key matches: globs (--key=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param default [String, Array<String>] Only the rows whose default matches: globs (--default=GLOBS)
          # @param questions [String, Array<String>] Only the rows whose questions matches: globs
          #   (--questions=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param section [String, Array<String>] Only the rows whose section matches: globs (--section=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param space_arg [String, Numeric] (required; the argument space; space)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            space_arg:,
            yes: nil,
            key: nil,
            tool: nil,
            from: nil,
            default: nil,
            questions: nil,
            package: nil,
            space: nil,
            section: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "yes" => yes,
              "key" => key,
              "tool" => tool,
              "from" => from,
              "default" => default,
              "questions" => questions,
              "package" => package,
              "space" => space,
              "section" => section,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "space_arg" => space_arg
            }
            _call("wsm.section.list", params, &)
          end

          # Set a package's block in a space's space.yml, whole
          #
          # Set SPACE's BLOCK (a package's part of its space.yml, keyed by the
          # package's name) to --value, a JSON map, whole; null takes it out. A
          # caller that changes one key reads the block, changes it and sets it. The
          # value is checked against the block's schema as wsm validate checks it; a
          # block no installed package declares is refused, but taken out with null (a
          # retired one's: rsm:, cxm:). The rest of the file
          # stays as written, its comments too; a new block goes where wsm create
          # writes it, under its package's one-line comment. --commit commits
          # space.yml in its source. --json: {space, block, value, file, commit}
          #
          # Method wsm.section.update (wsm section update; aliases: set). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param value [String, Numeric] The block, a JSON map (null: take it out) (JSON)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (required; the argument space; space)
          # @param block [String, Numeric] The block: its package's name (required; the argument block; block)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            space:,
            block:,
            value: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "value" => value,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "space" => space,
              "block" => block
            }
            _call("wsm.section.update", params, &)
          end
        end

        # wsm file: 1 method
        class File < ::Anfs::SDK::Tool
          # Move files from the spaces tree into the source and link them back
          #
          # Method wsm.file.adopt (wsm file adopt). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say each file it would move into the source; change nothing
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def adopt(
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
              "file" => file
            }
            _call("wsm.file.adopt", params, &)
          end
        end

        # wsm repo: 9 methods
        class Repo < ::Anfs::SDK::Tool
          # The result of wsm.repo.list: a row with the fields ahead (String, nil), dir (String, nil),
          # directories (Array<String>), name (String, nil), path (String, nil), repository (String, nil),
          # source (String, nil), source_dir (String, nil), space (String, nil), status (String, nil), url
          # (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            dir: nil,
            directories: :array,
            name: nil,
            path: nil,
            repository: nil,
            source: nil,
            source_dir: nil,
            space: nil,
            status: nil,
            url: nil
          )

          # The result of wsm.repo.find: a row with the fields by (String, nil), dir (String, nil), repository
          # (String, nil), space (String, nil), url (String, nil).
          FindResult = ::Anfs::SDK::Result.define(
            by: nil,
            dir: nil,
            repository: nil,
            space: nil,
            url: nil
          )

          # The result of wsm.repo.push: a row with the fields branch (String, nil), commits (String, nil),
          # error (String, nil), repository (String, nil), status (String, nil), upstream (String, nil).
          PushResult = ::Anfs::SDK::Result.define(
            branch: nil,
            commits: nil,
            error: nil,
            repository: nil,
            status: nil,
            upstream: nil
          )

          # The result of wsm.repo.show: a row with the fields dir (String, nil), id (String, nil), repository
          # (String, nil), status (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            dir: nil,
            id: nil,
            repository: nil,
            status: nil
          )

          # Each repository under SPEC, and its git state
          #
          # Each repository under SPEC, none: the active space's and those of the spaces below it
          # (the current directory's; outside every space, every one); --space SPACES
          # those spaces' in its place (a comma list; all: every space). Its URL is
          # --json only (or --columns=repository,url). --instances: the repositories
          # flagged instances: true alone, each with the instances' directories at its
          # top (DIRECTORIES: the installed packages' meta.instances, looked at).
          #
          # Method wsm.repo.list (wsm repo list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param instances [Boolean] The repositories that hold instances, and what each holds
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param ahead [String, Array<String>] Only the rows whose ahead matches: globs (--ahead=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param source_dir [String, Array<String>] Only the rows whose source_dir matches: globs
          #   (--source_dir=GLOBS)
          # @param directories [String, Array<String>] Only the rows whose directories matches: globs
          #   (--directories=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] (the argument [spec]; spec)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            instances: nil,
            yes: nil,
            repository: nil,
            status: nil,
            url: nil,
            ahead: nil,
            space: nil,
            path: nil,
            dir: nil,
            name: nil,
            source: nil,
            source_dir: nil,
            directories: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "instances" => instances,
              "yes" => yes,
              "repository" => repository,
              "status" => status,
              "url" => url,
              "ahead" => ahead,
              "space" => space,
              "path" => path,
              "dir" => dir,
              "name" => name,
              "source" => source,
              "source_dir" => source_dir,
              "directories" => directories,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("wsm.repo.list", params, &)
          end

          # Where a package's instances are, or where a write of them goes
          #
          # The flagged repositories (instances: true) installed here whose top has
          # DIRECTORY (a package's, its package.yml meta.instances: fleet, deployments,
          # people): every one of the organisation's, the union a read takes (--space S:
          # S's subtree; none: the active space's organisation; outside every space,
          # every organisation's), and the package's default holder (.anfs) when it has
          # it. --write: the one a write goes to: the nearest up the space tree from S
          # (none: the active space) that has it, else the organisation's only one,
          # else the package's default holder, else none (the tool's --repository names
          # one). BY says which: nearest, only, default, flagged. Two at one space are
          # refused (wsm validate warns)
          #
          # Method wsm.repo.find (wsm repo find). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param write [Boolean] The one repository a write goes to
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param directory [String, Numeric] The instances' directory (fleet, deployments, people) (required;
          #   the argument directory)
          # @return [Array<FindResult>, Anfs::SDK::Page] a row each: the fields are FindResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def find(
            directory:,
            write: nil,
            yes: nil,
            repository: nil,
            space: nil,
            by: nil,
            dir: nil,
            url: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "write" => write,
              "yes" => yes,
              "repository" => repository,
              "space" => space,
              "by" => by,
              "dir" => dir,
              "url" => url,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "directory" => directory
            }
            _call("wsm.repo.find", params, &)
          end

          # Clone the repositories installed spaces declare
          #
          # Clone what the installed spaces under SPEC declare and is missing (none:
          # the active space and the spaces below it), or the one REPOSITORY (as repo list
          # names it); nothing is pulled. A source: entry's source is cloned where
          # anfs keeps it, and linked
          #
          # Method wsm.repo.install (wsm repo install). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param space [String, Numeric] These spaces and the spaces below them, in place of the active space:
          #   a comma list of ids or names (an organisation's: its spaces; all: every space) (SPACES)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec_or_repository [String, Numeric] (the argument [spec-or-repository]; spec-or-repository)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            dry_run: nil,
            space: nil,
            yes: nil,
            spec_or_repository: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes,
              "spec_or_repository" => spec_or_repository
            }
            _call("wsm.repo.install", params, &)
          end

          # Add a new repository to a space: its entry, and its clone here
          #
          # Declare a new repository in SPACE's space.yml (its url, NAME its path
          # when the url's name is another; --instances: instances: true, a holder
          # of the organisation's instances), and, when SPACE is installed, make its
          # clone: an empty repository on main, origin the url (its identity is its
          # entry in space.yml: nothing is written into it). The remote is yours to
          # make (private, as you choose): nothing is sent to it; its first push, after
          # its first commit, is git push -u origin main in the clone. --commit
          # commits space.yml in its source
          #
          # Method wsm.repo.create (wsm repo create; aliases: new). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param url [String, Numeric] The repository's remote (its address; made by you) (URL)
          # @param instances [Boolean] It holds instances: instances: true on its entry
          # @param dry_run [Boolean] Say what would be done
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (required; the argument space; space)
          # @param name [String, Numeric] The repository's directory in the space (required; the argument name)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            space:,
            name:,
            url: nil,
            instances: nil,
            dry_run: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "url" => url,
              "instances" => instances,
              "dry_run" => dry_run,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "space" => space,
              "name" => name
            }
            _call("wsm.repo.create", params, &)
          end

          # Push the current branch of each clone to its upstream
          #
          # Push the current branch of each clone to its upstream (plain git
          # push: never forced, no --set-upstream); one with uncommitted changes
          # still pushes its commits. Name repositories (as repo list does), or specs
          # (an id: that space's; a prefix like cnfs/: every space under it), or --all:
          # the active space's and those of the spaces below it (the current directory's), or the
          # --space SPACES' (all: every space's). A source: entry (a source linked into the space)
          # is the source's clone, pushed as anfs source push pushes it.
          #
          # Method wsm.repo.push (wsm repo push). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every repository ahead of its upstream, in the active space
          # @param space [String, Numeric] These spaces and the spaces below them, in place of the active space:
          #   a comma list of ids or names (an organisation's: its spaces; all: every space) (SPACES)
          # @param dry_run [Boolean] Say what would be pushed: the branch, its upstream, the commits
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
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
          # @param spec_or_repository [String, Numeric, Array<String, Numeric>] (the argument
          #   [spec-or-repository...]; spec-or-repository)
          # @return [Array<PushResult>, Anfs::SDK::Page] a row each: the fields are PushResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def push(
            all: nil,
            space: nil,
            dry_run: nil,
            yes: nil,
            repository: nil,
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
            spec_or_repository: nil,
            &
          )
            params = {
              "all" => all,
              "space" => space,
              "dry_run" => dry_run,
              "yes" => yes,
              "repository" => repository,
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
              "spec_or_repository" => spec_or_repository
            }
            _call("wsm.repo.push", params, &)
          end

          # Move a repository to another space, its clone with it
          #
          # Move REPOSITORY (as repo list names it, or a bare name from the directory)
          # to SPACE: its entry leaves its space's space.yml for SPACE's, comments and
          # keys kept, and its clone moves in one rename, so its uncommitted changes,
          # stashes, branches and worktrees go with it (the worktrees elsewhere are
          # repaired). A source: entry's link moves; the source stays where anfs keeps
          # it. Refused when something is at the new place, or it is on another
          # filesystem. As mv: silent when it is done, -v says each step as it is
          # done, -n each step it would take; it asks first only with -i. --commit
          # commits the two space.yml in their sources
          #
          # Method wsm.repo.move (wsm repo move; aliases: mv). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say every step, change nothing
          # @param verbose [Boolean] Say each step as it is done
          # @param interactive [Boolean] Ask before moving (as mv -i)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Numeric] (required; the argument repository; repository)
          # @param space [String, Numeric] (required; the argument space; space)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def move(
            repository:,
            space:,
            dry_run: nil,
            verbose: nil,
            interactive: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "verbose" => verbose,
              "interactive" => interactive,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "repository" => repository,
              "space" => space
            }
            _call("wsm.repo.move", params, &)
          end

          # Print a repository's clone: a space and its path, or its id
          #
          # Print a repository's clone: SPACE and REPO (its path in that space), the one
          # REPOSITORY as repo list names it (<space>/<path>), or a REPO of the active
          # space; a source: entry's is the source's clone. 1 when no space declares it,
          # 69 when it is not cloned here (wsm repo install)
          #
          # Method wsm.repo.path (wsm repo path). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space_or_repository [String, Numeric] a space (REPO next), <space>/<path>, or a path in the
          #   active space (required; the argument space-or-repository; space-or-repository)
          # @param repo [String, Numeric] its path in SPACE (the argument [repo]; repo)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            space_or_repository:,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "space_or_repository" => space_or_repository,
              "repo" => repo
            }
            _call("wsm.repo.path", params, &)
          end

          # Go to a repository's clone: a space and its path, or its id
          #
          # Method wsm.repo.cd (wsm repo cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space_or_repository [String, Numeric] a space (REPO next), <space>/<path>, or a path in the
          #   active space (required; the argument space-or-repository; space-or-repository)
          # @param repo [String, Numeric] its path in SPACE (the argument [repo]; repo)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            space_or_repository:,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "space_or_repository" => space_or_repository,
              "repo" => repo
            }
            _call("wsm.repo.cd", params, &)
          end

          # A repository's id: .anfs/id on its default branch
          #
          # Each repository under SPEC (none: the active space's), or the one
          # REPOSITORY (as repo list names it), and its id: the file .anfs/id on its default branch, one line of
          # 10 of
          # a-z0-9, never changed (a document store's index is named by it). STATUS ok, no
          # id, uncommitted (in the working tree, not on the default branch yet),
          # invalid id, duplicate id, not cloned
          #
          # Method wsm.repo.show (wsm repo show). Grant: read, write with new. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param new [Boolean] Write an id into each clone named that has none (never changes one), to commit
          #   there
          # @param space [String, Numeric] These spaces and the spaces below them, in place of the active space:
          #   a comma list of ids or names (an organisation's: its spaces; all: every space) (SPACES)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec_or_repository [String, Numeric] (the argument [spec-or-repository]; spec-or-repository)
          # @return [Array<ShowResult>, Anfs::SDK::Page] a row each: the fields are ShowResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            new: nil,
            space: nil,
            yes: nil,
            repository: nil,
            status: nil,
            id: nil,
            dir: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec_or_repository: nil,
            &
          )
            params = {
              "new" => new,
              "space" => space,
              "yes" => yes,
              "repository" => repository,
              "status" => status,
              "id" => id,
              "dir" => dir,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec_or_repository" => spec_or_repository
            }
            _call("wsm.repo.show", params, &)
          end
        end

        # wsm skill: 4 methods
        class Skill < ::Anfs::SDK::Tool
          # The result of wsm.skill.list: a row with the fields from (String, nil), name (String, nil), repo
          # (String, nil), skill (String, nil), space (String, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            from: nil,
            name: nil,
            repo: nil,
            skill: nil,
            space: nil,
            status: nil
          )

          # The result of wsm.skill.show: the object with the fields how (String, nil), links (Array<Hash>),
          # name (String, nil), path (String, nil), repo (String, nil), skill (String, nil), skill_md (String,
          # nil), space (String, nil), status (String, nil).
          #
          # ShowResult::LinksItem: path (String, nil), state (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            how: nil,
            links: ::Anfs::SDK::Result.many(
              path: nil,
              state: nil
            ),
            name: nil,
            path: nil,
            repo: nil,
            skill: nil,
            skill_md: nil,
            space: nil,
            status: nil
          )

          # Each skill an installed space has, and its state there
          #
          # Each skill a space under SPEC has (none: the active space and the
          # spaces below it), its own and those of the spaces above it while it inherits them (psm.inherit: true
          # unless a space says false), and its
          # state there (--space SPACES: those spaces' in place of the active space;
          # all: every space); --json from names the space that states it
          #
          # Method wsm.skill.list (wsm skill list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param skill [String, Array<String>] Only the rows whose skill matches: globs (--skill=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param repo [String, Array<String>] Only the rows whose repo matches: globs (--repo=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] (the argument [spec]; spec)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            skill: nil,
            status: nil,
            repo: nil,
            space: nil,
            name: nil,
            from: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "skill" => skill,
              "status" => status,
              "repo" => repo,
              "space" => space,
              "name" => name,
              "from" => from,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("wsm.skill.list", params, &)
          end

          # One skill a space declares: its state, where it is, its SKILL.md
          #
          # One skill a space declares (<space id>/<name>, as skill ls names it): its
          # state there, how it is installed (link: a source's skill; npx: the skills
          # CLI's copy), its directory, each place in the space it is linked or copied
          # to with that one's state, and its SKILL.md as written
          #
          # Method wsm.skill.show (wsm skill show). Grant: read. Package: anfs/wsm.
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
            _call("wsm.skill.show", params, &)
          end

          # Install the skills of the installed spaces
          #
          # Install the skills of the installed spaces under SPEC (none: the active
          # space and the spaces below it) into their directories, for every detected agent
          # (wsm install does this too)
          #
          # Method wsm.skill.install (wsm skill install). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param space [String, Numeric] These spaces and the spaces below them, in place of the active space:
          #   a comma list of ids or names (an organisation's: its spaces; all: every space) (SPACES)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec [String, Numeric] (the argument [spec]; spec)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            dry_run: nil,
            space: nil,
            yes: nil,
            spec: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes,
              "spec" => spec
            }
            _call("wsm.skill.install", params, &)
          end

          # Remove a space's declared skills
          #
          # Remove a space's declared skills from it (a SPEC), or one of them
          # (<space id>/<name>); skills it does not declare stay
          #
          # Method wsm.skill.remove (wsm skill remove; aliases: rm). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before removing
          # @param dry_run [Boolean] Say what it would remove; change nothing
          # @param spec [String, Numeric, Array<String, Numeric>] (required; the argument spec...; spec)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            spec:,
            yes: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run,
              "spec" => spec
            }
            _call("wsm.skill.remove", params, &)
          end
        end

        # wsm mcp: 1 method
        class Mcp < ::Anfs::SDK::Tool
          # Hand the spaces' MCP servers to every harness's adapter
          #
          # Hand each installed space's MCP servers under SPEC (none: the active space
          # and the spaces below it; agm.mcp, as agm mcp list gives them) to every harness adapter
          # (~/.local/lib/wsm.d/<package>/mcp), which
          # writes them where its harness reads a project's (wsm install does this too)
          #
          # Method wsm.mcp.apply (wsm mcp apply). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param space [String, Numeric] These spaces and the spaces below them, in place of the active space:
          #   a comma list of ids or names (an organisation's: its spaces; all: every space) (SPACES)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec [String, Numeric] (the argument [spec]; spec)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def apply(
            dry_run: nil,
            space: nil,
            yes: nil,
            spec: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes,
              "spec" => spec
            }
            _call("wsm.mcp.apply", params, &)
          end
        end

        # wsm id: 1 method
        class Id < ::Anfs::SDK::Tool
          # The result of wsm.id.create: a row with the fields id (String, nil), space (String, nil), status
          # (String, nil).
          CreateResult = ::Anfs::SDK::Result.define(
            id: nil,
            space: nil,
            status: nil
          )

          # Write an id into each space that has none
          #
          # Write an id into each space SPEC names that has none (never changes one):
          # STATUS kept, new, not written; an installed one's coordinator policy is
          # recorded too
          #
          # Method wsm.id.create (wsm id create; aliases: new). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] (required; the argument spec; spec)
          # @return [Array<CreateResult>, Anfs::SDK::Page] a row each: the fields are CreateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            spec:,
            commit: nil,
            no_commit: nil,
            yes: nil,
            space: nil,
            status: nil,
            id: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "space" => space,
              "status" => status,
              "id" => id,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("wsm.id.create", params, &)
          end
        end

        # wsm event: 2 methods
        class Event < ::Anfs::SDK::Tool
          # The result of wsm.event.list: a row with the fields actor (String, nil), by (String, nil), domain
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
          # The events of the space around . (no SPEC), or the spaces SPEC names: an id
          # is that space, x/ the subtree, oldest first: EVENT (time, type), SUBJECT,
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
          # Method wsm.event.list (wsm event list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)
          #   (WHEN)
          # @param cursor [String, Numeric] Read from the log positions FILE holds (from the ends of the current
          #   files when it does not exist yet), in log order, and save the positions reached into it: resumes
          #   exactly, whatever the ids (FILE)
          # @param follow [Boolean] Keep printing new events as they are appended
          # @param once [Boolean] With -f, print the first match and exit 0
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
            _call("wsm.event.list", params, &)
          end

          # One event, by its id: the line as it is stored
          #
          # One event of the space around . (no SPEC), or the spaces SPEC names: an id
          # is that space, x/ the subtree, by its id (event ls --json's id): the line as
          # the log stores it (a CloudEvent), --json or not; 69 when no event has
          # it
          #
          # Method wsm.event.show (wsm event show). Grant: read. Package: anfs/wsm.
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
            _call("wsm.event.show", params, &)
          end
        end

        # wsm policy: 1 method
        class Policy < ::Anfs::SDK::Tool
          # The result of wsm.policy.list: a row with the fields by (String, nil), declared (String, nil), field
          # (String, nil), from (String, nil), id (String, nil), space (String, nil), value (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            by: nil,
            declared: nil,
            field: nil,
            from: nil,
            id: nil,
            space: nil,
            value: nil
          )

          # Each space's policies, as the spaces above it merge them
          #
          # Each policy of each space under SPEC (none: the active space and the spaces below it),
          # merged down the spaces from the root space: FIELD its path in space.yml, VALUE
          # the one in force (none: no space states it, its reader's default), FROM the
          # space that states it, DECLARED the space's own (one that differs from VALUE is
          # looser, not applied: the stricter stands), BY the tool that reads it (agm: the guard's level, with
          # its machine's defaults and
          # overrides on top, agm guard show; anfsd: anfsd.approvals, from here). --space
          # SPACES: those spaces' in place of the active space (all: every space)
          #
          # Method wsm.policy.list (wsm policy list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param declared [String, Array<String>] Only the rows whose declared matches: globs
          #   (--declared=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] (the argument [spec]; spec)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            field: nil,
            value: nil,
            from: nil,
            declared: nil,
            by: nil,
            id: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "field" => field,
              "value" => value,
              "from" => from,
              "declared" => declared,
              "by" => by,
              "id" => id,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("wsm.policy.list", params, &)
          end
        end

        # wsm projection: 2 methods
        class Projection < ::Anfs::SDK::Tool
          # The result of wsm.projection.validate: a row with the fields detail (String, nil), field (String,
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

          # Publish the installed spaces on the bus
          #
          # Make the bus hold what the installed spaces' files declare: wsm's projection
          # of them in wsm's KV bucket, each space's row of wsm ls --json --space all
          # (its blocks as sections) with its rows of wsm policy ls --json, the key
          # space.<host>.<space id>, and the list of them, spaces.<host>. A row each:
          # published (new or changed), kept (as it is) or removed (no longer
          # installed). Without the list anfsd loads no space. Run when wsm installs or
          # removes a space, by anfs bus up, restart and reload, and every 5 minutes
          # (anfsd's clock: an edit or a pull); 69 without the bus. -n prints the plan
          #
          # Method wsm.projection.apply (wsm projection apply). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each key it would publish or remove; change nothing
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
            _call("wsm.projection.apply", params, &)
          end

          # Compare wsm's projection on the bus with the spaces' files
          #
          # Is the bus as the installed spaces' files say (anfs-1e99h Q13)? A row each:
          # ok (in step), fail (not on the bus, or not as its files say: anfsd loads it as
          # the bus says, or not at all), warn (a key of a space no longer installed);
          # skip without the bus. Only reads; exit 1 on a fail (--strict: a warn too)
          #
          # Method wsm.projection.validate (wsm projection validate). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row on a terminal, the ok ones too
          # @param strict [Boolean] A warn fails too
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
            _call("wsm.projection.validate", params, &)
          end
        end

        # wsm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of wsm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of wsm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # Method wsm.config.list (wsm config list; aliases: ls). Grant: read. Package: anfs/wsm.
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
            _call("wsm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method wsm.config.show (wsm config show). Grant: read. Package: anfs/wsm.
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
            _call("wsm.config.show", params, &)
          end

          # Set settings in wsm.local.env (NAME=VALUE)
          #
          # Method wsm.config.update (wsm config update; aliases: set). Grant: write. Package: anfs/wsm.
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
            _call("wsm.config.update", params, &)
          end

          # Take settings out of wsm.local.env
          #
          # Method wsm.config.remove (wsm config remove; aliases: rm). Grant: write. Package: anfs/wsm.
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
            _call("wsm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method wsm.config.validate (wsm config validate). Grant: read. Package: anfs/wsm.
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
            _call("wsm.config.validate", params, &)
          end
        end

        # wsm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The wsm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of wsm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of wsm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method wsm.git.diff (wsm git diff). Grant: read. Package: anfs/wsm.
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
            _call("wsm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method wsm.git.status (wsm git status). Grant: read. Package: anfs/wsm.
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
            _call("wsm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method wsm.git.check (wsm git check). Grant: read. Package: anfs/wsm.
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
            _call("wsm.git.check", params, &)
          end

          # wsm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of wsm.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of wsm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method wsm.git.history.list (wsm git history list; aliases: ls). Grant: read. Package: anfs/wsm.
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
              _call("wsm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method wsm.git.history.show (wsm git history show). Grant: read. Package: anfs/wsm.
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
              _call("wsm.git.history.show", params, &)
            end
          end
        end

        # wsm installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of wsm.installation.validate: a row with the fields detail (String, nil), field (String,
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
          # Method wsm.installation.validate (wsm installation validate). Grant: read. Package: anfs/wsm.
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
            _call("wsm.installation.validate", params, &)
          end
        end
      end
    end
  end
end
