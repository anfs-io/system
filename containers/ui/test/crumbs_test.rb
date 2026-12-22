# frozen_string_literal: true

require "test_helper"

# A detail page's breadcrumb (anfs-6vcb): ruby_ui's Breadcrumb (Views::Crumbs), the list's crumb going
# back to the list as it was (?back=, Anfs::Back: a path on this site only).
class BackTest < UiTest
  ALLOWED = ["/commands", %r{\A/items/units/[\w.-]+\z}].freeze

  def back(value) = Anfs::Back.path(value, allowed: ALLOWED, fallback: "/commands")

  test "takes a path on this site that is one of the allowed, with its query" do
    assert_equal "/commands?page=2&sort=command&dir=desc", back("/commands?page=2&sort=command&dir=desc")
    assert_equal "/items/units/toolkit-api", back("/items/units/toolkit-api")
  end

  test "refuses anything else: another site, a scheme, //, a backslash, another path, a fragment, nothing" do
    ["https://evil.example/commands", "//evil.example/commands", "/\\evil.example", "javascript:alert(1)",
     "/commandsx", "/admin/system", "/commands#x", "", nil, "/commands?#{"x" * 3000}", "/commands\nLocation: x",
     "jobs"].each do |value|
      assert_equal "/commands", back(value), value.inspect
    end
  end

  test "adds back to a link only when it keeps something" do
    assert_equal "/commands/ab12?back=%2Fcommands%3Fpage%3D2",
                 Anfs::Back.link("/commands/ab12", "/commands?page=2", plain: "/commands")
    assert_equal "/commands/ab12", Anfs::Back.link("/commands/ab12", "/commands", plain: "/commands")
    assert_equal "/items/x?repo=a/b&back=%2Fitems%3Fq%3D1", Anfs::Back.link("/items/x?repo=a/b", "/items?q=1")
  end
end

class CommandCrumbsTest < AppTest
  def setup = header("Host", "localhost")

  def app
    job = Anfs::Jobs::Job.new("ab12", "packages", "anfs/node", "install", %w[ppm install -y anfs/node], "ok", 0,
                              ["done"], Time.utc(2026, 10, 24, 8, 1, 2), ["/admin/packages", "Back to packages"])
    jobs = FakeJobs.new(all: [job])
    @app ||= Class.new(App) do
      opts.merge!(store: store_with, jobs:, bus_status: Anfs::BusStatus.new(log: ->(_) {}))
    end.app
  end

  def crumbs = last_response.body[%r{<nav aria-label="breadcrumb".*?</nav>}m]

  test "is Events › the command (the list of them is gone: anfs-pl69r), Esc going back to its owner's page" do
    get "/commands/ab12"
    assert_has crumbs, 'href="/admin/events"', ">Events</a>", 'aria-current="page"', "ppm install -y anfs/node"
    refute_has crumbs, "Commands", "Activity"
    assert_equal 3, crumbs.scan("<li").size # two crumbs, a separator
    assert_has last_response.body, 'data-keys-back="/admin/packages"', "Back to packages"
  end

  test "keeps one line on a phone: the crumbs before the last truncate, the last keeps most of it" do
    get "/commands/ab12"
    assert_has crumbs, "flex-nowrap", "min-w-0 shrink", "block truncate", "max-w-[70%] shrink-0"
  end
end
