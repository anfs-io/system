# frozen_string_literal: true

require "test_helper"

# A list page as the generic kind pages (/admin/skills, /spaces) will declare one (anfs-8fdma)
module ListPageFixtures
  class Filters < Anfs::Facets
    facet "status", "Status"
    sorts [Anfs::Sort::Column.new(key: "skill", label: "Skill", value: :skill.to_proc),
           Anfs::Sort::Column.new(key: "status", label: "Status", value: :status.to_proc)]
  end

  class Sidebar < Views::FilterSidebar
    def initialize(filters:) = super(filters:, id: "skill-filters", path: "/admin/skills", frame: "skills-page")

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
        td { skill.skill }
        td { skill.status }
        td { "" }
      end
    end
  end
end

class ListPageTest < UiTest
  Row = Data.define(:skill, :status)
  ROWS60 = (1..60).map { Row.new(skill: "skill#{it}", status: it.even? ? "ok" : "missing") }.freeze

  def html(query, summary: nil)
    filters = ListPageFixtures::Filters.parse(query, ROWS60)
    sidebar = ListPageFixtures::Sidebar.new(filters:)
    params = Rack::Utils.parse_query(query)
    Views::ListPage.new(filters:, sidebar:, title: "Skills", noun: "skills", name: "skills", summary:).call do |page|
      page.render ListPageFixtures::Table.new(filters:, sidebar:, params:)
    end
  end

  test "puts the title, the Filters button, the count and Clear in the header, above the sidebar and the list" do
    page = html("status=ok&sort=skill&dir=desc")
    head = page[%r{<div class="filter-head[^"]*"><header class="page-head skills-head">.*?</header></div>}m]

    assert_has head, "<h1>Skills</h1>", 'class="skills-count', "30 of 60 skills", 'href="#skill-filters"'
    assert_match(%r{<a href="/admin/skills\?sort=skill&dir=desc" [^>]*class="skills-clear[^"]*">Clear the}, head)
    assert_includes page, 'class="filter-layout md:flex md:min-h-0 md:flex-col skills-layout"'
    refute_has page[/<div class="filter-main.*/m], "skills-count"
  end

  test "says the whole count and offers no Clear when no filter is in use; renders a summary slot" do
    page = html("", summary: -> { "<p>summary</p>" })

    assert_has page, "60 skills", "&lt;p&gt;summary&lt;/p&gt;"
    refute_has page, "skills-clear"
  end

  test "draws the sidebar's facet with its counts and the kept fields" do
    page = html("status=ok&not=status&per=20")
    sidebar = page[%r{<aside id="skill-filters".*?</aside>}m]

    assert_has sidebar, '<input type="hidden" name="not" value="status">',
               '<input type="hidden" name="per" value="20">', "Show only them"
    assert_match(/name="status" value="ok" checked .*?>30</m, sidebar)
    refute_has sidebar, "Find a status…" # two choices: no search of their own
  end

  test "sorts by a declared column's header, a plain header for the rest, and pages the rows" do
    page = html("sort=skill&dir=asc")

    assert_has page, 'aria-sort="ascending"', 'data-sort-key="status"', ">Note</th>",
               'href="/admin/skills?sort=skill&dir=desc"'
    assert_equal 50, page.scan('class="skill-row"').size
    assert_has page, "1–50 of 60 skills", "skills-sort mb-2 block sm:hidden", 'class="filter-fold-line'
  end

  test "says nothing matches, with Clear and the fold arrow" do
    page = html("q=zzz")

    assert_has page, 'data-slot="empty"', " skills-none\"", "No skill matches.", "A filter hides the rest.",
               "Clear the filters", 'class="filter-fold-line'
    refute_has page, "<table"
  end

  # anfs-2zvbq: the search's × and the field a reload keeps
  def search(query) = html(query)[%r{<span class="relative block" data-controller="search-clear".*?</span>}m]
  def clear(query) = search(query)[/<button.*?<svg/m]

  test "the search's × renders hidden while the search is blank, shown when it has words" do
    assert_includes clear(""), "hidden"
    assert_includes clear("q=+"), "hidden"
    refute_includes clear("q=skill4"), "hidden"
    assert_has clear("q=skill4"), 'aria-label="Clear the search"', 'type="button"',
               'data-action="mousedown->search-clear#hold search-clear#clear"'
  end

  test "the search wraps the field so its input is heard, the field with an id and room for the ×" do
    field = search("q=skill4")

    assert_includes field, 'data-action="input->search-clear#toggle"'
    input = field[/<input.*?<button/m]
    assert_has input, 'type="search"', 'name="q"', 'value="skill4"', 'id="skill-filters-q"', " pr-8 "
  end

  test "the search is sent from the form whose reload keeps it while it is typed in (facets#typed)" do
    form = html("")[/<form [^\n]*?class="filter-sidebar-form.*?<input/m]

    assert_has form, "input->facets#typed", 'data-turbo-frame="skills-page"', 'data-turbo-action="advance"'
  end
end
