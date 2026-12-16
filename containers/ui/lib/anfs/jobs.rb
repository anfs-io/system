# frozen_string_literal: true

require "open3"
require "securerandom"

module Anfs
  # Commands that change something, run in the background so the page does
  # not wait on them. Held in memory: a restart forgets the history, and the
  # tools' own log keeps the record.
  class Jobs
    RUNNING = "running"
    FAILED = "failed"
    NEEDS_TERMINAL_STATUS = "needs a terminal"
    # A command's status once it has ended, by its exit code; any other is FAILED.
    FINISHED = { 0 => "ok", NEEDS_TERMINAL => NEEDS_TERMINAL_STATUS }.freeze
    # Every status a job can have, by tone, with what it means: Activity's Status help.
    STATUSES = {
      good: {
        RUNNING => "Running now: its output grows as it prints.",
        "ok" => "Ended, and it worked (exit 0)."
      },
      warn: { NEEDS_TERMINAL_STATUS => "It asked for a confirmation or a password the dashboard can't give: " \
                                       "run the command it shows in a terminal." },
      bad: { FAILED => "Ended with an error, or could not start: the last line of its output says why." }
    }.freeze
    REFUSED = "This dashboard may only read: its container.yml says toolkit: read, or the token is the read one."
    # The latest kept, newest first; Activity pages them (Anfs::Pager, 50 a page)
    KEEP = 200
    MAX_LINES = 2000

    # key: the hub key its owner's page follows (a kind's key, plugin:<name>); back: [href, label],
    # where its page links back to.
    Job = Struct.new(:id, :key, :subject, :verb, :command, :status, :exit_code, :output, :started_at, :back) do
      def running? = status == RUNNING
      def title = command.join(" ")
    end

    # on_finish is called with the owner (a kind, a plugin) once its command has ended.
    def initialize(hub:, bin_dir: ENV.fetch("ANFS_BIN", File.expand_path("~/.local/bin")), on_finish: nil,
                   rpc: RPC.from_env)
      @hub = hub
      @bin_dir = bin_dir
      @rpc = rpc
      @on_finish = on_finish
      @mutex = Mutex.new
      @jobs = []
    end

    # A kind's row action. Nil when the subject already has a command running.
    def start(kind, verb, subject) = command(owner: kind, verb:, subject:, argv: kind.action_command(verb, subject))

    # Any command for an owner (a kind; a plugin's action, argv as the plugin gave it): its key is
    # the hub key the owner's page follows, its back where the job's page links. Nil when owner's
    # subject already has a command running.
    def command(owner:, verb:, subject:, argv:)
      return unless (job = claim(owner, verb, subject, argv))

      Thread.new { run(job, owner) }
      announce(job)
      job
    end

    def all = @mutex.synchronize { @jobs.dup }

    def [](id) = all.find { it.id == id }

    # The newest job for each subject of a kind: what a row needs to show.
    def latest(key) = all.reverse.select { it.key == key }.to_h { [it.subject, it] }

    private

    def claim(owner, verb, subject, argv)
      @mutex.synchronize do
        next if @jobs.any? { it.running? && it.key == owner.key && it.subject == subject }

        job = Job.new(SecureRandom.hex(4), owner.key, subject, verb, argv, RUNNING, nil, [], Time.now, owner.back)
        @jobs.unshift(job).slice!(KEEP..)
        job
      end
    end

    def run(job, owner)
      @rpc ? remote(job) : local(job)
    rescue StandardError => e # whatever happens, the job must not stay "running"
      append(job, e.message)
      finish(job, nil)
    ensure
      # The owner first (a plugin forgets what it read), then its page hears the job ended
      @on_finish&.call(owner)
      announce(job)
    end

    # Own process group: stopping the server from a terminal must not cut an
    # install off half-way.
    def local(job)
      Open3.popen2e(File.join(@bin_dir, job.command.first), *job.command.drop(1), pgroup: true) do |stdin, out, wait|
        stdin.close
        out.each_line { append(job, it) }
        finish(job, wait.value.exitstatus)
      end
    end

    # The API adds -y itself (yes), so the command's own -y is left out.
    def remote(job)
      answer = @rpc.call({ run: job.command - ["-y"], stream: true, yes: true }) { append(job, it) }
      explain(job, answer)
      finish(job, answer["exit"])
    end

    def explain(job, answer)
      if (error = answer["error"])
        append(job, error)
        append(job, REFUSED) if error.start_with?("refused: a write")
      end
      append(job, "Run this in a terminal: #{Array(answer["command"]).join(" ")}") if answer["needs"] == "terminal"
    end

    def append(job, line)
      @mutex.synchronize do
        job.output << line.chomp.gsub(/\e\[[\d;]*m/, "")
        job.output.shift while job.output.size > MAX_LINES
      end
      @hub.publish("job:#{job.id}")
    end

    def finish(job, exit_code)
      @mutex.synchronize do
        job.exit_code = exit_code
        job.status = FINISHED.fetch(exit_code, FAILED)
      end
    end

    def announce(job) = ["job:#{job.id}", "jobs", job.key].each { @hub.publish(it) }
  end
end
