# frozen_string_literal: true

require "test_helper"
require "open3"

# System's tables sort on a header click in the browser: the markup the sort controller reads
# (public/sort.js does the comparing; test/js/sort_test.mjs tests it under node, which the dev image has).
# A long list (a kind's, Events, Activity) sorts on the server: test/server_sort_test.rb.
class SortableTablesTest < AppTest
  def setup = header("Host", "localhost")

  def app
    job = Anfs::Jobs::Job.new("ab12", "packages", "anfs/node", "install", %w[ppm install -y anfs/node], "failed", 1,
                              ["ppm: no"], Time.utc(2026, 10, 24, 8, 1, 2))
    events = Anfs::EventLog.new.tap do |log|
      log.add({ "type" => "io.anfs.container.died", "subject" => "valkey_valkey_1", "source" => "/anfs/machine",
                "time" => "2026-10-23T19:22:07.804Z", "actor" => "podman" })
    end
    store = store_with
    jobs = FakeJobs.new(all: [job])
    @app ||= Class.new(App) { opts.merge!(store:, jobs:, events:, bus_status: Anfs::BusStatus.new(log: ->(_) {})) }.app
  end

  def body(path)
    get path
    last_response.body
  end

  def help_button(id, label)
    %(<button type="button" class="help" popovertarget="#{id}" aria-label="What #{label} means" ) +
      %(title="What #{label} means" data-controller="help" data-action="help#place">?</button>)
  end

  # help: the id of the column's Help popover.
  def header_button(label, type = nil, help: nil)
    attrs = %(data-sort-column="#{label}"#{%( data-sort-type="#{type}") if type})
    %(<th #{attrs}><button type="button" class="sort" data-action="sort#by">#{label}</button>) +
      %(#{help_button(help, label) if help}</th>)
  end

  # help: [[label, popover id], ...], the columns' ? (hidden with the headers on a phone).
  def sort_control(*columns, help: [])
    options = columns.map { %(<option value="#{it}">#{it}</option>) }.join
    none = %(<option value="" selected>—</option>)
    select = %(<select data-sort-target="select" data-action="sort#choose">#{none}#{options}</select>)
    button = %(<button type="button" disabled aria-label="Order" data-sort-target="direction" ) +
             %(data-action="sort#reverse">▲</button>)
    helps = help.map { |label, id| "<span>#{label}#{help_button(id, label)}</span>" }.join
    helps = %(<div class="sort-help">#{helps}</div>) unless help.empty?
    %(<caption class="sort-control"><div><label><span>Sort</span>#{select}</label>#{button}</div>#{helps}</caption>)
  end

  test "sorts System's sources, and the kinds against them by count" do
    overview = body("/admin/system")
    assert_has overview, '<table class="matrix" data-controller="sort" data-sort-key-value="overview">',
               header_button("Source"), header_button("Packages", "number"),
               '<th scope="row" data-sort-value="anfs">', '<td data-sort-value="2">'
  end

  test "puts a phone's sort control (select and direction) first in System's tables, its columns the headers'" do
    overview = body("/admin/system")
    kinds = Anfs::KINDS.values.select { it.sourced == true }.map(&:label)
    assert_includes overview, %(data-sort-key-value="overview">#{sort_control("Source", *kinds)})
    assert_equal overview.scan("<table").size, overview.scan('<caption class="sort-control">').size
  end

  test "writes each table's control with its own columns" do
    view = Class.new(Phlex::HTML) do
      include Views::Sortable

      def view_template
        2.times do |n|
          sortable_table("t#{n}") do
            thead { tr { sort_header("A#{n}") } }
            tbody { tr { td { "<x>" } } }
          end
        end
      end
    end
    html = view.new.call
    assert_equal ['<option value="A0">', '<option value="A1">'], html.scan(/<option value="A\d">/)
    assert_includes html, "<td>&lt;x&gt;</td>" # the rows are escaped once, not twice
  end

  test "leaves aria-sort to the browser: the server's order is no column's" do
    refute_has %w[/ /system].map { body(it) }.join, "aria-sort"
  end

  test "refuses a sort type the controller does not know" do
    assert_raises(ArgumentError) { Class.new(Phlex::HTML) { include Views::Sortable }.new.sort_header("X", type: "date") }
  end

  test "compares as the controller does (node --test test/js)" do
    node = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { File.join(it, "node") }.find { File.executable?(it) }
    skip "node is not on PATH" unless node

    output, status = Open3.capture2e(node, "--test", "test/js/", chdir: File.expand_path("..", __dir__))
    assert status.success?, output
  end
end
