# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # spaces: directories of your sources, linked into place with their repositories
      #
      # The tool wsm (anfs/wsm). wsm: 16 methods, the groups repo, role, skill, mcp, event, policy,
      # lease, config, home, git.
      class Wsm < ::Anfs::SDK::Tool
        # The wsm repo commands
        def repo
          @repo ||= Repo.new(@client)
        end

        # The wsm role commands
        def role
          @role ||= Role.new(@client)
        end

        # The wsm skill commands
        def skill
          @skill ||= Skill.new(@client)
        end

        # The wsm mcp commands
        def mcp
          @mcp ||= Mcp.new(@client)
        end

        # The wsm event commands
        def event
          @event ||= Event.new(@client)
        end

        # The wsm policy commands
        def policy
          @policy ||= Policy.new(@client)
        end

        # The wsm lease commands
        def lease
          @lease ||= Lease.new(@client)
        end

        # The wsm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The wsm home commands
        def home
          @home ||= Home.new(@client)
        end

        # The wsm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The result of wsm.list: a row with the fields coordinator (String, nil), coordinator_holder (Hash,
        # nil), coordinator_kind (String, nil), dir (String, nil), file (String, nil), harness (String, nil),
        # id (String, nil), in_the_way (String, nil), lease (Hash, nil), lease_summary (String, nil), leftover
        # (String, nil), missing (String, nil), next (String, nil), next_summary (String, nil), note (String,
        # nil), parent (String, nil), reason (String, nil), sections (Hash, nil), space (String, nil), stamp
        # (String, nil), state (String, nil), status (String, nil), wrong (String, nil).
        ListResult = ::Anfs::SDK::Result.define(
          coordinator: nil,
          coordinator_holder: nil,
          coordinator_kind: nil,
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
          space: nil,
          stamp: nil,
          state: nil,
          status: nil,
          wrong: nil
        )

        # The result of wsm.show: the object with the fields containers (Array<String>), coordinator (String,
        # nil), dir (String, nil), files (Array<Hash>), id (String, nil), links (Array<Hash>), machines
        # (Array<String>), merged (String, nil), next (String, nil), note (String, nil), parent (String, nil),
        # reason (String, nil), recorded (Array<Hash>), repos (Array<Hash>), sections (String, nil), settings
        # (String, nil), skills (Array<Hash>), space (String, nil), space_yml (String, nil), stamp (String,
        # nil), state (String, nil), status (String, nil).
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
          containers: :array,
          coordinator: nil,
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
          machines: :array,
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
          status: nil
        )

        # The result of wsm.sections: a row with the fields default (String, nil), from (String, nil), key
        # (String, nil), package (String, nil), questions (Numeric, nil), section (Hash, nil), space (String,
        # nil), tool (String, nil).
        SectionsResult = ::Anfs::SDK::Result.define(
          default: nil,
          from: nil,
          key: nil,
          package: nil,
          questions: nil,
          section: nil,
          space: nil,
          tool: nil
        )

        # The result of wsm.id: a row with the fields id (String, nil), space (String, nil), status (String,
        # nil).
        IdResult = ::Anfs::SDK::Result.define(
          id: nil,
          space: nil,
          status: nil
        )

        # The result of wsm.validate: a row with the fields description (String, nil), field (String, nil),
        # level (String, nil), message (String, nil), space (String, nil).
        ValidateResult = ::Anfs::SDK::Result.define(
          description: nil,
          field: nil,
          level: nil,
          message: nil,
          space: nil
        )

        # The spaces at and below here: each one's state, and what fixes it
        #
        # The spaces the sources define, at and below the current directory (as ls: in
        # a space, it and its subspaces; outside every organisation, all; --all, all).
        # HARNESS is the kind of the coordinator lease's holder (the word its
        # adapter gives, or shell), LEASE that lease: live and its last renewal, expired and
        # when, dead (its holder's process is gone), - (never held, or free). NEXT is
        # the command that fixes the row, why in parentheses. STATE:
        #   ok             installed as space.yml says
        #   not installed  not in the spaces home: wsm install SPACE
        #   incomplete     installed, and something space.yml declares is missing or
        #                  wrong on disk (a link, a clone, a source's or a skill's link,
        #                  a leftover, a path in the way, no id): wsm install (-f moves
        #                  what is in the way aside), wsm id --new for an id
        #   stale          installed from an older space.yml: what install records
        #                  beside it (coordinator policy, anfs:) differs: wsm install
        #   invalid        space.yml does not validate: wsm validate SPACE says why
        #   not in the source  installed, its source dropped it: wsm remove SPACE
        # Incomplete and stale: incomplete, NEXT naming both (wsm help spaces: --json)
        #
        # Method wsm.list (wsm list; aliases: ls). Grant: read. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every organisation's, wherever you are (ANFS_SCOPE=directory)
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
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param spec [String, Numeric] A space, a prefix (lgat/), or a directory (., ../lgat) as ls takes one
        #   (the argument [spec])
        # @return [Array<ListResult>] a row each: the fields are ListResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def list(
          all: nil,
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
          sort: nil,
          columns: nil,
          spec: nil,
          &
        )
          params = {
            "all" => all,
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
            "sort" => sort,
            "columns" => columns,
            "spec" => spec
          }
          call("wsm.list", params, &)
        end

        # One space: its state, its space.yml, its skills and repositories
        #
        # One space by its id (as wsm ls names it, not a prefix): wsm ls's keys and
        # its files and links, then each skill and repository it declares (as skill ls
        # and repo ls list them, a repository by its name), its policy (coordinator:
        # and anfs:, each value's layer named: space.yml, WSM_ANFS or wsm's default;
        # --json merged: values, provenance, layers), its settings (wsm:, inherited
        # down the spaces, each value's layer named; --json settings), the policy wsm
        # install recorded beside that policy, and its space.yml as written. Its stores and its guard are not
        # wsm's (stores:, guard:);
        # parent, stamp and sections are wsm ls --json's
        #
        # Method wsm.show (wsm show). Grant: read. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (required; the argument space)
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
          call("wsm.show", params, &)
        end

        # Link spaces and clone their repositories
        #
        # Link spaces into ~/.local/share/anfs/spaces/<id> and clone their repositories,
        # dependencies first. SPEC is an id (org, org/path, or a path) or a
        # prefix ending in / (org/, org/path/); none is the space at .
        #
        # Method wsm.install (wsm install). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be done
        # @param force [Boolean] Move what is in the way aside ($WSM_STATE_HOME/backup) and link
        # @param yes [Boolean] Do not ask before installing a prefix
        # @param spec [String, Numeric, Array<String, Numeric>] (the argument [spec...])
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
          call("wsm.install", params, &)
        end

        # Unlink installed spaces; clones and your files stay
        #
        # Method wsm.remove (wsm remove; aliases: rm). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask before unlinking
        # @param space [String, Numeric, Array<String, Numeric>] (required; the argument space...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def remove(
          space:,
          yes: nil,
          &
        )
          params = {
            "yes" => yes,
            "space" => space
          }
          call("wsm.remove", params, &)
        end

        # Create a space in a source
        #
        # Create a space in a source: SOURCE/PATH anywhere, or a PATH below
        # where you are. With ANFS_SCOPE=directory a bare NAME is a child of the
        # space you are in (anfs/marketing in wsm path anfs), and show, path, cd,
        # install and remove take one the same way. Installed too when the space
        # around it is. --commit commits its space.yml in the source.
        #
        # Every tool that owns a section of space.yml (package.yml meta:
        # sections:) gives its part: with -i each asks its questions at the
        # terminal; without, each takes its defaults, from the machine's,
        # the organisation's and the ancestors' sections: maps. wsm merges them,
        # checks the result against the schema and writes the file once, silent
        # but for what comes next (-v says which tool wrote what). wsm sections
        # shows what would be asked; --answers gives the answers, by section
        #
        # Method wsm.new (wsm new). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param answers [String, Numeric] The answers, a JSON object by section: {"stores": {"store": "own"}}
        #   (JSON)
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (required; the argument space)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def new(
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
          call("wsm.new", params, &)
        end

        # What wsm new would ask for a space: each tool's section
        #
        # Each tool's section of a new space's space.yml: KEY TOOL FROM DEFAULT
        # QUESTIONS, how many it asks (--json: them, for a form) and the default
        # in force, with the layer it comes from (machine.yml, the organisation,
        # an ancestor's sections:) or the tool's own. Nothing is written
        #
        # Method wsm.sections (wsm sections). Grant: read. Package: anfs/wsm.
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
        # @param space_arg [String, Numeric] (required; the argument space)
        # @return [Array<SectionsResult>] a row each: the fields are SectionsResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def sections(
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
            "space_arg" => space_arg
          }
          call("wsm.sections", params, &)
        end

        # Move files from the spaces tree into the source and link them back
        #
        # Method wsm.add (wsm add). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param file [String, Numeric, Array<String, Numeric>] (required; the argument file...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def add(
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
            "file" => file
          }
          call("wsm.add", params, &)
        end

        # Change to an installed space (requires the wsm shell function)
        #
        # Method wsm.cd (wsm cd). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param source [Boolean] Its directory in the source
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param query [String, Numeric] (the argument [query])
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
          call("wsm.cd", params, &)
        end

        # Complete a space, as its on_enter says, then run CMD in it
        #
        # What entering a space does (wsm cd runs it, as an agent session's start
        # does): what wsm ls calls incomplete or stale is completed by wsm install's
        # own steps, as the space's wsm.on_enter says: auto, all of it; ask, the links,
        # and at a terminal it asks before a clone or the coordinator's setup; off,
        # nothing. Then CMD, when given, runs in the space's directory with ANFS_SPACE
        # set to its id; the exit status is CMD's, and what the completion said goes
        # to stderr. No SPACE: the installed space containing . (wsm help entering)
        #
        # Method wsm.run (wsm run). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what the completion would do (no CMD)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (the argument [space])
        # @param cmd [String, Numeric, Array<String, Numeric>] (the argument [-- cmd...]; on the wire: __ cmd)
        # @param passthrough [Array<String>] Words the command passes on, appended as given
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def run(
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
            "__ cmd" => cmd,
            "passthrough" => passthrough
          }
          call("wsm.run", params, &)
        end

        # Print that path; no QUERY means the installed space containing .
        #
        # Method wsm.path (wsm path). Grant: read. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param source [Boolean] Its directory in the source
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param query [String, Numeric] (the argument [query])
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
          call("wsm.path", params, &)
        end

        # Print a space's id
        #
        # Print a space's id (id: in its space.yml, never changed; the event log is
        # filed by it). No SPEC: the space around .; a prefix: SPACE STATUS ID rows
        # (STATUS ok, no id, invalid id, duplicate id; with --new kept, new, not written)
        #
        # Method wsm.id (wsm id). Grant: read, write with new. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param new [Boolean] Write an id into each space SPEC names that has none (never changes one); an
        #   installed one's coordinator policy is recorded too
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param spec [String, Numeric] (the argument [spec])
        # @return [Array<IdResult>] a row each: the fields are IdResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def id(
          new: nil,
          commit: nil,
          no_commit: nil,
          yes: nil,
          space: nil,
          status: nil,
          id: nil,
          sort: nil,
          columns: nil,
          spec: nil,
          &
        )
          params = {
            "new" => new,
            "commit" => commit,
            "no_commit" => no_commit,
            "yes" => yes,
            "space" => space,
            "status" => status,
            "id" => id,
            "sort" => sort,
            "columns" => columns,
            "spec" => spec
          }
          call("wsm.id", params, &)
        end

        # Rewrite space.yml from the old shape to the new
        #
        # Rewrite each space.yml SPEC names (none: the space at ., a prefix: every
        # space under it) in its source, from the old shape to the new (anfs-pvkbg:
        # the top-level keys are the space's resources): a repository's role: docs or
        # register becomes stores: {docs:, register:} by its name (role: reference is
        # dropped and said); policy: becomes notices: and approvals: at the top (its
        # guard is dropped and said: the guard is agm's, agm help hooks); the sources
        # stores.also, guard.also (and policy's governs) and links: name become
        # repositories entries with source: (linked into the space; the rest is
        # dropped and said), and those keys go; dispatch: becomes rules: (as: is
        # wake:); a file of two YAML documents (an id: above a ---) one. Comments are kept where yq
        # keeps them; --commit commits them in their sources. A space already in the
        # new shape is left as it is
        #
        # Method wsm.migrate (wsm migrate). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print each file's diff, write nothing
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param spec [String, Numeric] (the argument [spec])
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
          call("wsm.migrate", params, &)
        end

        # Check space.yml against its schema
        #
        # Check each space.yml SPEC names (none: the space at .) against its schema
        # (~/.local/share/wsm/space.schema.yml): a row per finding, naming the field,
        # with the schema's description; ok when there is none. Errors are what wsm
        # refuses or the schema does not allow; warnings, what is kept and read as none
        # or not read at all. anfsd's keys are anfsd's (agm rules). Two checks
        # down the tree (anfs-r43pk): the guard's except names only the space's own
        # repositories (another space's is an error: its own space.yml states it, wsm
        # migrate moves it), and a policy (lib/anfs/policies: the guard's level,
        # approvals) a subspace tightens only: a looser value than a space above
        # states is a warning (not applied: the stricter stands, wsm policy ls), an
        # error where its reader takes each space's own yet. Exit 1 on an error
        #
        # Method wsm.validate (wsm validate). Grant: read. Package: anfs/wsm.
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
        # @param spec [String, Numeric] (the argument [spec])
        # @return [Array<ValidateResult>] a row each: the fields are ValidateResult's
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
            "spec" => spec
          }
          call("wsm.validate", params, &)
        end

        # Wait for the events that wake ROLE's holder
        #
        # Wait for the events that wake ROLE's holder in the space at ., then print
        # them and exit 0. Resumes after the last event the role's holder was given (the
        # lease's cursor: byte positions in the log, not event ids; from now at the very
        # first claim), so nothing that happened between two holders is missed. Renews
        # the lease every third of its TTL (30s) while it waits; a failed renewal is
        # retried after 30s, 60s, 120s, then every 5m. After the first event it waits
        # WINDOW for more and prints them together (at most 50 lines, then a count and
        # the command that lists the rest). Events by the holder itself never wake it.
        # Exit: 0 events printed; 1 the claim is no longer the holder's, another
        # holder took over, or the holder process ended (nothing printed); 2 the
        # --hook form's events; 3 --max passed
        #
        # Method wsm.wait (wsm wait). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param claim [String, Numeric] The claim id lease claim printed (ID)
        # @param type [String, Numeric, Array<String, Numeric>] Wake on these types (repeatable; default: the
        #   space.yml's coordinator: wake for the coordinator role, else report.created, the ending run.*
        #   states, run.auth-required, run.rejected, run.resolved, approval.requested,
        #   approval.done|failed|expired|refused) (GLOB; repeatable)
        # @param window [String, Numeric] Gather the batch for this long after the first event (default:
        #   coordinator: window, else 5s) (DURATION)
        # @param max [String, Numeric] Give up after this long: exit 3 with nothing printed (default: none)
        #   (DURATION)
        # @param hook [Boolean] A harness hook's rewake form: the batch on stderr and exit 2; nothing on
        #   stdout
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param role [String, Numeric] (required; the argument role)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def wait(
          role:,
          claim: nil,
          type: nil,
          window: nil,
          max: nil,
          hook: nil,
          yes: nil,
          &
        )
          params = {
            "claim" => claim,
            "type" => type && Array(type),
            "window" => window,
            "max" => max,
            "hook" => hook,
            "yes" => yes,
            "role" => role
          }
          call("wsm.wait", params, &)
        end

        # Move a space to another source, with its history
        #
        # Move a space to another source, with its history (commits in both; nothing is
        # pushed): replayed when it replays exactly, else copied in one commit naming the origin
        #
        # Method wsm.move (wsm move). Grant: write. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param force [Boolean] Despite other uncommitted changes, dependents it breaks, stacks naming it
        # @param dry_run [Boolean] Print the checks, the commits to replay and the steps; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param spec [String, Numeric] (required; the argument spec)
        # @param source [String, Numeric] (required; the argument source)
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
          call("wsm.move", params, &)
        end

        # This tool's section of a new space's space.yml (mcp)
        #
        # The space-sections contract (lib/anfs/sections.sh): wsm new calls it
        # for its section; the ui's wizard calls it over RPC. --questions prints
        # what it asks and the section its defaults make; otherwise it prints the
        # section from --answers, or asked at the terminal with -i. It writes
        # nothing.
        #
        # Method wsm.section (wsm section). Grant: read. Package: anfs/wsm.
        # Experimental: it may change or go in any release.
        #
        # @param space [String, Numeric] The new space's id (ID)
        # @param defaults [String, Numeric] The default in force, the cascade's (null: the tool's own) (JSON)
        # @param answers [String, Numeric] The answers, by question id (a JSON object) (JSON)
        # @param questions [Boolean] Print the questions and the defaults' section
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param key [String, Numeric] (required; the argument key)
        # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def section(
          key:,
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
            "yes" => yes,
            "key" => key
          }
          call("wsm.section", params, &)
        end

        # wsm repo: 6 methods
        class Repo < ::Anfs::SDK::Tool
          # The result of wsm.repo.list: a row with the fields ahead (String, nil), dir (String, nil), name
          # (String, nil), path (String, nil), repository (String, nil), role (String, nil), source (String,
          # nil), source_dir (String, nil), space (String, nil), status (String, nil), url (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            dir: nil,
            name: nil,
            path: nil,
            repository: nil,
            role: nil,
            source: nil,
            source_dir: nil,
            space: nil,
            status: nil,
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

          # The result of wsm.repo.id: a row with the fields dir (String, nil), id (String, nil), repository
          # (String, nil), status (String, nil).
          IdResult = ::Anfs::SDK::Result.define(
            dir: nil,
            id: nil,
            repository: nil,
            status: nil
          )

          # Each repository under SPEC, and its git state
          #
          # Its URL is --json only (or --columns=repository,url).
          #
          # Method wsm.repo.list (wsm repo list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every organisation's, wherever you are (ANFS_SCOPE=directory)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param ahead [String, Array<String>] Only the rows whose ahead matches: globs (--ahead=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param source_dir [String, Array<String>] Only the rows whose source_dir matches: globs
          #   (--source_dir=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            repository: nil,
            status: nil,
            url: nil,
            ahead: nil,
            space: nil,
            path: nil,
            dir: nil,
            role: nil,
            name: nil,
            source: nil,
            source_dir: nil,
            sort: nil,
            columns: nil,
            spec: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "repository" => repository,
              "status" => status,
              "url" => url,
              "ahead" => ahead,
              "space" => space,
              "path" => path,
              "dir" => dir,
              "role" => role,
              "name" => name,
              "source" => source,
              "source_dir" => source_dir,
              "sort" => sort,
              "columns" => columns,
              "spec" => spec
            }
            call("wsm.repo.list", params, &)
          end

          # Clone the repositories installed spaces declare
          #
          # Clone what the installed spaces under SPEC declare and is missing, or
          # the one REPOSITORY (as repo list names it); nothing is pulled. A source:
          # entry's source is cloned where anfs keeps it, and linked
          #
          # Method wsm.repo.install (wsm repo install). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec_or_repository [String, Numeric] (the argument [spec-or-repository])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            dry_run: nil,
            yes: nil,
            spec_or_repository: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "spec_or_repository" => spec_or_repository
            }
            call("wsm.repo.install", params, &)
          end

          # Switch the clones under SPEC from https to ssh
          #
          # Switch the clones under SPEC from GitHub https to ssh (their origin);
          # space.yml is the source's and is not edited
          #
          # Method wsm.repo.ssh (wsm repo ssh). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ssh(
            yes: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "spec" => spec
            }
            call("wsm.repo.ssh", params, &)
          end

          # Push the current branch of each clone to its upstream
          #
          # Push the current branch of each clone to its upstream (plain git
          # push: never forced, no --set-upstream); one with uncommitted changes
          # still pushes its commits. Name repositories (as repo list does), or specs
          # (an id: that space's; a prefix like cnfs/: every space under it), or --all.
          # A push the pre-push hook refused with "bumped: push again" (it
          # committed the version bumps) is pushed once more, once
          #
          # Method wsm.repo.push (wsm repo push). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every repository ahead of its upstream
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
          # @param spec_or_repository [String, Numeric, Array<String, Numeric>] (the argument
          #   [spec-or-repository...])
          # @return [Array<PushResult>] a row each: the fields are PushResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def push(
            all: nil,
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
            spec_or_repository: nil,
            &
          )
            params = {
              "all" => all,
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
              "spec_or_repository" => spec_or_repository
            }
            call("wsm.repo.push", params, &)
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
          # Method wsm.repo.move (wsm repo move). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say every step, change nothing
          # @param verbose [Boolean] Say each step as it is done
          # @param interactive [Boolean] Ask before moving (as mv -i)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Numeric] (required; the argument repository)
          # @param space [String, Numeric] (required; the argument space)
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
            call("wsm.repo.move", params, &)
          end

          # A repository's id: .anfs/id on its default branch
          #
          # Each repository under SPEC, or the one REPOSITORY (as repo list names it),
          # and its id: the file .anfs/id on its default branch, one line of 10 of
          # a-z0-9, never changed (a docs store's index is named by it). STATUS ok, no
          # id, uncommitted (in the working tree, not on the default branch yet),
          # invalid id, duplicate id, not cloned
          #
          # Method wsm.repo.id (wsm repo id). Grant: read, write with new. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param new [Boolean] Write an id into each clone named that has none (never changes one), to commit
          #   there
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param spec_or_repository [String, Numeric] (the argument [spec-or-repository])
          # @return [Array<IdResult>] a row each: the fields are IdResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def id(
            new: nil,
            yes: nil,
            repository: nil,
            status: nil,
            id: nil,
            dir: nil,
            sort: nil,
            columns: nil,
            spec_or_repository: nil,
            &
          )
            params = {
              "new" => new,
              "yes" => yes,
              "repository" => repository,
              "status" => status,
              "id" => id,
              "dir" => dir,
              "sort" => sort,
              "columns" => columns,
              "spec_or_repository" => spec_or_repository
            }
            call("wsm.repo.id", params, &)
          end
        end

        # wsm role: 2 methods
        class Role < ::Anfs::SDK::Tool
          # The result of wsm.role.list: a row with the fields dir (String, nil), from (String, nil), parent
          # (String, nil), repository (String, nil), role (String, nil), space (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            dir: nil,
            from: nil,
            parent: nil,
            repository: nil,
            role: nil,
            space: nil
          )

          # The result of wsm.role.show: the object with the fields dir (String, nil), from (String, nil),
          # repository (String, nil), role (String, nil), space (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            dir: nil,
            from: nil,
            repository: nil,
            role: nil,
            space: nil
          )

          # Each space's docs and register, as the tree resolves them
          #
          # Each space under SPEC (none: every space the sources define), and the
          # repository each role resolves to for it: FROM own (it declares it), the
          # ancestor it came from, or default (register: the top's docs). --json adds
          # dir (its clone here) and parent (the space's parent; null at the top), by
          # which a reader walks the tree up
          #
          # Method wsm.role.list (wsm role list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param repository [String, Array<String>] Only the rows whose repository matches: globs
          #   (--repository=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param parent [String, Array<String>] Only the rows whose parent matches: globs (--parent=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            role: nil,
            repository: nil,
            from: nil,
            dir: nil,
            parent: nil,
            sort: nil,
            columns: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "role" => role,
              "repository" => repository,
              "from" => from,
              "dir" => dir,
              "parent" => parent,
              "sort" => sort,
              "columns" => columns,
              "spec" => spec
            }
            call("wsm.role.list", params, &)
          end

          # The repository a role resolves to for a space
          #
          # The repository <role> resolves to for SPACE (none: the space around .),
          # where it came from (own, the ancestor's id, default) and its clone here
          # (--json: space, role, repository, from, dir). 1 when nothing does
          #
          # Method wsm.role.show (wsm role show). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param role [String, Numeric] (required; the argument role)
          # @param space [String, Numeric] (the argument [space])
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            role:,
            yes: nil,
            space: nil,
            &
          )
            params = {
              "yes" => yes,
              "role" => role,
              "space" => space
            }
            call("wsm.role.show", params, &)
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
          # Each skill a space has, its own and those of the spaces above it while it
          # inherits them (wsm.inherit_skills, a setting: true unless a space says
          # false), and its state there; --json from names the space that states it
          #
          # Method wsm.skill.list (wsm skill list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every organisation's, wherever you are (ANFS_SCOPE=directory)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param skill [String, Array<String>] Only the rows whose skill matches: globs (--skill=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param repo [String, Array<String>] Only the rows whose repo matches: globs (--repo=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            skill: nil,
            status: nil,
            repo: nil,
            space: nil,
            name: nil,
            from: nil,
            sort: nil,
            columns: nil,
            spec: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "skill" => skill,
              "status" => status,
              "repo" => repo,
              "space" => space,
              "name" => name,
              "from" => from,
              "sort" => sort,
              "columns" => columns,
              "spec" => spec
            }
            call("wsm.skill.list", params, &)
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
          # @param skill [String, Numeric] (required; the argument skill)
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
            call("wsm.skill.show", params, &)
          end

          # Install the skills of the installed spaces
          #
          # Install the skills of the installed spaces under SPEC into their
          # directories, for every detected agent (wsm install does this too)
          #
          # Method wsm.skill.install (wsm skill install). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            dry_run: nil,
            yes: nil,
            spec: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "spec" => spec
            }
            call("wsm.skill.install", params, &)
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
          # @param spec [String, Numeric, Array<String, Numeric>] (required; the argument spec...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            spec:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "spec" => spec
            }
            call("wsm.skill.remove", params, &)
          end
        end

        # wsm mcp: 2 methods
        class Mcp < ::Anfs::SDK::Tool
          # The result of wsm.mcp.list: a row with the fields dir (String, nil), entry (Hash, nil), kind
          # (String, nil), name (String, nil), server (String, nil), space (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            dir: nil,
            entry: nil,
            kind: nil,
            name: nil,
            server: nil,
            space: nil
          )

          # Each MCP server an installed space declares (mcp:)
          #
          # Each MCP server an installed space declares in its space.yml's mcp: SERVER
          # SPACE KIND (stdio: a command; http: a url, its headers from a command). wsm
          # hands them to each harness's adapter at wsm install and wsm mcp sync; what
          # each harness has is agm check's
          #
          # Method wsm.mcp.list (wsm mcp list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every organisation's, wherever you are (ANFS_SCOPE=directory)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param server [String, Array<String>] Only the rows whose server matches: globs (--server=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param entry [String, Array<String>] Only the rows whose entry matches: globs (--entry=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            server: nil,
            space: nil,
            kind: nil,
            name: nil,
            dir: nil,
            entry: nil,
            sort: nil,
            columns: nil,
            spec: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "server" => server,
              "space" => space,
              "kind" => kind,
              "name" => name,
              "dir" => dir,
              "entry" => entry,
              "sort" => sort,
              "columns" => columns,
              "spec" => spec
            }
            call("wsm.mcp.list", params, &)
          end

          # Hand the spaces' MCP servers to every harness's adapter
          #
          # Hand each installed space's MCP servers (mcp:) to every harness adapter
          # (~/.local/lib/wsm.d/<package>/mcp), which writes them where its harness reads
          # a project's (wsm install does this too)
          #
          # Method wsm.mcp.sync (wsm mcp sync). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be done
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def sync(
            dry_run: nil,
            yes: nil,
            spec: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "spec" => spec
            }
            call("wsm.mcp.sync", params, &)
          end
        end

        # wsm event: 1 method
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
          # --type report.closed --subject <report id>). The list flags filter
          # them: --type (short, report.*, or full, io.anfs.report.*), --domain
          # (the type without its verb: package, report), --severity (debug,
          # info, warn, error; warn+ is warn and above), --subject, --space,
          # --source, --by (the actor and its role), --actor, --host; --json is
          # the lines as stored. An event with no severity has its verb's:
          # failed, refused and denied are error, the rest info
          #
          # Method wsm.event.list (wsm event list; aliases: ls). Grant: read. Package: anfs/wsm.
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
            call("wsm.event.list", params, &)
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
          # Each policy of each space under SPEC (none: every space the sources define),
          # merged down the spaces from the root space: FIELD its path in space.yml, VALUE
          # the one in force (none: no space states it, its reader's default), FROM the
          # space that states it, DECLARED the space's own (one that differs from VALUE is
          # looser, not applied: the stricter stands), BY the tool that reads it (agm: the guard's level, with
          # its machine's defaults and
          # overrides on top, agm guard show; anfsd: approvals:, from here)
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
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
              "spec" => spec
            }
            call("wsm.policy.list", params, &)
          end
        end

        # wsm lease: 5 methods
        class Lease < ::Anfs::SDK::Tool
          # The result of wsm.lease.list: a row with the fields claim (String, nil), claimed (String, nil),
          # holder (String, nil), id (String, nil), kind (String, nil), listener (String, nil), pid (String,
          # nil), renewed (String, nil), renewed_ago (String, nil), role (String, nil), session (String, nil),
          # since (String, nil), space (String, nil), status (String, nil), ttl (String, nil), work_ttl (String,
          # nil).
          ListResult = ::Anfs::SDK::Result.define(
            claim: nil,
            claimed: nil,
            holder: nil,
            id: nil,
            kind: nil,
            listener: nil,
            pid: nil,
            renewed: nil,
            renewed_ago: nil,
            role: nil,
            session: nil,
            since: nil,
            space: nil,
            status: nil,
            ttl: nil,
            work_ttl: nil
          )

          # Every lease of the spaces under SPEC
          #
          # Every lease of the spaces under SPEC (none: every space): SPACE ROLE
          # HOLDER STATUS SINCE RENEWED. STATUS is listening, working, expired, dead or free
          #
          # Method wsm.lease.list (wsm lease list; aliases: ls). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param holder [String, Array<String>] Only the rows whose holder matches: globs (--holder=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param since [String, Array<String>] Only the rows whose since matches: globs (--since=GLOBS)
          # @param renewed_ago [String, Array<String>] Only the rows whose renewed_ago matches: globs
          #   (--renewed_ago=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param session [String, Array<String>] Only the rows whose session matches: globs (--session=GLOBS)
          # @param pid [String, Array<String>] Only the rows whose pid matches: globs (--pid=GLOBS)
          # @param claim [String, Array<String>] Only the rows whose claim matches: globs (--claim=GLOBS)
          # @param claimed [String, Array<String>] Only the rows whose claimed matches: globs (--claimed=GLOBS)
          # @param renewed [String, Array<String>] Only the rows whose renewed matches: globs (--renewed=GLOBS)
          # @param ttl [String, Array<String>] Only the rows whose ttl matches: globs (--ttl=GLOBS)
          # @param work_ttl [String, Array<String>] Only the rows whose work_ttl matches: globs
          #   (--work_ttl=GLOBS)
          # @param listener [String, Array<String>] Only the rows whose listener matches: globs
          #   (--listener=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            role: nil,
            holder: nil,
            status: nil,
            since: nil,
            renewed_ago: nil,
            id: nil,
            kind: nil,
            session: nil,
            pid: nil,
            claim: nil,
            claimed: nil,
            renewed: nil,
            ttl: nil,
            work_ttl: nil,
            listener: nil,
            sort: nil,
            columns: nil,
            spec: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "role" => role,
              "holder" => holder,
              "status" => status,
              "since" => since,
              "renewed_ago" => renewed_ago,
              "id" => id,
              "kind" => kind,
              "session" => session,
              "pid" => pid,
              "claim" => claim,
              "claimed" => claimed,
              "renewed" => renewed,
              "ttl" => ttl,
              "work_ttl" => work_ttl,
              "listener" => listener,
              "sort" => sort,
              "columns" => columns,
              "spec" => spec
            }
            call("wsm.lease.list", params, &)
          end

          # Print the role's holder in the space at .
          #
          # Print the role's holder in the space at . (its actor, session, pid
          # and status); exit 0 when the lease is live, 1 when it is free, expired or dead
          #
          # Method wsm.lease.holder (wsm lease holder). Grant: read. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space SPEC names instead of the one at . (SPEC)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param role [String, Numeric] (required; the argument role)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def holder(
            role:,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "yes" => yes,
              "role" => role
            }
            call("wsm.lease.holder", params, &)
          end

          # Take the role in the space at .
          #
          # Take the role in the space at . when it is free, released, expired or
          # held by a dead process; print the claim id. A live lease held by another is
          # not taken (exit 75, its holder on stderr). Claiming again as the same holder
          # renews it
          #
          # Method wsm.lease.claim (wsm lease claim). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param session [String, Numeric] The holder's session (default: pid:<pid>) (ID)
          # @param pid [String, Numeric] The process whose life is the lease's (default: the caller's, wsm's
          #   parent) (PID)
          # @param kind [String, Numeric] What holds it: a word its adapter gives, as shell (default: shell)
          #   (KIND)
          # @param ttl [String, Numeric] How long a listening lease lives unrenewed (default 90s) (DURATION)
          # @param work_ttl [String, Numeric] How long a working one does (default 2h) (DURATION)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param role [String, Numeric] (required; the argument role)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def claim(
            role:,
            session: nil,
            pid: nil,
            kind: nil,
            ttl: nil,
            work_ttl: nil,
            yes: nil,
            &
          )
            params = {
              "session" => session,
              "pid" => pid,
              "kind" => kind,
              "ttl" => ttl,
              "work_ttl" => work_ttl,
              "yes" => yes,
              "role" => role
            }
            call("wsm.lease.claim", params, &)
          end

          # Mark the lease alive now
          #
          # Mark the lease alive now; exit 1 when the claim is no longer the
          # holder's
          #
          # Method wsm.lease.renew (wsm lease renew). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param claim [String, Numeric] The claim id claim printed (ID)
          # @param working [Boolean] Busy, no listener: the longer TTL
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param role [String, Numeric] (required; the argument role)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def renew(
            role:,
            claim: nil,
            working: nil,
            yes: nil,
            &
          )
            params = {
              "claim" => claim,
              "working" => working,
              "yes" => yes,
              "role" => role
            }
            call("wsm.lease.renew", params, &)
          end

          # Give the role up
          #
          # Give the role up; the cursor stays for the next holder. Exit 0 also
          # when the claim had already lost the lease
          #
          # Method wsm.lease.release (wsm lease release). Grant: write. Package: anfs/wsm.
          # Experimental: it may change or go in any release.
          #
          # @param claim [String, Numeric] The claim id claim printed (ID)
          # @param reason [String, Numeric] explicit (default), session-end or clear (REASON)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param role [String, Numeric] (required; the argument role)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def release(
            role:,
            claim: nil,
            reason: nil,
            yes: nil,
            &
          )
            params = {
              "claim" => claim,
              "reason" => reason,
              "yes" => yes,
              "role" => role
            }
            call("wsm.lease.release", params, &)
          end
        end

        # wsm config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of wsm.config.list: a row with the fields file (String, nil), from (String, nil), name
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
            call("wsm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method wsm.config.get (wsm config get). Grant: read. Package: anfs/wsm.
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
            call("wsm.config.get", params, &)
          end

          # Set settings in wsm.local.env (NAME=VALUE)
          #
          # Method wsm.config.set (wsm config set). Grant: write. Package: anfs/wsm.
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
            call("wsm.config.set", params, &)
          end

          # Take settings out of wsm.local.env
          #
          # Method wsm.config.unset (wsm config unset). Grant: write. Package: anfs/wsm.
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
            call("wsm.config.unset", params, &)
          end
        end

        # wsm home: 1 method
        class Home < ::Anfs::SDK::Tool
          # The result of wsm.home.show: the object with the fields spaces (String, nil), work (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            spaces: nil,
            work: nil
          )

          # Where the spaces and the jobs are
          #
          # spaces is where wsm installs the spaces, work where agm makes its jobs:
          # $XDG_DATA_HOME/anfs/spaces and $XDG_DATA_HOME/anfs/work (~/.local/share/anfs/),
          # a standard. Wanted elsewhere, that path is your own link
          #
          # Method wsm.home.show (wsm home show). Grant: read. Package: anfs/wsm.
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
            call("wsm.home.show", params, &)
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
            call("wsm.git.diff", params, &)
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
            call("wsm.git.status", params, &)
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
            call("wsm.git.check", params, &)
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
              call("wsm.git.history.list", params, &)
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
              call("wsm.git.history.show", params, &)
            end
          end
        end
      end
    end
  end
end
