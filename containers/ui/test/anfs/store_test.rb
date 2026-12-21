# frozen_string_literal: true

require "test_helper"

class StoreTest < UiTest
  def store = (@store ||= Anfs::Store.new)

  def result(rows, error: nil) = Anfs::Result.new(rows:, error:, exit_code: error ? 1 : 0)

  test "reports a change only when the result differs" do
    assert store.put("machines", result([{ "state" => "stopped" }]))
    refute store.put("machines", result([{ "state" => "stopped" }]))
    assert store.put("machines", result([{ "state" => "running" }]))
    assert store.put("machines", result(nil, error: "pmm: boom"))
  end

  test "keeps the time of the last change, not of the last read" do
    store.put("machines", result([]))
    changed_at = store["machines"].changed_at
    store.put("machines", result([]))

    assert_same changed_at, store["machines"].changed_at
  end

  test "has no rows for a kind that is unread or failing" do
    store.put("machines", result(nil, error: "pmm: boom"))

    assert_equal [], store.rows("machines")
    assert_equal [], store.rows("containers")
  end

  test "updates a result in one step, from what it holds now" do
    store.put("containers", result([{ "container" => "stack/valkey", "status" => nil }]))

    assert(store.update("containers") { it.with(rows: [{ "container" => "stack/valkey", "status" => "running" }]) })
    refute(store.update("containers") { it })
    refute(store.update("containers") { nil })
    refute(store.update("machines") { it })
    assert_equal [{ "container" => "stack/valkey", "status" => "running" }], store.rows("containers")
  end
end
