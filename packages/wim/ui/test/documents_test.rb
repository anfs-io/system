# frozen_string_literal: true

# An item's and a unit's documents (dsm format 2.1, anfs-v19zc; anfs-n5llj) and a unit's page
# against the ui: wim show's real --json (test/fixtures, recorded 2026-12-18 from anfs-dev/docs by
# dsm show after its migration to 2.1, the same keys; $HOME as /home/me). Each document opens on
# dsm's plugin's page of it (/docs/<path>).
require "plugin_helper"
require_relative "store_engine"

# an item's and a unit's documents: what every test below shares
class WimDocumentsBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      WimUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      WimUi::WSM_SPACES => [],
      ["wim.item.list", { "store" => repo }] => fixture("list.json"),
      ["wim.item.show", { "ref" => "anfs-v19zc", "store" => repo }] => fixture("show-anfs-v19zc.json"),
      ["wim.item.show", { "ref" => "toolkit-api", "store" => repo }] => fixture("show-unit-toolkit-api.json"),
      ["wim.item.list", { "kind" => "feature", "unit_id" => "toolkit-api", "store" => repo }] => [],
      ["dsm.store.show", { "store" => repo }] => fixture("store-show.json"),
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def setup
    super
    plugin_app(dir) do |method, params|
      # the models' reads (the list, an item's page) from the same fixtures (StoreEngine)
      engine = StoreEngine.answer(method, params, fixtures, item_type: fixture("item-type.json"))
      next engine unless engine.nil?

      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

# an item's typed attachments
class WimAttachmentsTest < WimDocumentsBase
  test "are a Documents section of its page: type, title, what it concluded, each at dsm's page" do
    get "/admin/items/anfs-v19zc"

    section = body[%r{<section class="items-section docs-section">.*?</section>}m]
    assert_has(section, 'data-kind="research" data-relation="attached"',
               'href="/admin/docs/items/anfs-v19zc-dsm-documents-one-typed-class-beside.research.md"',
               "Documents in dsm sources: inventory and survey",
               "Every source here already writes documents")
  end
end

# a unit's page (/admin/units/<unit>)
class WimUnitDocsTest < WimDocumentsBase
  test "has its objective, its open items (the list's component), its documents and its text" do
    get "/admin/units/toolkit-api"

    assert_predicate(last_response, :ok?)
    assert_has(body, "<title>toolkit-api · anfs</title>", "The toolkit has one API on a host",
               'href="/admin/items?unit=toolkit-api"',
               'data-href="/admin/items/anfs-skck?back=%2Fadmin%2Funits%2Ftoolkit-api"',
               'href="/admin/docs/standards/roda-apps.md"', "of the unit", "of an item (anfs-xhlj)",
               'href="/admin/docs/decisions?unit=toolkit-api"', "units-about")
    assert_has(body, '<turbo-frame id="items-page" target="_top">')
  end

  test "sorts its items as asked, in its own address" do
    get "/admin/units/toolkit-api", sort: "id", dir: "asc"

    assert_has(body, 'href="/admin/units/toolkit-api?sort=id&dir=desc"')
  end
end
