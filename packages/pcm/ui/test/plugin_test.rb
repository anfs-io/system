# frozen_string_literal: true

require "plugin_helper"

# pcm's ui plugin (anfs-k61py): Containers, pcm's kind, in the ui that loads it, as the ui's own kinds
# are (its page, its rows' Up and Down as jobs through the toolkit API). Run with a ui's bundle:
# containers/ui/bin/plugin-test packages/pcm/ui (anfs's), containers/fleet-ui/bin/plugin-test (the fleet's).
class PcmPluginTest < PluginTest
  ROWS = [{ "container" => "anfs/postgres", "status" => "running", "version" => "0.1.0",
            "description" => "PostgreSQL" },
          { "container" => "anfs/redis", "status" => "stopped", "version" => "0.1.0", "description" => "Redis" }].freeze

  def setup
    plugin_app(File.expand_path("..", __dir__)) { |method, _| method == "pcm.container.list" ? ROWS : [] }
    rows = Anfs::SDK::RESULTS.fetch("pcm.container.list").first.many(ROWS)
    ui.opts[:store] = Anfs::Store.new.tap { it.put("containers", Anfs::Result.new(rows:, error: nil, exit_code: 0)) }
  end

  def kind = Anfs::KINDS.fetch("containers")

  test "declares Containers, pcm list's rows, as the plugin's kind" do
    assert_equal "pcm", Anfs::KINDS.owner("containers")
    assert_attributes kind, label: "Containers", list_method: "pcm.container.list", id: "container"
    assert_includes kind.statuses[:mute].keys, "not created"
  end

  test "lists them on the kind's page, each with its Up or Down" do
    get kind.path

    assert last_response.ok?, last_response.status.to_s
    assert_has last_response.body, "anfs/postgres", "anfs/redis", ">Down<", ">Up<"
  end

  test "a row's Up starts pcm up as a job, through the toolkit API; one it does not offer is 422" do
    token = csrf_token(kind.path)
    write("#{kind.path}/anfs/redis/up", {}, method: :post, token:)

    assert_equal 200, last_response.status
    started = plugin_jobs.started.last
    assert_equal ["pcm.container.up", { "container" => "anfs/redis" }],
                 [started[:request].method, started[:request].params]

    write("#{kind.path}/anfs/postgres/up", {}, method: :post, token:)
    assert_equal 422, last_response.status
  end

  test "adds no page or rail entry of its own: its kind is the app's" do
    get kind.path

    refute_has last_response.body, "#{Anfs.place(nil, "/pcm")}\""
    assert_has last_response.body, %(href="#{kind.path}" class="rail-link")
  end
end
