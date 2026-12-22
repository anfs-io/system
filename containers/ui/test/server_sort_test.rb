# frozen_string_literal: true

require "test_helper"

# A long list sorts on the server, by the header clicked (anfs-6vcb): Anfs::Sort over the whole list,
# then Anfs::Pager; Views::SortHead (a link, aria-sort, an arrow) and Views::SortSelect (the phone's).
class SortOnTheServerTest < UiTest
  def column(key, type = nil) = Anfs::Sort::Column.new(key:, label: key.capitalize, type:, value: ->(row) { row[key] })

  def sorted(rows, key, dir = nil, type: nil)
    params = { "sort" => key, "dir" => dir }.compact
    Anfs::Sort.new([column(key, type)], params:).apply(rows).map { it[key] }
  end

  test "sorts text without case and naturally, numbers, versions and times by type, blanks last either way" do
    rows = ["item10", "Item2", nil, "item1", "-"].map { { "x" => it } }
    assert_equal ["item1", "Item2", "item10", nil, "-"], sorted(rows, "x")
    assert_equal ["item10", "Item2", "item1", nil, "-"], sorted(rows, "x", "desc")

    assert_equal %w[-1 9 10 100], sorted(%w[10 9 100 -1].map { { "n" => it } }, "n", type: "number")
    versions = %w[0.9.0 0.10.0 0.2.1 1.0.0 1.0.0-rc1].map { { "v" => it } }
    assert_equal %w[0.2.1 0.9.0 0.10.0 1.0.0-rc1 1.0.0], sorted(versions, "v", type: "version")
    times = [Time.utc(2026, 1, 2), Time.utc(2025, 5, 1), Time.utc(2026, 12, 1)].map { { "t" => it } }
    assert_equal [5, 1, 12], sorted(times, "t", "asc", type: "time").map(&:month)
    assert_equal [12, 1, 5], sorted(times, "t", type: "time").map(&:month) # a time: the newest first
  end

  test "tells a column's type from its values when it names none" do
    assert_equal "number", Anfs::Sort.detect(%w[10 9 -])
    assert_equal "version", Anfs::Sort.detect(%w[0.10.0 0.9.0])
    assert_equal "time", Anfs::Sort.detect(%w[2026-12-16 2026-01-02])
    assert_equal "text", Anfs::Sort.detect(%w[a 1])
  end

  test "keeps the order the rows came in for ties (the list's tie-break)" do
    rows = [{ "k" => "a", "i" => 1 }, { "k" => "b", "i" => 2 }, { "k" => "a", "i" => 3 }]
    assert_equal([1, 3, 2], Anfs::Sort.new([column("k")], params: { "sort" => "k" }).apply(rows).map { it["i"] })
    assert_equal([2, 1, 3],
                 Anfs::Sort.new([column("k")], params: { "sort" => "k", "dir" => "desc" }).apply(rows).map { it["i"] })
  end

  test "reads only a declared column and direction; else the default, or the rows as given" do
    sort = Anfs::Sort.new([column("a")], params: { "sort" => "evil", "dir" => "sideways" })
    refute sort.chosen?
    assert_equal [3, 1], sort.apply([3, 1])
    assert_equal "asc", Anfs::Sort.new([column("a")], params: { "sort" => "a", "dir" => "x" }).dir
    assert_equal "desc", Anfs::Sort.new([column("t", "time")], params: { "sort" => "t" }).dir # newest first
    defaulted = Anfs::Sort.new([column("a")], params: {}, default: %w[a desc])
    assert_equal %w[a desc descending], [defaulted.key, defaulted.dir, defaulted.aria("a")]
  end

  test "links a header to its next direction, from page 1, every other param kept, the default left out" do
    sort = Anfs::Sort.new([column("a"), column("b")], params: { "sort" => "a" }, default: %w[b asc])
    params = { "q" => "x y", "sort" => "a", "page" => "3", "per" => "10" }
    assert_equal "/p?q=x+y&per=10&sort=a&dir=desc", sort.href("/p", params, "a")
    assert_equal "/p?q=x+y&per=10", sort.href("/p", params, "b") # b ascending is the default
    assert_equal "ascending", sort.aria("a")
    assert_nil sort.aria("b")
  end
end

