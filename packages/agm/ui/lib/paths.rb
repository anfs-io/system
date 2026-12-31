# frozen_string_literal: true

# Every path of the Harnesses plugin, in one place: plugin.rb's matcher and named paths call these,
# and nothing else builds a URL. The ui places a path that is the plugin's own (/harnesses/...)
# where the request is (anfs/ui's App#place_path: /admin/...). The harnesses and their drift are
# this host's, Admin's only.
module AgmUi
  module Paths
    # A harness's name: lowercase words
    HARNESS_PATTERN = "[a-z0-9][a-z0-9._-]*"
    # A job's name: its branch's, one directory (agm job create)
    JOB_PATTERN = "[A-Za-z0-9][A-Za-z0-9._-]*"

    # The plugin's paths (its name, Admin's /harnesses)
    HARNESSES = "/harnesses"
    DRIFT = "/harnesses/drift"
    # This host's jobs (agm job list, show): Admin's, a branch of the plugin's own (/jobs)
    JOBS = "/jobs"
    # The agent sessions (rugby): Admin's and an organisation's lists (/sessions, placed), a space's
    # at its path (/<org>/<space path>/sessions: a space id is its organisation's path), a
    # session's page under its space's by the host's name (stable while it lives)
    SESSIONS = "/sessions"
    SESSION_PATTERN = "[a-z0-9][a-z0-9_-]{0,63}"

    module_function

    def harnesses(**query) = with_query(HARNESSES, query)
    def drift(**query) = with_query(DRIFT, query)
    def jobs(**query) = with_query(JOBS, query)

    def space_sessions(space) = "/#{space}#{SESSIONS}"
    def launch(space) = "#{space_sessions(space)}/new"
    # A Start under way, the ui's job of agm session create (its id): the dialog's progress
    def launching(space, job) = "#{launch(space)}/#{job}"
    # A command the ui ran, and its output (anfs/ui's, under Events)
    def command(job) = "/commands/#{job}"
    def session(space, name) = "#{space_sessions(space)}/#{name}"
    # A harness's sign-in (agm harness login): Admin's, the harnesses' place
    def login(harness) = Anfs.place(nil, "#{HARNESSES}/#{harness}/login")

    def with_query(path, query)
      query = query.compact.reject { |_, value| value.to_s.empty? }
      query.empty? ? path : "#{path}?#{URI.encode_www_form(query)}"
    end
  end
end
