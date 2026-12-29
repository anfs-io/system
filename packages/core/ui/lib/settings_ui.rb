# frozen_string_literal: true

require "json"

# What core's Settings page knows of the host's updates beyond anfs updates show's (Anfs::Updates,
# the ui's): the values a row may write, what a command run from it said (its rows, its error), and
# Install now, the upgrade run detached from the request as the ui's Restart is (anfs-zpilh).
module SettingsUi
  BOOL = %w[true false].freeze
  # Each switch's key and the values its form may send (anfs updates set checks them again)
  VALUES = { "check" => %w[never hourly daily weekly], "download" => BOOL, "install" => %w[ask tonight],
             "notify" => BOOL, "development" => BOOL }.freeze
  KEYS = [*VALUES.keys, "window"].freeze
  TIME = /\A(?:[01]\d|2[0-3]):[0-5]\d\z/
  # The upgrade's commands the page runs as the ui's jobs (their subjects), and the detached call's
  # name for Install now (anfs.call.show's record of it)
  VERBS = %w[check tonight cancel].freeze
  RUN = "upgrade"
  # What a running upgrade's page says once it has waited this long (it still reloads when the run
  # ends or the ui comes back: an upgrade stops the host's services, the ui with them)
  RUN_WAIT = 900
  RUN_LATE = "Still upgrading: anfs updates show in a terminal says where it is"
  # The rail's icon: a gear (Lucide's settings, ISC)
  ICON = ["M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 " \
          "0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 " \
          "0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 " \
          "2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 " \
          "2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 " \
          "0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 " \
          "0 0-2-2z",
          "M15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0z"].freeze

  module_function

  def path(rest = nil) = Anfs.place(nil, [Anfs::Updates::PATH, rest].compact.join("/"))

  # The KEY=VALUE a row's form asks for, or nil when it is not one of the key's values. Quiet hours:
  # from (HH:MM) and until (HH:MM, or none: two hours), or default=1 for the default again (KEY=)
  def assignment(key, params)
    return window(params) if key == "window"

    value = params["value"].to_s
    "#{key}=#{value}" if VALUES.fetch(key, []).include?(value)
  end

  def window(params)
    return "window=" if params["default"] == "1"

    from = params["from"].to_s
    till = params["until"].to_s
    return unless TIME.match?(from) && (till.empty? || TIME.match?(till))

    till.empty? || till == from ? "window=#{from}" : "window=#{from}-#{till}"
  end

  # Quiet hours as the row says them: [from, until] ("03:00", two hours: until 05:00)
  def window_span(window)
    from, till = window.to_s.split("-", 2)
    return [from, till] if till
    return [from, nil] unless TIME.match?(from.to_s)

    hours, minutes = from.split(":").map(&:to_i)
    [from, format("%<h>02d:%<m>02d", h: (hours + 2) % 24, m: minutes)]
  end

  # What a check run from the page found (anfs upgrade -n --fetch's JSON Lines, as the job kept
  # them): its rows and its result
  Check = Data.define(:job, :rows, :result) do
    def running? = job.running?
    def available = result && result["available"]
    # anfs/updater missing: nothing would run the steps (the row's detail says to install it)
    def refused = rows.find { it["status"] == "refused" }
  end

  def check(job)
    return unless job

    objects = job.output.filter_map { parse(it) }
    rows = objects.select { it.key?("item") && it.key?("status") }
    Check.new(job:, rows:, result: objects.find { it["result"].is_a?(Hash) }&.dig("result"))
  end

  def parse(line)
    return unless line.start_with?("{")

    object = JSON.parse(line)
    object if object.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end

  # What a command run from the page said when it did not work, for its row: a terminal's command
  # (77, the ui's "Run this in a terminal: ..."), else the tool's first message, else its error
  def error(job)
    return unless failed?(job)

    lines = job.output
    lines.find { it.start_with?("Run this in a terminal:") } || said(lines) ||
      lines.filter_map { parse(it)&.dig("error") }.first || "It did not work (#{job.status})"
  end

  # The value a running command of the page asks for (anfs updates set KEY=VALUE's), else nil
  def pending(job)
    return unless job&.running? && job.request

    Array(job.request.params["assignment"]).first.to_s.split("=", 2)[1]
  end

  def failed?(job) = !job.nil? && !job.running? && job.status != "ok"

  # The tool's first message of its own (not its usage or next: lines, not a JSON row)
  def said(lines)
    line = lines.find { !it.start_with?("{") && !it.match?(/\A(?:anfs: )?(?:usage:|next:)/) }
    line&.delete_prefix("anfs: ")
  end

  # Install now: anfs upgrade -y as a detached call of the toolkit API, so it outlives this request
  # and the ui, which the upgrade stops and starts again. nil when it started, else why not
  def install!(rpc)
    calls = [{ method: "anfs.upgrade", params: { yes: true } }]
    result = rpc.read { it.anfs.call.create(calls:, name: RUN, yes: true) }
    return result.error unless result.ok?

    nil
  end

  # The detached run's record (anfs.call.show: running, ok, failed), or nil when there is none
  Run = Data.define(:status, :error) do
    def running? = status == "running"
  end

  def run(rpc)
    result = rpc.read { it.anfs.call.show(name: RUN) }
    rows = result.rows if result.ok?
    fields = rows.respond_to?(:to_h) ? rows.to_h.transform_keys(&:to_s) : {}
    Run.new(status: fields["status"], error: fields["error"]) if fields["status"]
  end

  # A write's answer: the job's flash (a Turbo Stream) to a page that asked for one, else Settings
  # again (303: a form sent without script)
  def answer(app, route, stream)
    return stream if route.env["HTTP_ACCEPT"].to_s.include?("turbo-stream")

    app.response.headers.delete("content-type")
    route.redirect(path, 303)
  end

  # Where Later goes back to: the page it was sent from (a path of this app), else Settings
  def back(params)
    given = params["back"].to_s
    given.match?(%r{\A/(?![/\\])}) ? given : path
  end
end
