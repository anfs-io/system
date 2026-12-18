# frozen_string_literal: true

require_relative "spec_helper"

# A long list sorts on the server, by the header clicked (anfs-6vcb): Anfs::Sort over the whole list,
# then Anfs::Pager; Views::SortHead (a link, aria-sort, an arrow) and Views::SortSelect (the phone's).
RSpec.describe "sorting on the server" do
  include Rack::Test::Methods

  def column(key, type = nil) = Anfs::Sort::Column.new(key:, label: key.capitalize, type:, value: ->(row) { row[key] })

  def sorted(rows, key, dir = nil, type: nil)
    params = { "sort" => key, "dir" => dir }.compact
    Anfs::Sort.new([column(key, type)], params:).apply(rows).map { it[key] }
  end

  describe Anfs::Sort do
    it "sorts text without case and naturally, numbers, versions and times by type, blanks last either way" do
      rows = ["item10", "Item2", nil, "item1", "-"].map { { "x" => it } }
      expect(sorted(rows, "x")).to eq(["item1", "Item2", "item10", nil, "-"])
      expect(sorted(rows, "x", "desc")).to eq(["item10", "Item2", "item1", nil, "-"])

      expect(sorted(%w[10 9 100 -1].map { { "n" => it } }, "n", type: "number")).to eq(%w[-1 9 10 100])
      versions = %w[0.9.0 0.10.0 0.2.1 1.0.0 1.0.0-rc1].map { { "v" => it } }
      expect(sorted(versions, "v", type: "version")).to eq(%w[0.2.1 0.9.0 0.10.0 1.0.0-rc1 1.0.0])
      times = [Time.utc(2026, 1, 2), Time.utc(2025, 5, 1), Time.utc(2026, 12, 1)].map { { "t" => it } }
      expect(sorted(times, "t", "asc", type: "time").map(&:month)).to eq([5, 1, 12])
      expect(sorted(times, "t", type: "time").map(&:month)).to eq([12, 1, 5]) # a time: the newest first
    end

    it "tells a column's type from its values when it names none" do
      expect(Anfs::Sort.detect(%w[10 9 -])).to eq("number")
      expect(Anfs::Sort.detect(%w[0.10.0 0.9.0])).to eq("version")
      expect(Anfs::Sort.detect(%w[2026-12-16 2026-01-02])).to eq("time")
      expect(Anfs::Sort.detect(%w[a 1])).to eq("text")
    end

    it "keeps the order the rows came in for ties (the list's tie-break)" do
      rows = [{ "k" => "a", "i" => 1 }, { "k" => "b", "i" => 2 }, { "k" => "a", "i" => 3 }]
      expect(Anfs::Sort.new([column("k")], params: { "sort" => "k" }).apply(rows).map { it["i"] }).to eq([1, 3, 2])
      expect(Anfs::Sort.new([column("k")], params: { "sort" => "k", "dir" => "desc" }).apply(rows).map { it["i"] })
        .to eq([2, 1, 3])
    end

    it "reads only a declared column and direction; else the default, or the rows as given" do
      sort = Anfs::Sort.new([column("a")], params: { "sort" => "evil", "dir" => "sideways" })
      expect(sort).not_to be_chosen
      expect(sort.apply([3, 1])).to eq([3, 1])
      expect(Anfs::Sort.new([column("a")], params: { "sort" => "a", "dir" => "x" }).dir).to eq("asc")
      expect(Anfs::Sort.new([column("t", "time")], params: { "sort" => "t" }).dir).to eq("desc") # newest first
      defaulted = Anfs::Sort.new([column("a")], params: {}, default: %w[a desc])
      expect([defaulted.key, defaulted.dir, defaulted.aria("a")]).to eq(%w[a desc descending])
    end

    it "links a header to its next direction, from page 1, every other param kept, the default left out" do
      sort = Anfs::Sort.new([column("a"), column("b")], params: { "sort" => "a" }, default: %w[b asc])
      params = { "q" => "x y", "sort" => "a", "page" => "3", "per" => "10" }
      expect(sort.href("/p", params, "a")).to eq("/p?q=x+y&per=10&sort=a&dir=desc")
      expect(sort.href("/p", params, "b")).to eq("/p?q=x+y&per=10") # b ascending is the default
      expect(sort.aria("a")).to eq("ascending")
      expect(sort.aria("b")).to be_nil
    end
  end

  describe "a kind's page, Events and Activity" do
    let(:rows) do
      ROWS.merge("packages" => (1..60).map do |n|
        { "package" => "stack/p#{n}", "status" => "installed", "version" => "0.#{n}.0", "categories" => [] }
      end)
    end
    let(:job) do
      lambda do |id, title, at|
        Anfs::Jobs::Job.new(id, "packages", title, "install", ["ppm", "install", title], "ok", 0, [], at)
      end
    end
    let(:jobs) do
      [job.call("aa01", "stack/b", Time.utc(2026, 12, 2)), job.call("aa02", "stack/a", Time.utc(2026, 12, 3)),
       job.call("aa03", "stack/c", Time.utc(2026, 12, 1))]
    end
    let(:app) do
      store = store_with(rows)
      jobs = instance_double(Anfs::Jobs, latest: {}, all: self.jobs)
      events = Anfs::EventLog.new.tap do |log|
        log.add({ "type" => "io.anfs.run.b", "subject" => "x", "time" => "2026-12-01T10:00:00Z" })
        log.add({ "type" => "io.anfs.run.a", "subject" => "y", "time" => "2026-12-02T10:00:00Z" })
      end
      Class.new(App) { opts.merge!(store:, jobs:, events:, bus_status: Anfs::BusStatus.new(log: ->(_) {})) }.app
    end

    before { header "Host", "localhost" }

    def body(path)
      get path
      last_response.body
    end

    def packages
      last_response.body.scan(%r{<tr data-filter-target="row"[^>]*><td>(?:<span[^>]*>)?stack/<wbr>(p\d+)}).flatten
    end

    it "sorts the whole list before paging: page 2 continues page 1, the version by version" do
      body("/packages?sort=version&dir=desc")
      expect(packages.first(3)).to eq(%w[p60 p59 p58])
      body("/packages?sort=version&dir=desc&page=2")
      expect(packages.first(3)).to eq(%w[p10 p9 p8])

      body("/packages?sort=version")
      expect(packages.first(3)).to eq(%w[p1 p2 p3]) # 0.2.0 after 0.1.0, 0.10.0 after 0.9.0
      body("/packages?sort=package&dir=asc&page=2")
      expect(packages.first(2)).to eq(%w[p51 p52]) # naturally: p2 before p10
    end

    it "makes each header a link to its next direction from page 1, the sorted one marked with aria-sort" do
      page = body("/packages?sort=version&page=2&q=stack")

      expect(page).to include('scope="col" aria-sort="ascending" data-sort-key="version"')
      expect(page).to include('href="/packages?q=stack&sort=version&dir=desc"',
                              'href="/packages?q=stack&sort=package&dir=asc"',
                              'href="/packages?q=stack&sort=status&dir=asc"')
      expect(page.scan("aria-sort=").size).to eq(1)
      expect(page).to include('scope="col"', "Sorted by Version, ascending: sort descending")
    end

    it "keeps the order in the pager's links, the filter's, the event stream's and an action's back" do
      page = body("/packages?sort=version&dir=desc&q=stack")

      expect(page).to include('href="/packages?sort=version&dir=desc&q=stack&page=2"')
      expect(page).to match(%r{<turbo-stream-source src="/stream\?show=packages&q=stack&sort=version&dir=desc"})
    end

    it "offers the same choice on a phone: the column and the order, the page's other params kept but the page" do
      page = body("/packages?sort=version&dir=desc&q=stack&page=2")
      form = page[%r{<div class="sort-select.*?</form>}m]

      expect(form).to include('<form method="get" action="/packages"', 'data-controller="sort-form"',
                              'data-action="change->sort-form#submit"', '<input type="hidden" name="q" value="stack">',
                              '<option value="version" selected>Version</option>', '<option value="desc" selected>',
                              '<option value="">Default order</option>', "<noscript>")
      expect(form).not_to include('name="page"')
    end

    context "with a grouped kind" do
      let(:rows) do
        ROWS.merge("packages" => [{ "package" => "core/b", "status" => "installed", "version" => "1.0.0" },
                                  { "package" => "stack/z", "status" => "installed", "version" => "0.1.0" },
                                  { "package" => "core/a", "status" => "installed", "version" => "2.0.0" },
                                  { "package" => "stack/y", "status" => "installed", "version" => "0.2.0" }])
      end

      it "sorts within its groups, the groups in their order" do
        page = body("/packages?sort=package&dir=desc")

        expect(page.scan(%r{<td>(?:<span[^>]*>)?(\w+)/<wbr>(\w)}).map(&:join)).to eq(%w[coreb corea stackz stacky])
      end
    end

    it "sorts Activity and Events on the server, the newest first by default" do
      expect(body("/commands").scan(%r{href="/commands/(\w+)"><time}).flatten).to eq(%w[aa01 aa02 aa03]) # as listed
      expect(body("/commands?sort=started").scan(%r{href="/commands/(\w+)[?"]}).flatten.uniq).to eq(%w[aa02 aa01 aa03])
      expect(body("/commands?sort=command&dir=asc").scan(%r{href="/commands/(\w+)[?"]}).flatten.uniq)
        .to eq(%w[aa02 aa01 aa03])
      expect(last_response.body).to include('aria-sort="ascending" data-sort-key="command"')

      types = ->(path) { body(path)[%r{<tbody.*</tbody>}m].scan(/title="(run\.\w)"/).flatten }
      expect(types.call("/events")).to eq(%w[run.a run.b]) # the newest first, as the log keeps them
      expect(types.call("/events?sort=type&dir=desc")).to eq(%w[run.b run.a])
      expect(types.call("/events?sort=time&dir=asc")).to eq(%w[run.b run.a])
    end
  end
end
