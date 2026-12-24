# frozen_string_literal: true

# The Harnesses plugin on a space's page (anfs/ui's space_section): its lifecycle hooks (agm hook
# list) and its guard (agm guard show), agm's real --json recorded from a temp HOME (mine: start
# reads CONTEXT.md, before-edit's guard block; mine/marketing inherits them, idle off, waiting
# notifies the person). No agm runs here.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

class AgmHooksSectionTest < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def fixtures
    @fixtures ||= {
      "agm.hook.list" => fixture("hook-list.json"),
      ["agm.guard.show", { "space" => "mine/marketing" }] => fixture("guard-show-mine-marketing.json"),
      # the space mine/marketing, for the ui's space page
      ["wsm.space.show", { "space" => "mine/marketing" }] => fixture("wsm-show-mine-marketing.json")
    }
  end

  def body = last_response.body

  def section = body[%r{<section [^>]*data-plugin-section="hooks".*?</section>}m]

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end

  test "a space's page: each event, its actions and layer; the guard's level, repos, the skip command" do
    get "/admin/spaces/mine/marketing"

    assert_predicate last_response, :ok?
    assert_equal %w[start idle waiting before-edit], section.scan(/data-event="([^"]+)"/).flatten
    assert_has section, "notify", "from mine/marketing", "from mine", 'data-level="block"', "mine/marketing/site",
               "agm skip --space mine/marketing"
  end

  test "a skip that is live is said, and how to end it" do
    live = fixture("guard-show-mine-marketing.json").merge(
      "skip" => { "until" => "2026-12-23T12:00:00Z", "reason" => "a release", "by" => "me", "space" => "mine" }
    )
    fixtures[["agm.guard.show", { "space" => "mine/marketing" }]] = live
    get "/admin/spaces/mine/marketing"

    assert_has section, "Skipped until 2026-12-23T12:00:00Z by me: a release", "agm skip remove --space mine/marketing"
  end

  test "agm failing is said in the section, the page stands" do
    fixtures[["agm.guard.show", { "space" => "mine/marketing" }]] = { "exit" => 1, "error" => "agm: boom" }
    get "/admin/spaces/mine/marketing"

    assert_predicate last_response, :ok?
    assert_has section, "agm guard show did not answer", "agm: boom"
  end
end
