# frozen_string_literal: true

# The images a document links (anfs-7hf2x): /docs/<path>.<image> served from dsm attachment show's
# real --json (test/fixtures/attachment-dot.json, recorded 2026-12-28 from a store of the test's own:
# items/acme-k3q7-build-the-one.research/dot.png, the 16x16 PNG fixtures/dot.png; show-research.json
# that store's research document, which links it by a relative path, $HOME as /home/me). Never
# another store's screenshots.
require "plugin_helper"

class DsmAttachmentsTest < PluginTest
  DOT = "items/acme-k3q7-build-the-one.research/dot.png"
  RESEARCH = "items/acme-k3q7-build-the-one.research.md"

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = "anfs-dev/docs"

  def reads = (@reads ||= [])

  SVG = "items/x.research/plan.svg"

  # an SVG's answer: the dot's, its path, type and bytes an SVG's
  def svg
    fixture("attachment-dot.json").merge("path" => SVG, "type" => "image/svg+xml",
                                         "content" => ["<svg xmlns='http://www.w3.org/2000/svg'/>"].pack("m0"))
  end

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      DsmUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      DsmUi::WSM_SPACES => [],
      ["dsm.attachment.show", { "path" => DOT, "store" => repo }] => fixture("attachment-dot.json"),
      ["dsm.attachment.show", { "path" => SVG, "store" => repo }] => svg,
      ["dsm.record.show", { "ref" => RESEARCH, "store" => repo }] => fixture("show-research.json")
    }
  end

  def dot = File.binread(File.join(dir, "test", "fixtures", "dot.png"))

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end

  test "serves an attachment's image: its bytes, its type, not sniffed, kept a while" do
    get "/admin/docs/#{DOT}"

    assert_predicate(last_response, :ok?)
    assert_has(reads, ["dsm.attachment.show", { "path" => DOT, "store" => repo }])
    assert_equal("image/png", last_response.content_type)
    assert_equal(dot, last_response.body.b)
    assert_equal("nosniff", last_response.headers["x-content-type-options"])
    assert_equal("private, max-age=300", last_response.headers["cache-control"])
  end

  test "a document's image by its relative src: the path it resolves to is served" do
    get "/admin/docs/#{RESEARCH}"

    assert_predicate(last_response, :ok?)
    src = last_response.body[/<img src="([^"]+)" alt="dot"/, 1]
    assert_equal("acme-k3q7-build-the-one.research/dot.png", src)

    get URI.join("http://example.org/admin/docs/#{RESEARCH}", src).path
    assert_predicate(last_response, :ok?)
    assert_equal(dot, last_response.body.b)
  end

  test "an SVG runs nothing, shown or opened alone" do
    get "/admin/docs/#{SVG}"

    assert_predicate(last_response, :ok?)
    assert_equal("image/svg+xml", last_response.content_type)
    assert_equal(DsmUi::SVG_POLICY, last_response.headers["content-security-policy"])
  end

  test "what dsm refuses is a 404; a file of no image type, or a path that leaves the store, is no route" do
    get "/admin/docs/items/acme-k3q7-build-the-one.research/nope.png"
    assert_equal(404, last_response.status)
    assert_has(reads, ["dsm.attachment.show", { "path" => "items/acme-k3q7-build-the-one.research/nope.png",
                                                "store" => repo }])

    reads.clear
    get "/admin/docs/items/acme-k3q7-build-the-one.research/notes.txt"
    assert_equal(404, last_response.status)
    get "/admin/docs/../outside.png"
    assert_equal(404, last_response.status)
    get "/admin/docs/.anfs/hidden.png"
    assert_equal(404, last_response.status)
    refute(reads.any? { it.first == "dsm.attachment.show" }, reads.inspect)
  end
end
