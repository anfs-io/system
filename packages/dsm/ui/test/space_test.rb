# frozen_string_literal: true

# The docs store on a space's page (anfs-qen3r): the plugin's section of /spaces/<space> (core/ui's
# space_section), for a space whose docs store is its own and one that inherits it; none for a space
# with no docs store. The reads are real --json (wsm show anfs-dev and anfs-dev/orig, their space.yml
# cut short; the store's list, store show --space and the register's notices of the other tests).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

# the Items plugin on a space's page: what every test below shares
class DsmSpaceBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def in_force = (@in_force ||= fixture("notices.json").select { it["in_force"] })

  def none = (@none ||= fixture("wsm-show-anfs-dev.json").merge("space" => "lone"))

  def fixtures
    @fixtures ||= {
      %w[dsm store list] => fixture("store-list.json"),
      %w[wsm repo list] => fixture("wsm-repo-list.json"),
      %w[wsm show anfs-dev] => fixture("wsm-show-anfs-dev.json"),
      %w[wsm show anfs-dev/orig] => fixture("wsm-show-anfs-dev-orig.json"),
      %w[wsm show lone] => none,
      %w[dsm store show --space anfs-dev] => fixture("store-show.json"),
      %w[dsm store show --space anfs-dev/orig] => fixture("store-show-orig.json"),
      ["dsm", "list", "--repo", repo] => fixture("list.json"),
      %w[dsm notice list --space anfs-dev --in-force] => in_force,
      %w[dsm notice list --space anfs-dev/orig --in-force] => []
    }
  end

  def section = last_response.body[%r{<section [^>]*data-plugin-section="records".*?</section>}m]

  def setup
    super
    plugin_app(dir) do |argv|
      fixtures.fetch(argv) { { "exit" => 1, "error" => "no fixture for #{argv.join(" ")}" } }
    end
  end
end

class DsmSpaceSectionTest < DsmSpaceBase
  test "shows the space's own docs store: its prefix and id, the open items, the notices in force, links" do
    get "/spaces/anfs-dev"

    assert_predicate(last_response, :ok?)
    assert_has(section, ">Records</h2>", ">anfs</strong>", "tkj76y3abc", "anfs-dev/docs, this space&#39;s",
               ">Register<", ">anfs-dev/docs</code>")
    refute_has(section, "Guard", ">block</code>")
    open = fixture("list.json").count { !%w[done dropped].include?(it["state"]) }
    assert_match(%r{<a href="/items\?repo=anfs-dev/docs" class="dsm-open[^"]*">#{open}</a>}, section)
    refute_empty(in_force)
    in_force.each { assert_has(section, %(href="/register/#{it["id"]}?repo=anfs-dev/docs")) }
    assert_has(section, 'href="/register?repo=anfs-dev/docs"', 'href="/items/search?repo=anfs-dev/docs"')
  end

  test "says a docs store inherited from above, and no notices in force" do
    get "/spaces/anfs-dev/orig"

    assert_has(section, "inherited from", 'href="/spaces/anfs-dev"', "no notices in force")
  end

  test "adds nothing for a space with no docs store" do
    get "/spaces/lone"

    assert_predicate(last_response, :ok?)
    assert_nil(section)
  end
end
