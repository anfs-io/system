# frozen_string_literal: true

require "test_helper"

# The rail's menu (anfs-nqwgb 2): its sections, a plugin's entries where they say, their trees
class RailMenuTest < UiTest
  def plugin(name = "items", label: "Items", &)
    Anfs::Plugin.new(name, label:, dir: Dir.mktmpdir, rpc: NO_TOOLS).tap { it.instance_eval(&) }
  end

  def menu(*plugins, path: "/", show: "overview")
    Views::AnfsMenu.new(nav: Views::PluginNav.new(plugins:, path:), show:)
  end

  def labels(section) = section.entries.map(&:label)

  def records
    @records ||= plugin do
      nav "Items", "/items", section: :work, icon: :work do
        nav "Board", "/items/board"
        nav "Waiting on you", "/items/waiting", count: -> { 3 }
      end
      nav "Documents", "/docs", section: :work, icon: :docs do
        nav "Decisions", "/docs/decisions"
      end
    end
  end

  test "has Home, then Work (Spaces, then the plugins'), Toolkit's other kinds in their order, and Observe" do
    sections = menu(records).sections

    assert_equal %w[Work Toolkit Observe], sections.map(&:label)
    assert_equal %w[Spaces Items Documents], labels(sections[0])
    assert_equal %w[Packages Containers Images Machines Sources Stacks Repositories Skills], labels(sections[1])
    assert_equal %w[Events Notifications Telemetry], labels(sections[2])
  end

  test "nests a nav's block as its children, any depth, and keeps every nav for the counts and the home" do
    assert_equal %w[Items Documents], records.entries.map(&:label)
    assert_equal ["Items", "Board", "Waiting on you", "Documents", "Decisions"], records.navs.map(&:label)
    assert_equal "/items", records.home
    assert_equal 3, Views::PluginNav.new(plugins: [records]).count

    items = menu(records).sections.first.entries.find { it.label == "Items" }
    assert_equal ["Board", "Waiting on you"], items.children.map(&:label)
    assert_equal 3, items.total
  end

  test "marks the deepest entry the path is at or under, and the entries above it as its branch" do
    m = menu(records, path: "/admin/docs/decisions/adr-1", show: "plugin:items")

    assert_equal "Decisions", m.current.label
    assert_equal ["Documents"], m.branch.map(&:label)
    assert_equal "Items", menu(records, path: "/admin/items/anfs-abcd").current.label
    assert_equal "Admin", menu(records, path: "/admin").current.label
  end

  test "falls back on the page's show: a plugin's other branch is its first entry, a command's page Events" do
    assert_equal "Items", menu(records, path: "/admin/units/ui", show: "plugin:items").current.label
    assert_equal "Events", menu(records, path: "/commands/12", show: "job:12").current.label
  end

  test "puts a plugin's own section after Toolkit, and its Toolkit or Observe entries in those" do
    acme = plugin("acme", label: "acme") do
      nav "Clusters", "/clusters", section: :toolkit, icon: :hosts do
        nav "Networks", "/clusters/networks" do
          nav "Hosts", "/clusters/networks/hosts"
        end
      end
      nav "Billing", "/billing", section: :money
    end
    sections = menu(records, acme, path: "/admin/clusters/networks/hosts").sections

    assert_equal %w[Work Toolkit Money Observe], sections.map(&:label)
    assert_equal "Clusters", labels(sections[1]).last
    m = menu(acme, path: "/admin/clusters/networks/hosts")
    assert_equal "Hosts", m.current.label
    assert_equal %w[Clusters Networks], m.branch.map(&:label)
  end

  test "reads a block's children when the page is drawn (Navs or Hashes), none when it fails" do
    hosts = plugin("hosts", label: "Hosts") do
      nav "Hosts", "/hosts", section: :observe, children: lambda {
        [{ label: "mini", path: "/hosts/mini", children: [{ label: "Packages", path: "/hosts/mini/packages" }] },
         Anfs::Plugin::Nav.new(label: "sapphire", path: "/hosts/sapphire")]
      }
      nav "Broken", "/broken", section: :observe, children: -> { raise "no bus" }
    end
    observe = menu(hosts).sections.last

    assert_equal %w[Hosts Broken Events Notifications Telemetry], labels(observe)
    assert_equal %w[mini sapphire], observe.entries.first.children.map(&:label)
    assert_equal ["Packages"], observe.entries.first.children.first.children.map(&:label)
    assert_equal [], observe.entries[1].children
  end

  test "keeps a plugin whose navs name no section one entry in Work, its other navs its children" do
    old = plugin("hello", label: "Hello") do
      nav "Hello", "/hello"
      nav "Waiting", "/hello/waiting", count: -> { 2 }
    end
    work = menu(old).sections.first

    refute old.sectioned?
    assert_equal([["Spaces", "/admin/spaces", "spaces"], ["Hello", "/admin/hello", "plugin:hello"]],
                 work.entries.map { [it.label, it.href, it.key] })
    assert_equal([["Waiting", 2]], work.entries.last.children.map { [it.label, it.count] })
  end
