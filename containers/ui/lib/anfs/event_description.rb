# frozen_string_literal: true

module Anfs
  # An event in words (anfs-wcnh2): its type ("Container died") and a one-line summary from its type
  # and data ("container ui_ui_1 died (exit 1)", "ppm installed anfs/anfs 0.44.0"). One line per type
  # anfs emits; any other type gets the generic line: the domain's noun, the subject, the verb, and
  # the first of the data's telling fields (reason, error, detail, exit, status, summary, title).
  module EventDescription
    # The most of a line kept
    MAX = 160
    # What the generic line adds from the data, the first there
    TELLING = %w[reason error detail exit status health summary title].freeze

    LINES = {
      "package.installed" => lambda { |s, d|
        "ppm installed #{s} #{d["version"]}#{" (from #{d["from"]})" if d["from"] && d["from"] != d["version"]}"
      },
      "package.removed" => ->(s, d) { "ppm removed #{s} #{d["version"]}" },
      "package.failed" => lambda { |s, d|
        "ppm failed on #{s}#{" at #{d["step"]}" if d["step"]}#{": #{d["error"]}" if d["error"]}"
      },
      "container.died" => ->(s, d) { "container #{s} died#{" (exit #{d["exit"]})" if d["exit"]}" },
      "container.health" => ->(s, d) { "container #{s} #{d["health"] || "health checked"}" },
      "source.updated" => ->(s, d) { "source #{s} updated #{short_sha(d["from"])} → #{short_sha(d["to"])}".strip },
      # anfs organization and anfs source: the merged view's changes (changed: the keys, each
      # with its new value and <key>_was)
      "organization.added" => lambda { |s, d|
        "organisation #{s} added#{" (origin #{d["origin"]})" if present?(d["origin"]) && d["origin"] != s}"
      },
      "organization.removed" => ->(s, _) { "organisation #{s} removed" },
      "organization.changed" => ->(s, d) { "organisation #{s} changed#{changes(d)}" },
      "source.added" => ->(s, d) { "source #{s} added#{" (#{d["url"]})" if present?(d["url"])}" },
      "source.removed" => ->(s, _) { "source #{s} removed" },
      "source.changed" => ->(s, d) { "source #{s} changed#{changes(d)}" },
      "tests.failed" => lambda { |s, d|
        "#{s}: #{d["tests"] || "some"} tests failed#{" in #{d["files"]} files" if d["files"]}" \
          "#{" at #{short_sha(d["commit"])}" if d["commit"]}"
      },
      "report.created" => lambda { |s, d|
        "report #{s} created#{" on #{d["package"]}" if d["package"]}#{": #{d["title"]}" if d["title"]}"
      },
      "report.closed" => ->(s, d) { "report #{s} closed#{": #{d["reason"]}" if d["reason"]}" },
      "report.reopened" => ->(s, d) { "report #{s} reopened#{": #{d["reason"]}" if d["reason"]}" },
      "lease.claimed" => lambda { |s, d|
        "#{s} claimed#{" by #{d["kind"]}" if d["kind"]}#{" (from #{d["from"]})" if d["from"]}"
      },
      "lease.released" => ->(s, d) { "#{s} released#{" (#{d["reason"]})" if d["reason"]}" },
      "lease.expired" => ->(s, d) { "#{s}'s lease expired#{" (#{d["holder"]})" if d["holder"]}" },
      "run.failed" => lambda { |s, d|
        why = d["reason"] == "exit" ? "exit #{d["exit"]}".strip : d["reason"]
        "run #{d["job"] || d["rule"] || s} failed#{" (#{why})" if why}"
      },
      "run.completed" => ->(s, d) { "run #{d["job"] || d["rule"] || s} completed#{cost(d)}" },
      "approval.requested" => lambda { |s, d|
        "#{d["step"] || "approval"} of #{d["job"] || s} asked of #{d["to"] || "someone"}"
      },
      "approval.given" => lambda { |s, d|
        "#{d["step"] || "approval"} of #{d["job"] || s} approved#{" (#{d["via"]})" if d["via"]}"
      },
      "approval.failed" => lambda { |s, d|
        "#{d["step"] || "approval"} of #{d["job"] || s} failed#{": #{d["reason"]}" if d["reason"]}"
      }
    }.freeze

    module_function

    # The one line for an entry (Anfs::EventLog::Entry)
    def line(entry)
      data = entry.event["data"].is_a?(Hash) ? entry.event["data"] : {}
      subject = entry.subject.to_s
      text = LINES[entry.type]&.call(subject, data) || generic(entry, subject, data)
      tidy(text)
    end

    # The type in words: the domain's last noun and the verb ("cnfs.partitia.report.filed": Report filed)
    def words(type)
      parts = type.to_s.split(".")
      text = parts.last(2).join(" ").tr("-_", "  ")
      text.empty? ? "–" : text[0].upcase + text[1..]
    end

    # A run's subject is its id: the job names it better (run.working, run.submitted)
    def generic(entry, subject, data)
      noun = entry.domain.to_s.split(".").last
      verb = entry.type.to_s.split(".").last.to_s.tr("-", " ")
      subject = data["job"] if noun == "run" && data["job"]
      "#{noun} #{subject} #{verb}".squeeze(" ") + telling(data)
    end

    # The data's first telling field, as ": <value>"
    def telling(data)
      field = TELLING.find { data[it].is_a?(String) || data[it].is_a?(Numeric) }
      field ? ": #{data[field]}" : ""
    end

    # A .changed event's keys as ": priority 1 → 2, ref none → v0.51.0"
    def changes(data)
      keys = data["changed"].to_s.split(",").reject(&:empty?)
      return "" if keys.empty?

      ": #{keys.map { "#{it} #{value_or_none(data["#{it}_was"])} → #{value_or_none(data[it])}" }.join(", ")}"
    end

    def value_or_none(value) = present?(value) ? value.to_s : "none"

    def present?(value) = !value.nil? && value.to_s != ""

    def short_sha(value) = value.to_s.match?(/\A\h{12,}\z/) ? value.to_s[0, 7] : value.to_s

    def cost(data)
      usd = Float(data["cost_usd"] || data["spent_usd"], exception: false)
      usd&.positive? ? format(" ($%.2f)", usd) : ""
    end

    # One line, at most MAX
    def tidy(text)
      line = text.to_s.lines.first.to_s.strip
      line.length > MAX ? "#{line[0, MAX - 1]}…" : line
    end
  end
end
