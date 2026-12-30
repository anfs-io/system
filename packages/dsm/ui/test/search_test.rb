# frozen_string_literal: true

# Search (anfs-yntw1, anfs-hw0r8): dsm search over the store and those above it, a tab of the
# Documents pages and the top bar's box (/admin/docs/search; a tab of Items until anfs-rp3dk), each
# row linked to its page in its own store: an item's and a unit's are wim's plugin's, by their
# paths. Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

# dsm search: what every test below shares
class DsmSearchTest < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def reads = (@reads ||= [])

  def body = last_response.body

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      DsmUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      DsmUi::WSM_SPACES => [],
      # paged (--limit): dsm search's page, {rows, next_cursor} (anfs-2osq0)
      ["dsm.search", { "word" => ["ui"], "store" => repo, "limit" => "200" }] =>
        { "rows" => found, "next_cursor" => "ab" }
    }
  end

  def found
    @found ||=
      [{ "ref" => "anfs-skck", "type" => "item", "store" => "anfs", "snippet" => "A Linear-style «ui» over items",
         "title" => "A Linear-style ui", "kind" => "plan", "state" => "ready", "unit" => "dsm" },
       { "ref" => "notes/ui.md", "type" => "doc", "store" => "anfs", "snippet" => "The «ui» <b>notes</b>",
         "title" => "Ui notes", "kind" => "note" },
       { "ref" => "anfs-skck#Q1", "type" => "qa", "store" => "anfs", "snippet" => "Which «ui»?",
         "title" => "Which ui?" },
       { "ref" => "core@abc1234", "type" => "commit", "store" => "anfs", "snippet" => "ui 0.31: the «ui» search",
         "title" => "ui 0.31: the ui search", "state" => "merged" }]
  end

  def rows_found = body.scan(/<tr class="search-row[^"]*"([^>]*)>/).flatten

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end

  test "is a tab of Documents and the top bar's box: what to type, before any word" do
    get "/admin/docs/search"

    assert_predicate(last_response, :ok?)
    assert_has(body, "Type words to look for", '<form action="/admin/docs/search" method="get" role="search"')
    assert_match(%r{<a href="/admin/docs/search"[^>]*aria-current="page"}, body)
    refute_includes(reads.map(&:first), "dsm.search")
  end

  test "answers Search or jump to's frame: the results by kind, each a link, then All results (elk Q12)" do
    header "Turbo-Frame", "jump"
    get "/admin/docs/search", q: "ui"

    assert_match(/\A<turbo-frame id="jump">/, body)
    refute_has(body, "<html", "search-row")
    assert_equal(%w[Items Documents Questions], body.scan(%r{<p class="caption">([^<]+)</p>}).flatten)
    assert_has(body, '<a href="/admin/items/anfs-skck" class="jump-row" data-jump-row="">',
               '<a href="/admin/docs/notes/ui.md" class="jump-row"', 'href="/admin/items/anfs-skck#qa-Q1"',
               '<a href="/admin/docs/search?q=ui" class="jump-row jump-all" data-jump-row="">All results for “ui”</a>')
    refute_has(body, "core@abc1234") # a commit has no page
  end

  test "lists what dsm found, in its order, each linked to its page, what matched marked, the text escaped" do
    get "/admin/docs/search", q: "ui"

    assert_has(reads, ["dsm.search", { "word" => ["ui"], "store" => repo, "limit" => "200" }])
    assert_equal(4, rows_found.size)
    assert_has(body, 'data-href="/admin/items/anfs-skck"', 'data-href="/admin/docs/notes/ui.md"',
               'data-href="/admin/items/anfs-skck#qa-Q1"')
    assert_has(body, '<mark class="rounded-sm bg-warning/30 px-0.5 text-foreground">ui</mark>',
               "The <mark", "&lt;b&gt;notes&lt;/b&gt;")
    refute_has(rows_found.last, "data-href") # a commit has no page
    assert_has(body, "4 results")
    # a facet of what it found; Store only when there are two
    aside = body[%r{<aside id="search-filters".*?</aside>}m]
    assert_has(aside, 'name="q" value="ui"', ">Type<")
    refute_has(aside, ">Store<")
  end

  test "narrows by a facet, keeping the words; Clear keeps them too" do
    get "/admin/docs/search", q: "ui", type: "item,doc"

    assert_equal(2, rows_found.size)
    assert_has(body, 'href="/admin/docs/search?q=ui"')
  end

  test "passes no word that looks like an option, and says what dsm said when it fails" do
    get "/admin/docs/search", q: "--json ui -x"
    assert_has(reads, ["dsm.search", { "word" => ["ui"], "store" => repo, "limit" => "200" }])

    fixtures[["dsm.search", { "word" => ["bad"], "store" => repo, "limit" => "200" }]] = { "exit" => 64,
                                                                                          "error" => "dsm: bad" }
    get "/admin/docs/search", q: "bad"
    assert_has(body, "dsm: bad")
  end
end
