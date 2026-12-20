# frozen_string_literal: true

require_relative "spec_helper"

# A list page as the generic kind pages (/skills, /spaces) will declare one (anfs-8fdma)
module ListPageSpec
  class Filters < Anfs::Facets
    facet "status", "Status"
    sorts [Anfs::Sort::Column.new(key: "skill", label: "Skill", value: ->(row) { row["skill"] }),
           Anfs::Sort::Column.new(key: "status", label: "Status", value: ->(row) { row["status"] })]
  end

  class Sidebar < Views::FilterSidebar
    def initialize(filters:) = super(filters:, id: "skill-filters", path: "/skills", frame: "skills-page")

    private

    def hidden_fields
      not_fields
      order_fields
    end

    def sections
      search(value: filters.query, placeholder: "Search skills…")
      facet_list(Filters["status"], find: "Find a status…", find_over: 5)
    end
  end

  class Table < Views::ListTable
    COLUMNS = [Column.new(key: "skill", label: "Skill", width: "w-48"), Column.new(key: "status", label: "Status"),
               Column.new(key: "note", label: "Note", sort: false)].freeze

    def initialize(**) = super(name: "skills", noun: "skills", columns: COLUMNS, **)

    private

    def row(skill)
      tr(class: "skill-row") do
        td { skill["skill"] }
        td { skill["status"] }
        td { "" }
      end
    end
  end
end

RSpec.describe Views::ListPage do
  let(:rows) { (1..60).map { { "skill" => "skill#{it}", "status" => it.even? ? "ok" : "missing" } } }

  def html(query, summary: nil)
    filters = ListPageSpec::Filters.parse(query, rows)
    sidebar = ListPageSpec::Sidebar.new(filters:)
    params = Rack::Utils.parse_query(query)
    described_class.new(filters:, sidebar:, title: "Skills", noun: "skills", name: "skills", summary:).call do |page|
      page.render ListPageSpec::Table.new(filters:, sidebar:, params:)
    end
  end

  it "puts the title, the Filters button, the count and Clear in the header, above the sidebar and the list" do
    page = html("status=ok&sort=skill&dir=desc")
    head = page[%r{<div class="filter-head[^"]*"><header class="page-head skills-head">.*?</header></div>}m]

    expect(head).to include("<h1>Skills</h1>", 'class="skills-count', "30 of 60 skills", 'href="#skill-filters"')
    expect(head).to match(%r{<a href="/skills\?sort=skill&dir=desc" [^>]*class="skills-clear[^"]*">Clear the})
    expect(page).to include('class="filter-layout md:flex md:min-h-0 md:flex-col skills-layout"')
    expect(page[/<div class="filter-main.*/m]).not_to include("skills-count")
  end

  it "says the whole count and offers no Clear when no filter is in use; renders a summary slot" do
    page = html("", summary: -> { "<p>summary</p>" })

    expect(page).to include("60 skills").and include("&lt;p&gt;summary&lt;/p&gt;")
    expect(page).not_to include("skills-clear")
  end

  it "draws the sidebar's facet with its counts and the kept fields" do
    page = html("status=ok&not=status&per=20")
    sidebar = page[%r{<aside id="skill-filters".*?</aside>}m]

    expect(sidebar).to include('<input type="hidden" name="not" value="status">',
                               '<input type="hidden" name="per" value="20">', "Show only them")
    expect(sidebar).to match(/name="status" value="ok" checked .*?>30</m)
    expect(sidebar).not_to include("Find a status…") # two choices: no search of their own
  end

  it "sorts by a declared column's header, a plain header for the rest, and pages the rows" do
    page = html("sort=skill&dir=asc")

    expect(page).to include('aria-sort="ascending"', 'data-sort-key="status"', ">Note</th>")
    expect(page).to include('href="/skills?sort=skill&dir=desc"')
    expect(page.scan('class="skill-row"').size).to eq(50)
    expect(page).to include("1–50 of 60 skills", "skills-sort mb-2 block sm:hidden", 'class="filter-fold-line')
  end

  it "says nothing matches, with Clear and the fold arrow" do
    page = html("q=zzz")

    expect(page).to include('class="muted skills-none"', "No skill matches. ", 'class="filter-fold-line')
    expect(page).not_to include("<table")
  end

  # anfs-2zvbq
  describe "the search's × and the field a reload keeps" do
    def search(query) = html(query)[%r{<span class="relative block" data-controller="search-clear".*?</span>}m]
    def clear(query) = search(query)[/<button.*?<svg/m]

    it "renders the × hidden while the search is blank, shown when it has words" do
      expect(clear("")).to include("hidden")
      expect(clear("q=+")).to include("hidden")
      expect(clear("q=skill4")).not_to include("hidden")
      expect(clear("q=skill4")).to include('aria-label="Clear the search"', 'type="button"',
                                           'data-action="mousedown->search-clear#hold search-clear#clear"')
    end

    it "wraps the field so its input is heard, the field with an id and room for the ×" do
      field = search("q=skill4")

      expect(field).to include('data-action="input->search-clear#toggle"')
      input = field[/<input.*?<button/m]
      expect(input).to include('type="search"', 'name="q"', 'value="skill4"', 'id="skill-filters-q"', " pr-8 ")
    end

    it "sends the search from the form whose reload keeps it while it is typed in (facets#typed)" do
      form = html("")[/<form [^\n]*?class="filter-sidebar-form.*?<input/m]

      expect(form).to include("input->facets#typed", 'data-turbo-frame="skills-page"', 'data-turbo-action="advance"')
    end
  end
end