end

class RailTest < UiTest
  test "draws a tree's chevron and its list, shut unless the page is in it; no tree while the rail is narrow" do
    plugin = Anfs::Plugin.new("items", label: "Items", dir: Dir.mktmpdir, rpc: NO_TOOLS)
    plugin.instance_eval do
      nav("Items", "/items", section: :work) { nav "Board", "/items/board" }
    end
    html = Views::Rail.new(menu: Views::AnfsMenu.new(nav: Views::PluginNav.new(plugins: [plugin], path: "/"),
                                                     show: "overview")).call

    assert_has html, '<button type="button" class="rail-twist" aria-expanded="false" ' \
                     'aria-controls="rail-tree-1" aria-label="Pages under Items" data-action="rail#twist">',
               '<ul id="rail-tree-1" class="rail-list rail-children" hidden>',
               '<a href="/admin/items/board" class="rail-link" data-depth="1">'
    assert_match(%r{<a href="/admin" class="rail-link" aria-current="page" title="Admin" aria-label="Admin"}, html)
  end
end

# Admin's menu by collection (anfs-0ha10)
class CollectionMenuTest < UiTest
  def labels(section) = section.entries.map(&:label)

  def items
    @items ||= Anfs::Plugin.new("items", label: "Items", dir: Dir.mktmpdir, rpc: NO_TOOLS).tap do |plugin|
      plugin.instance_eval do
        nav "Items", "/items", section: :work, icon: :work
        nav "Documents", "/docs", section: :work, icon: :docs
      end
    end
  end

  # The collections `anfs ui` tells the app (anfs-0ha10): agents and core installed, fleet not;
  # the plugin items's directory in agents
  def collections(dir)
    Anfs::Collections.new(
      [{ "collection" => "core", "label" => "Core", "order" => 90, "icon" => "system" },
       { "collection" => "agents", "label" => "Agents", "order" => 10, "icon" => "work" }],
      [{ "package" => "anfs/items", "collection" => "agents", "dir" => dir }],
      { "anfs/wsm" => "agents", "anfs/psm" => "agents", "anfs/ppm" => "core", "anfs/stm" => "core",
        "anfs/core" => "core", "anfs/pcm" => "core", "anfs/pmm" => "core" }
    )
  end

  test "by collection (anfs-0ha10): a section each, in their order, its overview, its kinds and plugins' pages" do
    cols = collections(items.dir)
    m = Views::AnfsMenu.new(nav: Views::PluginNav.new(plugins: [items], path: "/admin/collections/agents"),
                            show: "collection-agents", collections: cols)

    assert_equal %w[Agents Core], m.sections.map(&:label)
    assert_equal %w[Overview Spaces Repositories Skills Items Documents], labels(m.sections[0])
    assert_equal %w[Overview Packages Containers Images Machines Sources Stacks Events Notifications Telemetry],
                 labels(m.sections[1])
    assert_equal "/admin/collections/agents", m.current.href
  end

  test "no collections (the container): Admin's sections as they were" do
    m = Views::AnfsMenu.new(nav: Views::PluginNav.new(plugins: [items], path: "/"), show: "overview",
                            collections: Anfs::Collections.new)

    assert_equal %w[Work Toolkit Observe], m.sections.map(&:label)
  end
end
