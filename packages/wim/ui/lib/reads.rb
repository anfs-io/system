# frozen_string_literal: true

module WimUi
  # A page's independent reads at once (the ui's Anfs::Concurrent, anfs-z1jkv: the page waits for
  # the slowest, not their sum); one after another on a ui that has none (an older ui running this
  # plugin's newer lib/, which reloads without a restart)

  module_function

  # Reads (Anfs::Plugin#read_all), each a typed call: their results in order
  def read_all(plugin, *calls)
    return plugin.read_all(*calls) if plugin.respond_to?(:read_all)

    calls.map { |call| plugin.read(&call) }
  end

  # A name's item's id, as wim show resolves the name (an active item's, else the most recently
  # closed one's), in the store repo; nil when none, or the ref is its own id
  def named(plugin, repo, ref)
    result = plugin.read { it.wim.item.show(ref:, store: repo) }
    id = result.ok? && result.rows.respond_to?(:id) ? result.rows.id.to_s : ""
    id unless id.empty? || id == ref || !REF.match?(id)
  end

  # An organisation's Home's Items figures (the plugin's figures block): wim stats show's now for
  # the store at its place, each a link (Anfs::Plugin::Figure); none when it has no store or wim
  # could not count
  def home_figures(plugin, org)
    project = place_store(projects(plugin, org).first, org)
    return [] unless project

    result = plugin.read { it.wim.stats.show(store: project.repo) }
    return [] unless result&.ok?

    now_figures(result.rows.now, ->(path) { home_path(org, project, path) })
  end

  # The four of now: waiting on you, blocked, ready now, active; at: a path at the store's place
  def now_figures(now, at)
    figure = Anfs::Plugin::Figure
    [figure.new(label: "Waiting on you", value: now.waiting, href: at.call("/items?needs=person"),
                note: "#{now.questions} questions open", tone: "warning"),
     figure.new(label: "Blocked", value: now.blocked, href: at.call("/items?blocked=yes"), tone: "destructive"),
     figure.new(label: "Ready now", value: now.ready_now, href: at.call("/items?state=ready"), tone: "success"),
     figure.new(label: "Active", value: now.active, href: at.call("/items/stats"), note: "of #{now.open} open")]
  end

  # The decisions proposed and not yet accepted in every project, the ADRs (dsm decision list) and
  # the units' (wim list --kind decision), read at once, the oldest first: [[project, row]] (row a Hash of
  # string keys: id, title, unit, date, status, ref)
  def proposed_decisions(plugin, projects)
    calls = projects.flat_map { |project| decision_calls(project.repo) }
    rows = plugin.read_all(*calls).each_slice(2).zip(projects).flat_map do |results, project|
      results.flat_map { |result| ok_rows(result).map { [project, fields(it)] } }
    end
    proposed(rows)
  end

  # The proposed among [[project, row]], the oldest first
  def proposed(rows) = rows.select { |_, row| row["status"] == "proposed" }.sort_by { |_, row| row["date"].to_s }

  # A store's two logs of decisions: its ADRs (dsm's) and its units' (wim's)
  def decision_calls(repo)
    [->(anfs) { anfs.dsm.decision.list(store: repo) }, ->(anfs) { anfs.wim.item.list(kind: "decision", store: repo) }]
  end

  # A result's rows, none when it failed
  def ok_rows(result) = result&.ok? ? Array(result.rows) : []

  # A row as a Hash of string keys, whatever shape the SDK gives it
  def fields(row) = row.respond_to?(:to_h) ? row.to_h.transform_keys(&:to_s) : {}

  # The drafts made more than DRAFT_AGE days ago (wim list has no time a draft last moved: its
  # creation), the oldest first: [[project, item]]
  DRAFT_AGE = 7

  def old_drafts(results, today: Date.today)
    cutoff = (today - DRAFT_AGE).strftime("%Y%m%d").to_i
    drafts = results.flat_map { |project, result| ok_rows(result).map { [project, it] } }.select do |_, item|
      item.state == "draft" && date(item.created_at).between?(1, cutoff - 1)
    end
    drafts.sort_by { |_, item| date(item.created_at) }
  end

  # agm job overlap's result (by name: the SDK has no typed agm.job.overlap yet, and a read it does
  # not know is never kept by the client), kept READ_TTL here; a failure is asked again
  def overlap(plugin)
    plugin.cached([:overlap], Anfs::ReadCache::READ_TTL, keep: ->(result) { result&.ok? }) do
      plugin.read("agm.job.overlap")
    end
  end

  # The blocks' values, in order
  def concurrently(*blocks) = defined?(Anfs::Concurrent) ? Anfs::Concurrent.all(*blocks) : blocks.map(&:call)
end
