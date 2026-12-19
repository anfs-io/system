# frozen_string_literal: true

require_relative "spec_helper"

# The rail's menu (anfs-nqwgb 2): its sections, a plugin's entries where they say, their trees
RSpec.describe Views::Rail::Menu do
  def plugin(name = "items", label: "Items", &)
    Anfs::Plugin.new(name, label:, dir: Dir.mktmpdir, cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir)).tap do |p|
      p.instance_eval(&)
    end
  end

  def menu(*plugins, path: "/", show: "overview")
    described_class.new(nav: Views::PluginNav.new(plugins:, path:), show:)
  end

  def labels(section) = section.entries.map(&:label)

  let(:chorus) do
    plugin do
      nav "Items", "/items", section: :work, icon: :work do
        nav "Board", "/items/board"
        nav "Waiting on you", "/items/waiting", count: -> { 3 }
      end
      nav "Documents", "/docs", section: :work, icon: :docs do
        nav "Decisions", "/docs/decisions"
      end
    end
  end

  it "has Home, then Work (Spaces, then the plugins'), Toolkit's other kinds in their order, and Observe" do
    sections = menu(chorus).sections

    expect(sections.map(&:label)).to eq(%w[Work Toolkit Observe])
    expect(labels(sections[0])).to eq(%w[Spaces Items Documents])
    expect(labels(sections[1])).to eq(%w[Packages Containers Images Machines Sources Stacks Repositories Skills])
    expect(labels(sections[2])).to eq(%w[Events System])
  end

  it "nests a nav's block as its children, any depth, and keeps every nav for the counts and the home" do
    expect(chorus.entries.map(&:label)).to eq(%w[Items Documents])
    expect(chorus.navs.map(&:label)).to eq(["Items", "Board", "Waiting on you", "Documents", "Decisions"])
    expect(chorus.home).to eq("/items")
    expect(Views::PluginNav.new(plugins: [chorus]).count).to eq(3)

    items = menu(chorus).sections.first.entries.find { it.label == "Items" }
    expect(items.children.map(&:label)).to eq(["Board", "Waiting on you"])
    expect(items.total).to eq(3)
  end

  it "marks the deepest entry the path is at or under, and the entries above it as its branch" do
    m = menu(chorus, path: "/docs/decisions/adr-1", show: "plugin:items")

    expect(m.current.label).to eq("Decisions")
    expect(m.branch.map(&:label)).to eq(["Documents"])
    expect(menu(chorus, path: "/items/anfs-abcd").current.label).to eq("Items")
    expect(menu(chorus, path: "/").current.label).to eq("Home")
  end

  it "falls back on the page's show: a plugin's other branch is its first entry, a command's page Events" do
    expect(menu(chorus, path: "/units/ui", show: "plugin:items").current.label).to eq("Items")
    expect(menu(chorus, path: "/commands/12", show: "job:12").current.label).to eq("Events")
  end

  it "puts a plugin's own section after Toolkit, and its Toolkit or Observe entries in those" do
    cim = plugin("cim", label: "cim") do
      nav "Clusters", "/clusters", section: :toolkit, icon: :hosts do
        nav "Networks", "/clusters/networks" do
          nav "Hosts", "/clusters/networks/hosts"
        end
      end
      nav "Billing", "/billing", section: :money
    end
    sections = menu(chorus, cim, path: "/clusters/networks/hosts").sections

    expect(sections.map(&:label)).to eq(%w[Work Toolkit Money Observe])
    expect(labels(sections[1]).last).to eq("Clusters")
    m = menu(cim, path: "/clusters/networks/hosts")
    expect(m.current.label).to eq("Hosts")
    expect(m.branch.map(&:label)).to eq(%w[Clusters Networks])
  end

  it "reads a block's children when the page is drawn (Navs or Hashes), none when it fails" do
    hosts = plugin("hosts", label: "Hosts") do
      nav "Hosts", "/hosts", section: :observe, children: lambda {
        [{ label: "mini", path: "/hosts/mini", children: [{ label: "Packages", path: "/hosts/mini/packages" }] },
         Anfs::Plugin::Nav.new(label: "sapphire", path: "/hosts/sapphire")]
      }
      nav "Broken", "/broken", section: :observe, children: -> { raise "no bus" }
    end
    observe = menu(hosts).sections.last

    expect(labels(observe)).to eq(%w[Hosts Broken Events System])
    expect(observe.entries.first.children.map(&:label)).to eq(%w[mini sapphire])
    expect(observe.entries.first.children.first.children.map(&:label)).to eq(["Packages"])
    expect(observe.entries[1].children).to eq([])
  end

  it "keeps a plugin whose navs name no section one entry in Work, its other navs its children" do
    old = plugin("hello", label: "Hello") do
      nav "Hello", "/hello"
      nav "Waiting", "/hello/waiting", count: -> { 2 }
    end
    work = menu(old).sections.first

    expect(old).not_to be_sectioned
    expect(work.entries.map { [it.label, it.href, it.key] })
      .to eq([["Spaces", "/spaces", "spaces"], ["Hello", "/hello", "plugin:hello"]])
    expect(work.entries.last.children.map { [it.label, it.count] }).to eq([["Waiting", 2]])
  end
end

RSpec.describe Views::Rail do
  it "draws a tree's chevron and its list, shut unless the page is in it; no tree while the rail is narrow" do
    plugin = Anfs::Plugin.new("items", label: "Items", dir: Dir.mktmpdir, cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
    plugin.instance_eval do
      nav("Items", "/items", section: :work) { nav "Board", "/items/board" }
    end
    html = described_class.new(menu: Views::Rail::Menu.new(nav: Views::PluginNav.new(plugins: [plugin], path: "/"),
                                                           show: "overview")).call

    expect(html).to include('<button type="button" class="rail-twist" aria-expanded="false" ' \
                            'aria-controls="rail-tree-1" aria-label="Pages under Items" data-action="rail#twist">',
                            '<ul id="rail-tree-1" class="rail-list rail-children" hidden>',
                            '<a href="/items/board" class="rail-link" data-depth="1">')
    expect(html).to match(%r{<a href="/" class="rail-link" aria-current="page" title="Home" aria-label="Home"})
  end
end
