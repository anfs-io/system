# frozen_string_literal: true

module Anfs
  # Every kind is listed again this often (seconds) whatever happens: the slow reconcile behind
  # the bus's events (Poller), and all a kind with no events of its own gets besides the commands
  # run from here.
  RECONCILE = 300

  # One kind of asset: the list command that reports it, how often to ask, and how to read a
  # row (core AGENTS.md "Lists and --json"). Every list's first key is the resource, `source/name`
  # (`id`), and `status` is the second; `unset` names a null status (a string, or from the row). `columns` is header =>
  # JSON key, and doubles as the whitelist of what is ever rendered.
  #
  # A row's source is what comes before the / of its resource; a plain name (a machine run from
  # an image) has none, nor do the lists that are not of a source's resources (`sourced: false`).
  # A source's own row is its source (`sourced: :self`). A resource whose id is a path that may be
  # the source alone (wsm's root space `lgat`) has its first segment as the source (`sourced: :first`).
  #
  # A kind's page is Admin's (Kind#path: /admin/<key>); an organisation's rows of it are on its own
  # pages (/<org>/<key>).
  #
  # `action` says what can be done to a row, as [verb, subject] or nil: the one command that
  # moves it out of the state it is in. The subject is the qualified resource. `fix` is a second,
  # offered where the row's status is explained (a space's page): the command that puts right what
  # its status says, as [verb, subject, label] or nil (a partial space: Reinstall, wsm install). The
  # app runs either, and nothing else (App#offered?).
  #
  # `statuses` is every status the list can show (`unset` included), by tone, each with what it
  # means and what to do about it: the Status column's help, and the tones (Anfs.tone). The tool
  # computes the value; this is the one place the ui reads it, and a spec holds it to every value
  # core AGENTS.md's keys table lists for the command. `help` is the same for another column, by
  # its header: what each value it can show means (Spaces' Note).
  #
  # `grouped` shows the rows by source, one group each (Packages). `tags` names the columns of a
  # list shown as tags, with the filter word of each (`categories` => `category`: category:pde).
  # `tip` is the key whose text is the first cell's tooltip (a package's description).
  # The verb a row's DELETE runs (Kind#action_request)
  REMOVE = "remove"
  # Where what belongs to no organisation is (anfs-ky0g6): every kind's whole list, Events, System
  ADMIN = "/admin"

  # A plugin's path (/items/x, as it declares it) where it is answered (anfs-ky0g6): under an
  # organisation (/lgat/items/x) when org is one (its name, or an Organization), else under Admin
  # (/admin/items/x). A path already there, or not a path, is as it is.
  def self.place(org, path)
    path = path.to_s
    org = org.name if org.respond_to?(:name)
    base = org.to_s.empty? ? ADMIN : "/#{org}"
    return path if !path.start_with?("/") || path == base || path.start_with?("#{base}/", "#{base}?")

    "#{base}#{path}"
  end
  # A row's subject in a path (a package, source/name; a skill, owner/repo:skill), and one with
  # its verb after it: the app's :row and :row_verb matchers
  ROW_SUBJECT = %r{[a-z0-9][\w.:@+/-]*}
  ROW_VERB = /[a-z][a-z-]*/

  KIND_DEFAULTS = { unset: nil, sourced: true, action: nil, fix: nil, every: RECONCILE, help: {}, grouped: false,
                    tags: {}, tip: nil, subjects: {} }.freeze

  Kind = Data.define(:key, :label, :tool, :args, :every, :id, :columns, :unset, :sourced, :action, :fix, :statuses,
                     :help, :grouped, :tags, :tip, :subjects) do
    def initialize(**fields) = super(**KIND_DEFAULTS, **fields)

    def command = [tool, *args, "--json"].join(" ")

    # Its page, every row of it (Admin's, anfs-ky0g6: an organisation's are /<org>/<key>)
    def path = "#{ADMIN}/#{key}"

    # The command as core AGENTS.md's keys table names it.
    def list = [tool, *args].join(" ")

    # In the list's group, if any: `pmm image list` builds with `pmm image build`. Every command
    # takes -y (core AGENTS.md): the click was the answer.
    # The toolkit API's method that lists it (pmm image list: pmm.image.list)
    def list_method = [tool, *args].join(".")

    # A row's action as a job runs it: the typed method of its tool's group and the verb (ppm
    # install: client.ppm.install), the subject the param `subjects` names for the verb
    def action_call(verb, subject)
      param = subjects.fetch(verb) { raise ArgumentError, "#{key}: no subject param for #{verb}" }
      RPC.request do |anfs|
        group = args[...-1].reduce(anfs.public_send(tool)) { |on, word| on.public_send(word) }
        group.public_send(verb, param => subject)
      end
    end

    # A row's action as a request, the verb on the row (the Roda apps standard, anfs-1kqgu):
    # remove is DELETE /<kind>/<subject>, any other verb POST /<kind>/<subject>/<verb>. The app's
    # routes match this shape (its :row and :row_verb matchers). [method, path]
    def action_request(verb, subject)
      verb == REMOVE ? ["delete", "#{path}/#{subject}"] : ["post", "#{path}/#{subject}/#{verb}"]
    end

    # Whether [verb, subject] is what the row offers: its action, or its fix
    def offers?(row, verb, subject)
      [action, fix].compact.any? { it[row]&.first(2) == [verb, subject] }
    end

    # Where a command's page (/commands/<id>) links back to
    def back = [path, "Back to #{label.downcase}"]

    def status = ->(row) { row.status || (unset.respond_to?(:call) ? unset[row] : unset) }

    # status => what it means, healthiest first.
    def meanings = statuses.values.reduce({}, :merge)

    def source
      lambda do |row|
        value = row.public_send(id).to_s
        next value if sourced == :self
        next value.split("/", 2).first if sourced == :first && !value.empty?

        value.split("/", 2).first if sourced && value.include?("/")
      end
    end
  end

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

  # Up or down by resource, for a row whose status says which. Nothing for a resource shadowed
  # by another source: it is listed and nothing else.
  toggle = lambda do |id|
    lambda do |row|
      status = row.status.to_s
      [status.start_with?("running") ? "down" : "up", row.public_send(id)] unless status.include?("shadowed")
    end
  end

  # What of a space's Note wsm install puts right (the kinds' Spaces Note help)
  SPACE_FIXES = /\A(\d+ (missing|wrong|leftovers?)|coordinator outdated)\z/

  KINDS = [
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
    Kind.new(key: "stacks", label: "Stacks", tool: "anfs", args: %w[list], id: "stack",
             unset: "not installed",
             columns: { "Stack" => "stack", "Version" => "version" },
             statuses: {
               good: { "installed" => "Installed, and every resource it recorded is there." },
               warn: { "partial" => "Installed, but a resource it recorded is gone: anfs install <stack> again." },
               mute: { "not installed" => "In a source, not installed: anfs install <stack>." }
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
    Kind.new(key: "containers", label: "Containers", tool: "pcm", args: %w[list], id: "container",
             subjects: { "up" => :service, "down" => :service },
             unset: "not created",
             columns: { "Container" => "container", "Version" => "version", "Description" => "description" },
             action: toggle["container"],
             statuses: {
               good: { "running" => "Running: Down stops it." },
               warn: {
                 "shadowed" => "A source higher in your lists defines the same name: that one is the service, " \
                               "this resource is only listed.",
                 "running, shadowed" => "Running from this resource, but a higher source now defines the name: " \
                                        "pcm remove it in a terminal when it is not wanted.",
                 "stopped, shadowed" => "Stopped, from this resource, and a higher source now defines the name."
               },
               mute: {
                 "stopped" => "Its container is there and not running: Up starts it.",
                 "not created" => "No container (never started, or removed), or podman was not reachable: " \
                                  "Up creates and starts it."
               }
             }),
    Kind.new(key: "images", label: "Images", tool: "pmm", args: %w[image list], id: "image",
             subjects: { "build" => :image },
             columns: { "Image" => "image", "Arch" => "arch", "Backend" => "backend", "Built" => "built" },
             # A plain name's resource is gone: nothing to build it from.
             action: lambda { |row|
               ["build", row.image] if %w[unbuilt stale].include?(row.status) && row.image.include?("/")
             },
             statuses: {
               good: { "built" => "Built from this resource, and nothing it is built from has changed since." },
               warn: {
                 "stale" => "Built, but what it was built from changed since: its image.yml, answer file, steps " \
                            "or files/, its ISO, the image it builds on (rebuilt), or which source defines it. " \
                            "Build makes it again. A plain name has no resource left: pmm image prune.",
                 "shadowed" => "A source higher in your lists defines the same name: that one is built, not this."
               },
               mute: { "unbuilt" => "Not built, or its disk is gone: Build builds it." }
             }),
    Kind.new(key: "machines", label: "Machines", tool: "pmm", args: %w[list], id: "machine",
             subjects: { "up" => :machine, "down" => :machine },
             columns: { "Machine" => "machine", "Image" => "image", "Address" => "address" },
             action: toggle["machine"],
             statuses: {
               good: { "running" => "Running: Down stops it." },
               warn: {
                 "shadowed" => "A source higher in your lists defines the same name: that one is the machine.",
                 "orphan" => "A project's machine whose pmm.yml is gone, moved or no longer has it: pmm remove it " \
                             "in a terminal when it is not wanted.",
                 "running, orphan" => "Running, and its project's pmm.yml is gone, moved or no longer has it: " \
                                      "Down stops it.",
                 "renamed" => "A project's machine made under its pre-0.5 name: Up adopts it under the new one.",
                 "running, renamed" => "Running, made under its pre-0.5 name: its next Up adopts it under the new one."
               },
               mute: {
                 "stopped" => "Made, not running: Up starts it.",
                 "defined" => "Defined, never made: Up makes and starts it."
               }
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
  ].to_h { [it.key, it] }.freeze

  TONE_ORDER = %i[good warn bad mute].freeze

  # status => tone, from every kind's statuses and the jobs'. A word means one tone wherever it is
  # shown (a spec holds them to it); one no list declares is :mute.
  def self.tones
    @tones ||= [*KINDS.values.map(&:statuses), Jobs::STATUSES]
               .flat_map { |by_tone| by_tone.flat_map { |tone, statuses| statuses.keys.map { [it, tone] } } }
               .to_h.freeze
  end

  def self.tone(status) = tones.fetch(status, :mute)

  # A Sources row's organisation (anfs source list's organization; its id's first segment when the
  # row has none): the namespace of every resource the source holds (anfs/kernel holds anfs/pcm)
  def self.org_of(row) = row.organization || row.source.split("/", 2).first

  # [[status, count], ...] for a kind's rows, healthiest first.
  def self.tally(kind, rows)
    rows.map { kind.status[it].to_s }.tally.sort_by { |status, count| [TONE_ORDER.index(tone(status)), -count] }
  end
end
