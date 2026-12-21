# frozen_string_literal: true

require "test_helper"

class PagerTest < UiTest
  def pager(count, **params) = Anfs::Pager.new((1..count).to_a, path: "/x", params: params.transform_keys(&:to_s))

  test "takes a page of the rows, 50 by default, and says where it is" do
    page = pager(120, page: "2")

    assert_equal (51..100).to_a, page.rows
    assert_equal [2, 3, 120, 51, 100, 1, 3], [page.page, page.pages, page.count, page.from, page.to, page.previous,
                                              page.next]
    assert page.paged?
  end

  test "keeps the page's other params in its links, page 1 and the default per left out" do
    page = pager(120, page: "2", q: "a b", show: "packages")

    assert_equal "/x?q=a+b", page.url(1)
    assert_equal "/x?q=a+b&page=3", page.url(3)
    assert_equal({}, page.kept)
  end

  test "takes ?per= within 1 to 200, and keeps it in links and forms" do
    assert_equal 10, pager(500, per: "10").rows.size
    assert_equal "/x?page=2&per=10", pager(500, per: "10").url(2)
    assert_equal({ "per" => "10" }, pager(500, per: "10").kept)
    assert_equal 200, pager(500, per: "1000").per
    assert_equal 50, pager(500, per: "0").per
    assert_equal 50, pager(500, per: "many").per
  end

  test "makes a nonsense page the first, and one past the last an empty page" do
    assert_equal 1, pager(120, page: "x").page
    beyond = pager(120, page: "9")
    assert_equal [], beyond.rows
    assert beyond.out_of_range?
    assert_equal "/x?page=3", beyond.url(beyond.pages)
  end

  test "numbers the pages as pagy's series: the first, the last, the current's neighbours, gaps between" do
    assert_equal [1, :gap, 9, "10", 11, :gap, 20], pager(1000, page: "10").series
    assert_equal ["1", 2, 3], pager(120).series
    refute pager(3).paged?
  end
end

class PagerViewTest < UiTest
  def html(count, link: {}, **params)
    pager = Anfs::Pager.new((1..count).to_a, path: "/x", params: params.transform_keys(&:to_s))
    Views::Pager.new(pager:, noun: "packages", link:).call
  end

  test "says the range, then Previous, the numbers and Next as ruby_ui's Pagination" do
    page = html(1000, page: "10", q: "ruby")

    assert_has page, 'role="navigation"', '<p class="pager-range', "451–500 of 1000 packages"
    assert_match(%r{href="/x\?q=ruby&page=9"[^>]*rel="prev"}, page)
    assert_match(%r{href="/x\?q=ruby&page=11"[^>]*rel="next"}, page)
    assert_has page, 'aria-labelledby="pager-pages"', '<span id="pager-pages" class="sr-only">Pages</span>',
               'aria-current="page"', 'aria-label="Page 10, current"', 'aria-label="Page 20"',
               "…", "Page 10 of 20" # a gap; the phone's words
  end

  test "has 44px targets on touch and [ ] as Previous and Next" do
    page = html(120, page: "2")

    assert_has page, "pointer-coarse:h-11 pointer-coarse:min-w-11",
               'data-key="[" data-key-label="Previous page"', 'data-key="]" data-key-label="Next page"'
  end

  test "disables Previous on the first page and Next on the last" do
    assert_match(/<span class="[^"]*pointer-events-none[^"]*" aria-disabled="true">.*Previous/m, html(120))
    assert_match(/aria-disabled="true">.*Next/m, html(120, page: "3"))
  end

  test "puts a plugin's Turbo frame on every link" do
    assert_equal 4, html(120, link: { turbo_frame: "items-page" }).scan('data-turbo-frame="items-page"').size
  end

  test "draws nothing for a list that fits one page, and the way back from a page past the last" do
    assert_equal "", html(50)
    assert_has html(120, page: "7"), "There is no page 7", 'href="/x?page=3"', "the last (120 packages)"
  end
end
