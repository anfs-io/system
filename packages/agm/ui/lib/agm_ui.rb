# frozen_string_literal: true

# The Harnesses plugin's reading of agm's JSON (agm harness list|show, installation validate, hook
# list, guard show --json, through the toolkit API): rows as Data, the one status language. No
# logic of agm's here: what a harness has and what is drift are agm's answers; this only reads them.
# No I/O here but through the plugin's read (the toolkit API).
require "uri"
require_relative "paths"
require_relative "filters"
require_relative "sessions"

module AgmUi
  # A harness (agm harness list), a drift row (agm installation validate: thing <harness>/<scope>,
  # * every harness, scope user or a space; rule the part)
  Harness = Data.define(:harness, :status, :package, :version, :title, :command, :adapter)
  Drift = Data.define(:thing, :rule, :status, :detail, :fix) do
    def harness = thing.to_s.partition("/").first
    def scope = thing.to_s.partition("/").last
    def part = rule
  end

  # A space's event and its hooks (agm hook list)
  Hook = Data.define(:space, :event, :actions, :from, :errors)

  # A job (agm job list): its status's word (ahead 3: ahead) is what the list filters by
  Job = Data.define(:job, :branch, :repos, :status, :number) do
    def state = status.to_s.split.first
    def repo_names = Array(repos).map(&:to_s)
  end

  # A file two or more jobs change (agm job overlap): its repo, its path, the jobs, their items
  Overlap = Data.define(:repo, :path, :jobs, :items) do
    def job_names = Array(jobs).map(&:to_s)
  end

  # Each status's tone (Views::Badge: good, warn, bad, mute), the one language every page uses:
  # a harness's, a drift row's, a hook's (off) and the guard's level
  TONES = {
    "ok" => :good, "block" => :good, "merged" => :good, "clean" => :mute, "ahead" => :warn, "dirty" => :warn,
    "missing" => :warn, "partial" => :warn, "replaced" => :warn, "no-adapter" => :warn, "warn" => :warn,
    "fail" => :bad,
    "unsupported" => :mute, "skip" => :mute, "off" => :mute, "available" => :mute
  }.freeze

  module_function

  # agm job overlap's result, by its name (the SDK's typed agm.job.overlap comes with its next
  # build; a read the SDK does not know is never kept by the client), kept READ_TTL here; a failure
  # is asked again
  def overlap(plugin)
    plugin.cached([:overlap], Anfs::ReadCache::READ_TTL, keep: ->(result) { result&.ok? }) do
      plugin.read("agm.job.overlap")
    end
  end

  # The blocks' values, at once where the ui can
  def concurrently(*blocks) = defined?(Anfs::Concurrent) ? Anfs::Concurrent.all(*blocks) : blocks.map(&:call)

  # Overlap's rows by the jobs that share them, the most files first: [[jobs, [Overlap]]]
  def overlap_groups(rows) = rows.group_by(&:job_names).sort_by { |jobs, files| [-files.size, jobs] }

  def tone(status) = TONES.fetch(status.to_s.sub(/ \(.*\z/, "").sub(/:.*\z/, "").sub(/ \d+\z/, ""), :mute)

  # A result's rows as klass, whatever shape the SDK gives them (its typed result, or a Hash from an
  # SDK older than agm): its declared fields only, the rest nil
  def rows(result, klass)
    return [] unless result&.ok?

    Array(result.rows).map { row(it, klass) }
  end

  def row(value, klass)
    hash = value.respond_to?(:to_h) ? value.to_h.transform_keys(&:to_s) : {}
    klass.new(**klass.members.to_h { [it, hash[it.to_s]] })
  end

  # A detail's fields (agm harness show, agm guard show) as a Hash of string keys
  def detail(result)
    return {} unless result&.ok?

    value = result.rows
    value.respond_to?(:to_h) ? value.to_h.transform_keys(&:to_s) : {}
  end
end
