# frozen_string_literal: true

# The docs store on a space's page (anfs-qen3r): the plugin's section of /spaces/<space> (core/ui's
# space_section), for a space whose docs store is its own and one that inherits it; none for a space
# with no docs store. The reads are real --json (wsm show anfs-dev and anfs-dev/orig, their space.yml
# cut short; store show --space and the register's notices of the other tests). Its open items are
# wim's plugin's section (Work).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

# the docs store plugin on a space's page: what every test below shares
class DsmSpaceBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def in_force = (@in_force ||= fixture("notices.json").select { it["in_force"] })

  def none = (@none ||= fixture("wsm-show-anfs-dev.json").merge("space" => "lone"))

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      DsmUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      DsmUi::WSM_SPACES => [],
      ["wsm.space.show", { "space" => "anfs-dev" }] => fixture("wsm-show-anfs-dev.json"),
      ["wsm.space.show", { "space" => "anfs-dev/orig" }] => fixture("wsm-show-anfs-dev-orig.json"),
      ["wsm.space.show", { "space" => "lone" }] => none,
      ["dsm.store.show", { "space" => "anfs-dev" }] => fixture("store-show.json"),
      ["dsm.store.show", { "space" => "anfs-dev/orig" }] => fixture("store-show-orig.json"),
      ["dsm.notice.list", { "space" => "anfs-dev", "in_force" => true }] => in_force,
      ["dsm.notice.list", { "space" => "anfs-dev/orig", "in_force" => true }] => []
    }
  end

  def reads = (@reads ||= [])

  def section = last_response.body[%r{<section [^>]*data-plugin-section="docs store".*?</section>}m]

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

class DsmSpaceSectionTest < DsmSpaceBase
  test "shows the space's own docs store: its prefix and id, the notices in force, links" do
    get "/admin/spaces/anfs-dev"

    assert_predicate(last_response, :ok?)
    assert_has(section, ">Docs store</h2>", ">anfs</strong>", "tkj76y3abc", "anfs-dev/docs, this space&#39;s",
               ">Register<", ">anfs-dev/docs</code>")
    refute_has(section, "Guard", ">block</code>")
    # its store's pages: Admin's, its space in no organisation the ui has
    refute_has(section, "Open items")
    refute_empty(in_force)
    in_force.each { assert_has(section, %(href="/admin/register/#{it["id"]}")) }
    assert_has(section, 'href="/admin/register"', 'href="/admin/docs/search"', 'href="/admin/docs"')
    refute_has(section, "repo=")
  end

  test "says a docs store inherited from above, and no notices in force" do
    get "/admin/spaces/anfs-dev/orig"

    assert_has(section, "inherited from", 'href="/admin/spaces/anfs-dev"', "no notices in force")
  end

  test "asks dsm once that a space has no docs store, however often its page is shown" do
    2.times { get "/admin/spaces/lone" }

    assert_equal(1, reads.count { it == ["dsm.store.show", { "space" => "lone" }] })
  end

  # anfs/technical's tree's top keeps no register: dsm says so, anfsd keeps no failure, and every
  # draw of its page asked again (harvest, anfs-qypns)
  test "asks dsm once for the notices of a space whose tree keeps no register" do
    fixtures[["dsm.notice.list", { "space" => "anfs-dev", "in_force" => true }]] =
      { "exit" => 68, "error" => "dsm: space anfs-dev has no register" }
    2.times { get "/admin/spaces/anfs-dev" }

    assert_predicate(last_response, :ok?)
    assert_equal(1, reads.count { it == ["dsm.notice.list", { "space" => "anfs-dev", "in_force" => true }] })
  end

  test "adds nothing for a space with no docs store" do
    get "/admin/spaces/lone"

    assert_predicate(last_response, :ok?)
    assert_nil(section)
  end
end
