# frozen_string_literal: true

module Anfs
  # The core tools' kinds every ui on the toolkit may show (anfs-k61py): Sources (anfs source
  # list), Stacks (stm list), Packages (ppm list). Core is every app's floor, so these are the
  # toolkit's; an app registers the ones it shows (CoreKinds.register("sources", "packages")),
  # and its own and its plugins' beside them.
  module CoreKinds
    # A clone's state (core AGENTS.md: `anfs_repo_status`), for Sources and Repositories: Push is
    # offered on either (anfs source push, wsm repo push; anfs-8o1zw).
    def self.clone_statuses(push)
      {
        good: { "clean" => "Nothing uncommitted and nothing unpushed (as of the last fetch: nothing is fetched)." },
        warn: {
          "dirty" => "Uncommitted or untracked changes in the clone: commit them there.",
          "unpushed" => "Commits its upstream does not have yet: #{push}",
          "no upstream" => "Its branch tracks no upstream, or HEAD is detached: set one in a terminal " \
                           "(git push -u origin <branch>).",
          "dirty, unpushed" => "Uncommitted changes and unpushed commits: a push sends the commits; the changes stay.",
          "dirty, no upstream" => "Uncommitted changes, and a branch that tracks no upstream."
        }
      }
    end

    # Commits not on its upstream (dirty or not): its push. A branch with no upstream is not
    # unpushed, so it is never offered: its status says to set one in a terminal.
    def self.unpushed?(row) = row.status.to_s.split(", ").include?("unpushed")

    ALL = [
      Kind.new(key: "sources", label: "Sources", tool: "anfs", args: %w[source list], id: "source",
               subjects: { "push" => :source_arg },
               sourced: :self,
               # organization: the organisation it is a source of (its default source is <org>/anfs);
               # layer: the lowest list that declares it (default, org, machine: anfs source list)
               columns: { "Source" => "source", "Organization" => "organization", "Layer" => "layer",
                          "Priority" => "priority",
                          "Resolve" => "resolve", "Provides" => "provides", "URL" => "url" },
               # Commits not on its upstream: `anfs source push` (a plain git push; uncommitted changes stay).
               action: ->(row) { ["push", row.source] if unpushed?(row) },
               statuses: clone_statuses("Push sends them (git push, never forced).").merge(
                 bad: { "missing" => "In the source lists, not cloned or linked yet: anfs source pull <source>." },
                 mute: { "local" => "A local directory that is not a git clone: nothing to commit or push." }
               )),
      Kind.new(key: "stacks", label: "Stacks", tool: "stm", args: %w[stack list], id: "stack",
               unset: "not installed",
               columns: { "Stack" => "stack", "Version" => "version" },
               statuses: {
                 good: { "installed" => "Installed, and every resource it recorded is there." },
                 warn: { "partial" => "Installed, but a resource it recorded is gone: stm install <stack> again." },
                 mute: { "not installed" => "In a source, not installed: stm install <stack>." }
               }),
      # installed, outdated (the source's version is newer) or null.
      Kind.new(key: "packages", label: "Packages", tool: "ppm", args: %w[package list], id: "package",
               subjects: { "install" => :package_spec, "remove" => :installed },
               unset: "available",
               columns: { "Package" => "package", "Categories" => "categories", "Version" => "version" },
               grouped: true, tags: { "categories" => "category" }, tip: "description",
               action: ->(row) { [row.status ? "remove" : "install", row.package] },
               statuses: {
                 good: { "installed" => "Installed, at the source's version." },
                 warn: { "outdated" => "Installed, and its source has a newer version: ppm install <package> " \
                                       "in a terminal brings it up to date.",
                         "gone" => "Installed, and no source has the package any more: Remove takes it away." },
                 bad: { "failed" => "Its install hooks failed (its tracker's failed: says why): ppm install " \
                                    "<package> in a terminal runs them again." },
                 mute: { "available" => "In a source, not installed: Install installs it." }
               })
    ].to_h { [it.key, it] }.freeze

    # The named kinds (all of them when none is named) into Anfs::KINDS, the app's
    def self.register(*keys)
      (keys.empty? ? ALL.keys : keys).each { KINDS.register(ALL.fetch(it)) }
    end
  end

  # A Sources row's organisation (anfs source list's organization; its id's first segment when the
  # row has none): the namespace of every resource the source holds (anfs/kernel holds anfs/pcm)
  def self.org_of(row) = row.organization || row.source.split("/", 2).first
end
