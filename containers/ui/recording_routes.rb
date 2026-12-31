# frozen_string_literal: true

# Recordings' routes (stencil, anfs-60csf), included in App: /admin/recordings and below, a 404 when
# ANFS_UI_RECORDING=0 (Anfs::Recordings). Every write is guarded as a row's action (may act, same
# origin, the session's CSRF token); a batch of events only while this browser's consent is on.
#
#   GET    /admin/recordings                     the list, the consent's switch, the pages recorded
#   POST   /admin/recordings/consent             this browser's consent (consent=on|off, back=<path>)
#   GET    /admin/recordings/pages/<page path>   a page's heat map (?width=phone|tablet|desktop, ?show=clicks|dwell)
#   GET    /admin/recordings/<id>                a recording's replay
#   DELETE /admin/recordings/<id>                delete it
#   GET    /admin/recordings/<id>/events         its events, JSON (?visit=<index>: one visit's)
#   POST   /admin/recordings/<id>/events         a batch of rrweb's events, JSON (the recorder's)
module RecordingRoutes
  # A page's own path, as a form's back may be one
  BACK = %r{\A/(?![/\\])}
  # How long Not now lasts; Record lasts the browser's session
  DECLINED_FOR = 365 * 24 * 3600

  private

  def recordings = opts[:recordings]

  def recording_routes(route)
    route.is { route.get { recordings_page } }
    route.post("consent") { consent! }
    route.on("pages") { route.get { heatmap_page(route.remaining_path) } }
    route.on(:recording_id) { recording_route(route, it) }
  end

  def recording_route(route, id)
    route.is("events") do
      route.post { append_events!(id) }
      route.get { recording_events(id) }
    end
    return unless recordings.exist?(id)

    route.is do
      route.get { replay_page(id) }
      route.delete { delete_recording!(id) }
    end
  end

  # The page's recording state (its layout's), nil when recording is off entirely
  def page_recording
    return @page_recording if defined?(@page_recording)

    @page_recording = (recording_state if recordings.enabled?)
  end

  # A page's content under the ask, until this browser answers (not on Recordings' own pages,
  # which have the switch)
  def with_recording_ask(show, content)
    return content unless page_recording&.ask? && show != "recordings"

    Views::Recordings::Around.new(state: page_recording, content:)
  end

  # This browser's consent (the cookie), what the page may offer, its forms' token and way back
  def recording_state
    consent = request.cookies[Views::Recordings::COOKIE]
    back = request.fullpath
    Views::Recordings::State.new(enabled: recordings.enabled?, consent: (consent if %w[on off].include?(consent)),
                                 may_act: may_act?, csrf: csrf_token, back: (back if back.match?(BACK)))
  end

  # Recordings' pages: no page updates, every visit a full load (the replay's CSP below), Recordings
  # in the rail
  def recordings_layout(title, content)
    @full_load = true
    layout(title, "recordings", content, updates: false)
  end

  def recordings_page
    recordings_layout(Views::Recordings::TITLE, Views::Recordings.new(recordings:, state: recording_state, now:))
  end

  def replay_page(id)
    replay = Views::Recordings::Replay.new(summary: recordings.summary(id), csrf: csrf_token, may_act: may_act?, now:)
    recordings_layout("A recording", replay).tap { replayer_styles! }
  end

  # Nil, a 404, for a page no recording has
  def heatmap_page(raw)
    path = raw.empty? ? "/" : raw
    return unless (seen = recordings.pages.find { it[:path] == path })

    params = request.params
    bucket = Anfs::Recordings.bucket_for(params["width"], seen[:buckets])
    recordings_layout("Heat map", heatmap_view(path, bucket, params["show"])).tap { replayer_styles! }
  end

  def heatmap_view(path, bucket, show)
    Views::Recordings::Heatmap.new(path:, bucket:, show: Views::Recordings::Heatmap.show(show),
                                   map: recordings.heatmap(path, bucket))
  end

  # rrweb's Replayer draws the recorded page in an iframe of its own (about:blank, which keeps this
  # page's CSP) with the page's styles as <style> elements: the replay's and the heat map's pages
  # let inline styles in, and data: images (its pointer's); scripts stay the nonce's, and the
  # recorded page's are never run
  def replayer_styles!
    content_security_policy.style_src(:self, :unsafe_inline)
    content_security_policy.img_src(:self, "data:")
  end

  # POST consent: on, a session cookie (until the browser quits); off (Not now, Stop), a year. Back
  # to the page it was posted from, which loads whole (its tracked anfs-recording meta changed)
  def consent!
    refuse(403) unless may_act? && same_origin?
    check_csrf!
    response.set_cookie(Views::Recordings::COOKIE, consent_cookie(request.params["consent"] == "on"))
    request.redirect(consent_back, 303)
  end

  def consent_cookie(on)
    on ? { value: "on", path: "/" } : { value: "off", path: "/", expires: Time.now + DECLINED_FOR }
  end

  def consent_back = request.params["back"].to_s.then { it.match?(BACK) ? it : Views::Recordings::PATH }

  # A batch of events: only while this browser's consent is on
  def append_events!(id)
    refuse(403) unless may_act? && same_origin? && recording_state.on?
    check_csrf!
    refuse(422) unless recordings.append(id, batch)
    response.status = 204
    ""
  end

  # The request's JSON: 413 over a batch's most, 400 for what is not JSON
  def batch
    body = request.body.read(Anfs::Recordings::MAX_BATCH + 1).to_s
    refuse(413) if body.bytesize > Anfs::Recordings::MAX_BATCH
    JSON.parse(body)
  rescue JSON::ParserError
    refuse(400)
  end

  def recording_events(id)
    return unless recordings.exist?(id)

    visit = request.params["visit"].to_s
    response["content-type"] = "application/json"
    response["cache-control"] = "no-store"
    JSON.generate(recordings.events(id, visit: (visit.to_i if visit.match?(/\A\d+\z/))))
  end

  def delete_recording!(id)
    refuse(403) unless may_act? && same_origin?
    check_csrf!
    recordings.delete(id)
    request.redirect(Views::Recordings::PATH, 303)
  end
end
