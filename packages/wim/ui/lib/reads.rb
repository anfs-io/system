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

  # The blocks' values, in order
  def concurrently(*blocks) = defined?(Anfs::Concurrent) ? Anfs::Concurrent.all(*blocks) : blocks.map(&:call)
end
