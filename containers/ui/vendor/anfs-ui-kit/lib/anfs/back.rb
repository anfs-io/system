# frozen_string_literal: true

require "uri"

module Anfs
  # Where a detail page's breadcrumb goes back to (anfs-6vcb): the list it was opened from, as it
  # was (its filters, sort, grouping and page), carried in the link as ?back=<path?query> (the
  # referrer policy is no-referrer, so the browser does not say). Only a path on this site is taken:
  # no scheme, host, user, fragment, //, backslash or space, and its path one of allowed's (a String
  # exactly, a Regexp anchored); anything else is the fallback.
  #
  #   Anfs::Back.path(r.params["back"], allowed: ["/items", %r{\A/items/units/[\w.-]+\z}], fallback: "/items")
  #   Anfs::Back.link("/items/anfs-6vcb", "/items?state=ready&page=2")
  #   # => "/items/anfs-6vcb?back=%2Fitems%3Fstate%3Dready%26page%3D2"
  module Back
    KEY = "back"
    MAX = 2000

    module_function

    def path(value, allowed:, fallback:)
      value = value.to_s
      local?(value, allowed) ? value : fallback
    end

    def local?(value, allowed)
      return false unless plain?(value)

      uri = URI.parse(value)
      [uri.scheme, uri.host, uri.userinfo, uri.fragment].none? && allowed.any? { it === uri.path } # rubocop:disable Style/CaseEquality
    rescue URI::Error
      false
    end

    def plain?(value)
      !value.empty? && value.size <= MAX && value.start_with?("/") && !value.start_with?("//") &&
        !value.match?(/[\\\s<>"']/)
    end

    # href with back added (none when back is nil, empty or the list's plain path: nothing to keep)
    def link(href, back, plain: nil)
      return href if back.nil? || back.empty? || back == plain

      "#{href}#{href.include?("?") ? "&" : "?"}#{URI.encode_www_form(KEY => back)}"
    end
  end
end
