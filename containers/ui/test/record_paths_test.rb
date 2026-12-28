# frozen_string_literal: true

require "test_helper"

# Every kind's path from one loop over the kinds register (anfs-54g1f; Anfs::RecordPaths, the
# toolkit's): App.record_paths! over the fake register (test_helper), as config.ru runs it at boot
class RecordPathsTest < UiTest
  ORG = Data.define(:name)
  AGM = Anfs::SDK::Tools::Agm
  WIM = Anfs::SDK::Tools::Wim

  # The app where a request is: Admin (no organisation), an organisation's root space, a space
  def at(org = nil, space = org)
    App.new(Rack::MockRequest.env_for("/")).tap do |app|
      app.instance_variable_set(:@organization, org && ORG.new(org))
      app.instance_variable_set(:@space, space)
    end
  end

  def kinds = Anfs::Register.read(FakeTools.new({ "anfs.kind.list" => FakeTools::CATALOG_KINDS })).first

  test "gives every kind of the register a named path: its plural route key and the id, placed where the request is" do
    assert_equal "/admin/harnesses/acme", at.harness_path("acme")
    assert_equal "/anfs/jobs/nectar-paths", at("anfs").job_path("nectar-paths")
    assert_equal "/anfs/technical/items/anfs-7k3q", at("anfs", "anfs/technical").item_path("anfs-7k3q")
    assert_equal "/anfs/containers/ui", at("anfs").container_path("ui")
    assert_equal "/admin/register/anfs-n1", at.notice_path("anfs-n1")
    assert_equal "/admin/units/ui?tab=items", at.unit_path("ui", tab: "items")
    # every kind but those the app has a path of its own for (a skill's address, a space's place)
    kinds.reject { %w[skill space].include?(it.noun) }.each do |kind|
      path = at.public_send(:"#{kind.noun}_path", "x")
      assert_equal "/admin/#{kind.key}/x", path, "#{kind.noun}: REST and plural, no tool segment"
    end
  end

  test "places a typed result's row by path(row): its kind from its class, its param from its id or its noun's field" do
    harness = AGM::Harness::ListResult.from("harness" => "acme", "status" => "installed")
    item = WIM::Item::ShowResult.from("id" => "anfs-7k3q", "title" => "x")
    job = AGM::Job::ListResult.from("job" => "nectar-paths")

    assert_equal "/admin/harnesses/acme", at.path(harness)
    assert_equal "/anfs/technical/items/anfs-7k3q", at("anfs", "anfs/technical").path(item)
    assert_equal "/lgat/jobs/nectar-paths?tab=log", at("lgat").path(job, tab: "log")
    assert_raises(Roda::RodaError) { at.path(Object.new) }
  end

  test "names a record as Rails does: a model's own model_name and to_param, else its kind's" do
    model = Struct.new(:model_name, :to_param).new(Data.define(:route_key).new("items"), "anfs-7k3q")
    row = AGM::Harness::ShowResult.from("harness" => "acme")

    assert_equal Anfs::RecordPaths::Name.new(route_key: "items", param: "anfs-7k3q"), Anfs::RecordPaths.model_name(model)
    assert_equal Anfs::RecordPaths::Name.new(route_key: "harnesses", param: "acme"), Anfs::RecordPaths.model_name(row)
    assert_nil Anfs::RecordPaths.model_name(Object.new)
  end

  test "keeps a path an app declares under a kind's name, and gives an app with no place_path its path as it is" do
    app = Class.new(Roda) do
      plugin :path
      path(:item) { |id| "/own/#{id}" }
    end
    Anfs::RecordPaths.mount(app, kinds)
    scope = app.new(Rack::MockRequest.env_for("/"))

    assert_equal "/own/anfs-7k3q", scope.item_path("anfs-7k3q")
    assert_equal "/units/ui", scope.unit_path("ui")
    assert_equal "/harnesses/acme", scope.path(AGM::Harness::ListResult.from("harness" => "acme"))
  ensure
    Anfs::RecordPaths.kinds = kinds
  end

  test "escapes each segment of a param, a document's path keeping its slashes" do
    assert_equal "/docs/research/a%20b.md", Anfs::RecordPaths.build("docs", "research/a b.md")
    assert_equal "/items/anfs-x?q=a+b", Anfs::RecordPaths.build("items", "anfs-x", q: "a b", empty: "")
  end
end