# a kind's page, Events and Activity, from the rows a test gives
class SortedPages < AppTest
  def rows
    ROWS.merge("packages" => (1..60).map do |n|
      { "package" => "anfs/p#{n}", "status" => "installed", "version" => "0.#{n}.0", "categories" => [] }
    end)
  end

  def job(id, title, at)
    Anfs::Jobs::Job.new(id, "packages", title, "install", ["ppm", "install", title], "ok", 0, [],
                        at)
  end

  def setup = header("Host", "localhost")

  def app
    store = store_with(rows)
    jobs = FakeJobs.new(all: [job("aa01", "acme/b", Time.utc(2026, 12, 2)),
                              job("aa02", "acme/a", Time.utc(2026, 12, 3)),
                              job("aa03", "anfs/c", Time.utc(2026, 12, 1))])
    events = Anfs::EventLog.new.tap do |log|
      log.add({ "type" => "io.anfs.run.b", "subject" => "x", "time" => "2026-12-01T10:00:00Z" })
      log.add({ "type" => "io.anfs.run.a", "subject" => "y", "time" => "2026-12-02T10:00:00Z" })
    end
    @app ||= Class.new(App) { opts.merge!(store:, jobs:, events:, bus_status: Anfs::BusStatus.new(log: ->(_) {})) }.app
  end

  def body(path)
    get path
    last_response.body
  end

  def packages
    last_response.body.scan(%r{<tr data-filter-target="row"[^>]*><td>(?:<span[^>]*>)?anfs/<wbr>(p\d+)}).flatten
  end
end

class SortedPagesTest < SortedPages
  test "sorts the whole list before paging: page 2 continues page 1, the version by version" do
    body("/admin/packages?sort=version&dir=desc")
    assert_equal %w[p60 p59 p58], packages.first(3)
    body("/admin/packages?sort=version&dir=desc&page=2")
    assert_equal %w[p10 p9 p8], packages.first(3)

    body("/admin/packages?sort=version")
    assert_equal %w[p1 p2 p3], packages.first(3) # 0.2.0 after 0.1.0, 0.10.0 after 0.9.0
    body("/admin/packages?sort=package&dir=asc&page=2")
    assert_equal %w[p51 p52], packages.first(2) # naturally: p2 before p10
  end

  test "makes each header a link to its next direction from page 1, the sorted one marked with aria-sort" do
    page = body("/admin/packages?sort=version&page=2&q=anfs")

    assert_has page, 'scope="col" aria-sort="ascending" data-sort-key="version"',
               'href="/admin/packages?q=anfs&sort=version&dir=desc"',
               'href="/admin/packages?q=anfs&sort=package&dir=asc"',
               'href="/admin/packages?q=anfs&sort=status&dir=asc"'
    assert_equal 1, page.scan("aria-sort=").size
    assert_has page, 'scope="col"', "Sorted by Version, ascending: sort descending"
  end

  test "keeps the order in the pager's links, the filter's, the page updates' and an action's back" do
    page = body("/admin/packages?sort=version&dir=desc&q=anfs")

    assert_includes page, 'href="/admin/packages?sort=version&dir=desc&q=anfs&page=2"'
    assert_match(%r{<turbo-stream-source src="/updates\?show=packages&q=anfs&sort=version&dir=desc"}, page)
  end

  test "offers the same choice on a phone: the column and the order, the page's other params kept but the page" do
    page = body("/admin/packages?sort=version&dir=desc&q=anfs&page=2")
    form = page[%r{<div class="sort-select.*?</form>}m]

    assert_has form, '<form method="get" action="/admin/packages"', 'data-controller="sort-form"',
               'data-action="change->sort-form#submit"', '<input type="hidden" name="q" value="anfs">',
               '<option value="version" selected>Version</option>', '<option value="desc" selected>',
               '<option value="">Default order</option>', "<noscript>"
    refute_has form, 'name="page"'
  end

  test "sorts Events on the server, the newest first by default" do
    types = ->(path) { body(path)[%r{<tbody.*</tbody>}m].scan(/title="(run\.\w)"/).flatten }
    assert_equal %w[run.a run.b], types.call("/admin/events") # the newest first, as the log keeps them
    assert_equal %w[run.b run.a], types.call("/admin/events?sort=type&dir=desc")
    assert_equal %w[run.b run.a], types.call("/admin/events?sort=time&dir=asc")
  end
end

class SortedGroupedPageTest < SortedPages
  def rows
    ROWS.merge("packages" => [{ "package" => "acme/b", "status" => "installed", "version" => "1.0.0" },
                              { "package" => "anfs/z", "status" => "installed", "version" => "0.1.0" },
                              { "package" => "acme/a", "status" => "installed", "version" => "2.0.0" },
                              { "package" => "anfs/y", "status" => "installed", "version" => "0.2.0" }])
  end

  test "sorts within its groups, the groups in their order" do
    page = body("/admin/packages?sort=package&dir=desc")

    assert_equal %w[acmeb acmea anfsz anfsy], page.scan(%r{<td>(?:<span[^>]*>)?(\w+)/<wbr>(\w)}).map(&:join)
  end
end
