# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe Anfs::Pager do
  def pager(count, **params) = described_class.new((1..count).to_a, path: "/x", params: params.transform_keys(&:to_s))

  it "takes a page of the rows, 50 by default, and says where it is" do
    page = pager(120, page: "2")

    expect(page.rows).to eq((51..100).to_a)
    expect([page.page, page.pages, page.count, page.from, page.to, page.previous, page.next])
      .to eq([2, 3, 120, 51, 100, 1, 3])
    expect(page).to be_paged
  end

  it "keeps the page's other params in its links, page 1 and the default per left out" do
    page = pager(120, page: "2", q: "a b", show: "packages")

    expect(page.url(1)).to eq("/x?q=a+b")
    expect(page.url(3)).to eq("/x?q=a+b&page=3")
    expect(page.kept).to eq({})
  end

  it "takes ?per= within 1 to 200, and keeps it in links and forms" do
    expect(pager(500, per: "10").rows.size).to eq(10)
    expect(pager(500, per: "10").url(2)).to eq("/x?page=2&per=10")
    expect(pager(500, per: "10").kept).to eq("per" => "10")
    expect(pager(500, per: "1000").per).to eq(200)
    expect(pager(500, per: "0").per).to eq(50)
    expect(pager(500, per: "many").per).to eq(50)
  end

  it "makes a nonsense page the first, and one past the last an empty page" do
    expect(pager(120, page: "x").page).to eq(1)
    beyond = pager(120, page: "9")
    expect(beyond.rows).to eq([])
    expect(beyond).to be_out_of_range
    expect(beyond.url(beyond.pages)).to eq("/x?page=3")
  end

  it "numbers the pages as pagy's series: the first, the last, the current's neighbours, gaps between" do
    expect(pager(1000, page: "10").series).to eq([1, :gap, 9, "10", 11, :gap, 20])
    expect(pager(120).series).to eq(["1", 2, 3])
    expect(pager(3)).not_to be_paged
  end
end

RSpec.describe Views::Pager do
  def html(count, link: {}, **params)
    pager = Anfs::Pager.new((1..count).to_a, path: "/x", params: params.transform_keys(&:to_s))
    described_class.new(pager:, noun: "packages", link:).call
  end

  it "says the range, then Previous, the numbers and Next as ruby_ui's Pagination" do
    page = html(1000, page: "10", q: "ruby")

    expect(page).to include('role="navigation"', '<p class="pager-range', "451–500 of 1000 packages")
    expect(page).to match(%r{href="/x\?q=ruby&page=9"[^>]*rel="prev"})
    expect(page).to match(%r{href="/x\?q=ruby&page=11"[^>]*rel="next"})
    expect(page).to include('aria-labelledby="pager-pages"', '<span id="pager-pages" class="sr-only">Pages</span>')
    expect(page).to include('aria-current="page"', 'aria-label="Page 10, current"', 'aria-label="Page 20"')
    expect(page).to include("…", "Page 10 of 20") # a gap; the phone's words
  end

  it "has 44px targets on touch and [ ] as Previous and Next" do
    page = html(120, page: "2")

    expect(page).to include("pointer-coarse:h-11 pointer-coarse:min-w-11")
    expect(page).to include('data-key="[" data-key-label="Previous page"', 'data-key="]" data-key-label="Next page"')
  end

  it "disables Previous on the first page and Next on the last" do
    expect(html(120)).to match(/<span class="[^"]*pointer-events-none[^"]*" aria-disabled="true">.*Previous/m)
    expect(html(120, page: "3")).to match(/aria-disabled="true">.*Next/m)
  end

  it "puts a plugin's Turbo frame on every link" do
    expect(html(120, link: { turbo_frame: "items-page" }).scan('data-turbo-frame="items-page"').size).to eq(4)
  end

  it "draws nothing for a list that fits one page, and the way back from a page past the last" do
    expect(html(50)).to eq("")
    expect(html(120, page: "7")).to include("There is no page 7", 'href="/x?page=3"', "the last (120 packages)")
  end
end
