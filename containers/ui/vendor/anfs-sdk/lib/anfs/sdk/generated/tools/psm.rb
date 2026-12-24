# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # skills: agent skills from your sources (linked, live) or npx
      #
      # The tool psm (anfs/psm). psm: 9 methods, the groups agent, git.
      class Psm < ::Anfs::SDK::Tool
        # The psm agent commands
        def agent
          @agent ||= Agent.new(@client)
        end

        # The psm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The result of psm.list: a row with the fields asked (Array<String>), by (String, nil), how (String,
        # nil), name (String, nil), path (String, nil), ref (String, nil), skill (String, nil), status
        # (String, nil).
        ListResult = ::Anfs::SDK::Result.define(
          asked: :array,
          by: nil,
          how: nil,
          name: nil,
          path: nil,
          ref: nil,
          skill: nil,
          status: nil
        )

        # The result of psm.show: the object with the fields asked (Array<String>), by (Array<String>), how
        # (String, nil), links (Array<Hash>), name (String, nil), path (String, nil), ref (String, nil), skill
        # (String, nil), skill_md (String, nil), status (String, nil).
        #
        # ShowResult::LinksItem: path (String, nil), state (String, nil).
        ShowResult = ::Anfs::SDK::Result.define(
          asked: :array,
          by: :array,
          how: nil,
          links: ::Anfs::SDK::Result.many(
            path: nil,
            state: nil
          ),
          name: nil,
          path: nil,
          ref: nil,
          skill: nil,
          skill_md: nil,
          status: nil
        )

        # Install skills at the user scope, and record who asked
        #
        # Install each address at the user scope and record it. A source's
        # skill (<source>/<name>, or a bare name: the highest-priority source's)
        # is linked: ~/.agents/skills/<name> and each harness's skills folder.
        # Anything else (owner/repo, owner/repo:<skill>, a URL) is the skills CLI's.
        # <source>/ is every skill of a source (asks). Installing again puts a
        # link back that npx replaced.
        #
        # Method psm.install (psm install; aliases: add). Grant: write. Package: anfs/psm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask before installing a whole source/
        # @param by [String, Numeric] Who asks, a label recorded in by: (default manual) (CLAIM)
        # @param address [String, Numeric, Array<String, Numeric>] (required; the argument address...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def install(
          address:,
          yes: nil,
          by: nil,
          &
        )
          params = {
            "yes" => yes,
            "by" => by,
            "address" => address
          }
          call("psm.install", params, &)
        end

        # Each recorded skill: ok, partial, missing, replaced, moved, waiting
        #
        # Method psm.list (psm list; aliases: ls, status). Grant: read. Package: anfs/psm.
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
          skill: nil,
          status: nil,
          how: nil,
          by: nil,
          name: nil,
          path: nil,
          asked: nil,
          ref: nil,
          sort: nil,
          columns: nil,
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
            "sort" => sort,
            "columns" => columns,
            "pattern" => pattern
          }
          call("psm.list", params, &)
        end

        # One recorded skill: its record, where it is linked, its SKILL.md
        #
        # The skill as psm ls lists it, each place it is linked (~/.agents/skills
        # and every installed harness's folder) with the link's state, and its
        # SKILL.md as written. A skill is its address, an address it was asked
        # for by, or its name.
        #
        # Method psm.show (psm show). Grant: read. Package: anfs/psm.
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
          call("psm.show", params, &)
        end

        # Let go of skills; removed once nobody asks for them
        #
        # Method psm.remove (psm remove; aliases: rm). Grant: write. Package: anfs/psm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask before removing
        # @param by [String, Numeric] Who lets go: the label install recorded (default manual) (CLAIM)
        # @param skill [String, Numeric, Array<String, Numeric>] (required; the argument skill...)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def remove(
          skill:,
          yes: nil,
          by: nil,
          &
        )
          params = {
            "yes" => yes,
            "by" => by,
            "skill" => skill
          }
          call("psm.remove", params, &)
        end

        # Put every recorded skill in place for every harness
        #
        # Method psm.sync (psm sync). Grant: write. Package: anfs/psm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def sync(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("psm.sync", params, &)
        end

        # Update the npx skills, then sync
        #
        # Method psm.update (psm update). Grant: write. Package: anfs/psm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def update(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("psm.update", params, &)
        end

        # Remove npx skills nobody recorded, and links whose skill is gone
        #
        # Remove what nobody asks for any more: an npx skill the record does
        # not name (unrecorded), and a recorded link whose skill no source has
        # (dead): its entry, every claim on it, and its links in ~/.agents/skills
        # and each harness's folder. A skill moved to another source is not dead:
        # psm sync links it from there.
        #
        # Method psm.prune (psm prune). Grant: write. Package: anfs/psm.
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
          call("psm.prune", params, &)
        end

        # Change to the config directory (requires the psm shell function)
        #
        # Method psm.cd (psm cd). Grant: write. Package: anfs/psm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def cd(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("psm.cd", params, &)
        end

        # This tool's section of a new space's space.yml (skills)
        #
        # The space-sections contract (lib/anfs/sections.sh): wsm new calls it
        # for its section; the ui's wizard calls it over RPC. --questions prints
        # what it asks and the section its defaults make; otherwise it prints the
        # section from --answers, or asked at the terminal with -i. It writes
        # nothing.
        #
        # Method psm.section (psm section). Grant: read. Package: anfs/psm.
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
          call("psm.section", params, &)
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            agent: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "agent" => agent,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("psm.agent.list", params, &)
          end

          # Unlink every installed skill from these agents
          #
          # Unlink every installed skill from these agents,
          # leaving it in place for the others
          #
          # Method psm.agent.remove (psm agent remove; aliases: rm). Grant: write. Package: anfs/psm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before unlinking
          # @param agent [String, Numeric, Array<String, Numeric>] (required; the argument agent...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            agent:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "agent" => agent
            }
            call("psm.agent.remove", params, &)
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
            call("psm.git.diff", params, &)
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
            call("psm.git.status", params, &)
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
            call("psm.git.check", params, &)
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
              call("psm.git.history.list", params, &)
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
              call("psm.git.history.show", params, &)
            end
          end
        end
      end
    end
  end
end
