# frozen_string_literal: true

require "plugin_helper"

# pmm's ui plugin (anfs-k61py): Images and Machines, pmm's kinds, in the ui that loads it, as the
# ui's own kinds are. Run with a ui's bundle: containers/ui/bin/plugin-test packages/pmm/ui.
class PmmPluginTest < PluginTest
  IMAGES = [{ "image" => "anfs/debian-13", "status" => "stale", "arch" => "arm64", "backend" => "qemu",
              "built" => "2026-12-01" },
            { "image" => "debian-12", "status" => "unbuilt", "arch" => "arm64", "backend" => "qemu",
              "built" => nil }].freeze
  MACHINES = [{ "machine" => "local/debian-13", "status" => "running", "image" => "anfs/debian-13",
                "address" => "127.0.0.1:2222" }].freeze

  def setup
    plugin_app(File.expand_path("..", __dir__)) { [] }
    store = Anfs::Store.new
    kinds = { "images" => ["pmm.image.list", IMAGES], "machines" => ["pmm.machine.list", MACHINES] }
    kinds.each do |key, (method, rows)|
      typed = Anfs::SDK::RESULTS.fetch(method).first.many(rows)
      store.put(key, Anfs::Result.new(rows: typed, error: nil, exit_code: 0))
    end
    ui.opts[:store] = store
  end

  test "declares Images and Machines, pmm's lists, as the plugin's kinds" do
    assert_equal(%w[pmm pmm], %w[images machines].map { Anfs::KINDS.owner(it) })
    assert_equal(%w[pmm.image.list pmm.machine.list], %w[images machines].map { Anfs::KINDS.fetch(it).list_method })
  end

  test "offers Build to a stale image of a source, nothing to a plain name's" do
    get Anfs::KINDS.fetch("images").path

    assert_has last_response.body, "anfs/debian-13", "debian-12", ">Build<"
    assert_equal 1, last_response.body.scan(">Build<").size
  end

  test "a machine's Down starts pmm down as a job" do
    path = Anfs::KINDS.fetch("machines").path
    write("#{path}/local/debian-13/down", {}, method: :post, token: csrf_token(path))

    started = plugin_jobs.started.last
    assert_equal ["pmm.machine.down", { "machine" => "local/debian-13" }],
                 [started[:request].method, started[:request].params]
  end
end
