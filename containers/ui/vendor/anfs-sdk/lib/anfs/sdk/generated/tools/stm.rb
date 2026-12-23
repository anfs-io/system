# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0-dev.7) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # stacks: manifests of packages, skills, containers and machines, applied together
      #
      # The tool stm. stm: 5 methods.
      class Stm < ::Anfs::SDK::Tool
        # The result of stm.list: a row with the fields stack (String, nil), status (String, nil), version
        # (String, nil).
        ListResult = ::Anfs::SDK::Result.define(
          stack: nil,
          status: nil,
          version: nil
        )

        # The result of stm.show: a row with the fields actual (String, nil), declared (String, nil), from
        # (String, nil), kind (String, nil), resource (String, nil).
        ShowResult = ::Anfs::SDK::Result.define(
          actual: nil,
          declared: nil,
          from: nil,
          kind: nil,
          resource: nil
        )

        # Every stack in every source: STACK STATUS VERSION
        #
        # Every stack in every source: STACK STATUS VERSION (installed, partial, -)
        #
        # Method stm.list (stm list; aliases: ls). Grant: read.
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
          call("stm.list", params, &)
        end

        # A stack's resources, in install order, and their status
        #
        # A stack's resources through the stacks it depends on, in install
        # order: declared and actual status, and the stack that brought each in
        #
        # Method stm.show (stm show). Grant: read.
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
          call("stm.show", params, &)
        end

        # Install stacks, and the stacks they depend on
        #
        # Install stacks: the stacks they depend on, then packages, skills,
        # containers and machines, each kind by its tool, then the status:
        # entries. Recorded, for remove.
        #
        # Method stm.install (stm install). Grant: write.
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
          call("stm.install", params, &)
        end

        # Undo stacks: what their install added
        #
        # Undo stacks: what their install put here that was not here before
        # and no other installed stack holds, in reverse order
        #
        # Method stm.remove (stm remove; aliases: rm). Grant: write.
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
          call("stm.remove", params, &)
        end

        # Print a stack's directory
        #
        # Method stm.path (stm path). Grant: read.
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
          call("stm.path", params, &)
        end
      end
    end
  end
end
