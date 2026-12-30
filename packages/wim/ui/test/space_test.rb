# frozen_string_literal: true

# The work on a space's page (anfs-qen3r, anfs-rp3dk): the plugin's Work section of
# /spaces/<space> (core/ui's space_section), for a space whose docs store is its own and one that
# inherits it; none for a space with no docs store. The reads are real --json (wsm show anfs-dev
# and anfs-dev/orig, their space.yml cut short; the store's list and store show --space of the
# other tests). The store itself is dsm's plugin's section (Docs store).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "store_engine"

# the Items plugin on a space's page: what every test below shares
class WimSpaceBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def none = (@none ||= fixture("wsm-show-anfs-dev.json").merge("space" => "lone"))

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      WimUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      WimUi::WSM_SPACES => [],
      ["wsm.space.show", { "space" => "anfs-dev" }] => fixture("wsm-show-anfs-dev.json"),
      ["wsm.space.show", { "space" => "anfs-dev/orig" }] => fixture("wsm-show-anfs-dev-orig.json"),
      ["wsm.space.show", { "space" => "lone" }] => none,
      ["dsm.store.show", { "space" => "anfs-dev" }] => fixture("store-show.json"),
      ["dsm.store.show", { "space" => "anfs-dev/orig" }] => fixture("store-show-orig.json"),
      ["wim.item.list", { "store" => repo }] => fixture("list.json")
    }
  end

  def reads = (@reads ||= [])

  def section = last_response.body[%r{<section [^>]*data-plugin-section="work".*?</section>}m]

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
    # the store's workflow, as its models would learn it (no item type read here)
    StoreEngine.learn_fixtures!
  end
end

class WimSpaceSectionTest < WimSpaceBase
  test "shows the open items of the space's own docs store, what waits on you, links" do
    get "/admin/spaces/anfs-dev"

    assert_predicate(last_response, :ok?)
    assert_has(section, ">Work</h2>", ">Open items<", "waiting on you")
    open = fixture("list.json").count { !%w[done dropped].include?(it["state"]) }
    # its store's pages: Admin's, its space in no organisation the ui has
    assert_match(%r{<a href="/admin/items" class="wim-open[^"]*">#{open}</a>}, section)
    assert_has(section, 'href="/admin/items/board"')
    refute_has(section, "repo=", ">Register<")
  end

  test "shows the items of a docs store inherited from above" do
    get "/admin/spaces/anfs-dev/orig"

    assert_has(section, ">Open items<", 'href="/admin/items"')
  end

  test "asks dsm once that a space has no docs store, however often its page is shown" do
    2.times { get "/admin/spaces/lone" }

    assert_equal(1, reads.count { it == ["dsm.store.show", { "space" => "lone" }] })
  end

  test "adds nothing for a space with no docs store" do
    get "/admin/spaces/lone"

    assert_predicate(last_response, :ok?)
    assert_nil(section)
  end
end
