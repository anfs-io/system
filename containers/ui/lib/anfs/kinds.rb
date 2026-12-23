# frozen_string_literal: true

module Anfs
  # anfs's ui's own kinds (the toolkit's Anfs::Kind, Anfs::KINDS): the core tools' lists it shows
  # whatever is installed (sources, stacks, packages) and anfs's (spaces, repositories, skills). A
  # common tool's kinds are its package's ui plugin's (pcm's containers, pmm's images and machines:
  # Anfs::Plugin#kind), registered when it loads, absent when it is not installed (anfs-k61py).

  # A clone's state (core AGENTS.md: `anfs_repo_status`), for Sources and Repositories: Push is
  # offered on either (anfs source push, wsm repo push; anfs-8o1zw).
  clone = lambda do |push|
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
  unpushed = ->(row) { row.status.to_s.split(", ").include?("unpushed") }

  # What of a space's Note wsm install puts right (the kinds' Spaces Note help)
  SPACE_FIXES = /\A(\d+ (missing|wrong|leftovers?)|coordinator outdated)\z/

  [
    Kind.new(key: "sources", label: "Sources", tool: "anfs", args: %w[source list], id: "source",
             subjects: { "push" => :source_arg },
             sourced: :self,
             # organization: the organisation it is a source of (its default source is <org>/anfs);
             # layer: the lowest list that declares it (default, org, machine: anfs source list)
             columns: { "Source" => "source", "Organization" => "organization", "Layer" => "layer",
                        "Priority" => "priority",
                        "Resolve" => "resolve", "Provides" => "provides", "URL" => "url" },
             # Commits not on its upstream: `anfs source push` (a plain git push; uncommitted changes stay).
             action: ->(row) { ["push", row.source] if unpushed[row] },
             statuses: clone["Push sends them (git push, never forced)."].merge(
               bad: { "missing" => "In the source lists, not cloned or linked yet: anfs source update <source>." },
               mute: { "local" => "A local directory that is not a git clone: nothing to commit or push." }
             )),
    Kind.new(key: "stacks", label: "Stacks", tool: "stm", args: %w[list], id: "stack",
             unset: "not installed",
             columns: { "Stack" => "stack", "Version" => "version" },
             statuses: {
               good: { "installed" => "Installed, and every resource it recorded is there." },
               warn: { "partial" => "Installed, but a resource it recorded is gone: stm install <stack> again." },
               mute: { "not installed" => "In a source, not installed: stm install <stack>." }
             }),
    # installed, outdated (the source's version is newer) or null.
    Kind.new(key: "packages", label: "Packages", tool: "ppm", args: %w[list], id: "package",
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
             }),
    # ok, partial (Note says what is missing, wrong, in the way or left over) or not in the source;
    # not installed (null from a wsm before 3corl). An id is a path: the root space is its organisation alone.
    # Coordinator is the ui's own (Coordinators): wsm lease list's holder of the role, and status.
    Kind.new(key: "spaces", label: "Spaces", tool: "wsm", args: %w[list], id: "space",
             subjects: { "install" => :spec, "remove" => :space },
             unset: "not installed", sourced: :first,
             columns: { "Space" => "space", "Directory" => "dir", "Coordinator" => "holder", "Note" => "note" },
             action: ->(row) { [row.dir ? "remove" : "install", row.space] },
             # wsm install puts right what Note says it can (SPACE_FIXES); in the way needs -f, by hand
             fix: lambda { |row|
               ["install", row.space, "Reinstall"] if row.dir && row.status == "partial" &&
                                                         row.note.to_s.split(", ").any? { SPACE_FIXES.match?(it) }
             },
             statuses: {
               good: { "ok" => "Installed, every link and file in place." },
               warn: {
                 "partial" => "Installed, but something is missing, wrong, in the way or left over (Note says " \
                              "what): wsm install <space> in a terminal puts it right.",
                 "not in the source" => "Installed, but its source no longer defines it: Remove takes it away."
               },
               bad: { "invalid" => "Its space.yml's links: or files: are refused (Note has the first error): fix " \
                                   "space.yml; wsm install <space> prints every error." },
               mute: { "not installed" => "In a source, not installed: Install puts it in place and clones its " \
                                          "repositories." }
             },
             help: { "Note" => {
               "N missing" => "Links or copies that should be there and are not: wsm install <space>.",
               "N wrong" => "Links there that point somewhere else: wsm install <space> (-f when they point " \
                            "outside the source).",
               "N in the way" => "Real files or directories where a link or a copy goes: wsm install -f <space> " \
                                 "moves them to wsm's backup directory.",
               "N leftover(s)" => "Links into the source that no file in it owns any more (a file it dropped or " \
                                  "renamed): wsm install <space> removes them.",
               "coordinator outdated" => "The coordinator policy recorded at install is not what space.yml says " \
                                         "now: wsm install <space>.",
               "no id" => "space.yml has no id: wsm id --new <space> gives it one.",
               "invalid id" => "Its id is not 10 characters of a-z and 0-9: fix it in space.yml.",
               "duplicate id (also <space>)" => "Another space has the same id, usually from a copied space.yml: " \
                                                "delete the copy's id: line, then wsm id --new <copy>.",
               "anything else" => "Why space.yml is invalid: its first error."
             } }),
    # missing: its space is installed and it is not cloned. A space not installed is the
    # Spaces panel's install, which clones its repositories too. unpushed: `wsm repo push`, a plain
    # git push of the current branch to its upstream (never forced; uncommitted changes stay).
    Kind.new(key: "repos", label: "Repositories", tool: "wsm", args: %w[repo list], id: "repository",
             subjects: { "install" => :spec_or_repository, "push" => :spec_or_repository },
             sourced: :first,
             columns: { "Repository" => "repository", "URL" => "url" },
             action: lambda { |row|
               next ["install", row.repository] if row.status == "missing"

               ["push", row.repository] if unpushed[row]
             },
             statuses: clone["Push sends them (git push, never forced)."].merge(
               bad: {
                 "missing" => "Its space is installed and it is not cloned: Install clones it.",
                 "not a repo" => "Something that is not a git clone is at its path: move it aside, then Install.",
                 "no path" => "No path: in space.yml, and none follows from its URL: add one.",
                 "invalid" => "Its path leaves the space, or is inside or holds a child space: fix its path:."
               },
               mute: { "not installed" => "Its space is not installed: install the space (Spaces)." }
             )),
    Kind.new(key: "skills", label: "Skills", tool: "psm", args: %w[list], id: "skill",
             subjects: { "install" => :address },
             columns: { "Skill" => "skill", "How" => "how", "By" => "by" },
             # psm install puts one recorded skill back: its link, or npx's add for every agent.
             action: ->(row) { ["install", row.skill] if %w[partial missing replaced].include?(row.status) },
             statuses: {
               good: { "ok" => "Installed: linked (a source's skill) or added by npx for every agent." },
               warn: {
                 "partial" => "Installed, but not for every agent or harness folder: Install puts it back.",
                 "moved" => "Its skill is in another source now, or its directory moved: psm sync in a terminal " \
                            "links it from there, its claims kept."
               },
               bad: {
                 "missing" => "Recorded, not installed: Install installs it.",
                 "replaced" => "Something else is where its link goes (npx skills add by hand): " \
                               "Install puts the link back.",
                 "missing src" => "Its skill is gone from the source: psm prune in a terminal."
               },
               mute: {
                 "waiting" => "No agent installed yet: installing one installs it.",
                 "unknown" => "npx is not there to say (ppm install node)."
               }
             })
  ].each { KINDS.register(it) }

  # A Sources row's organisation (anfs source list's organization; its id's first segment when the
  # row has none): the namespace of every resource the source holds (anfs/kernel holds anfs/pcm)
  def self.org_of(row) = row.organization || row.source.split("/", 2).first
end
