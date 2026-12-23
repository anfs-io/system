# frozen_string_literal: true

# Anfs::Jobs in a page's test: the jobs it shows (all, latest per kind's subject), and what a row's
# action started (started: [kind, verb, subject], in order). Nothing runs.
class FakeJobs
  attr_reader :started, :all

  # latest: {kind key => {subject => job}}; start: what start answers (Jobs: the job, nil when the
  # subject has one running)
  def initialize(all: [], latest: {}, start: nil)
    @all = all
    @latest = latest
    @start = start
    @started = []
  end

  def latest(key) = @latest.fetch(key, {})
  def [](id) = @all.find { it.id == id }

  def start(kind, verb, subject)
    @started << [kind, verb, subject]
    @start
  end
end
