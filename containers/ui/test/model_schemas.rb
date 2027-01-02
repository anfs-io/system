# frozen_string_literal: true

require "digest"
require "json"

# The reads the models make to build a store's classes (anfs-model: beret, 1z8u88k7lm), answered
# as dsm answers them, for the ui's tests and its plugins': dsm.schema.list {store} (each schema,
# its content hash, what the store declares), dsm.schema.show {address} (the kernel's schemas,
# recorded from `dsm schema show <address> --json`: fixtures/schemas) and {address, store} (a type
# as the store applies it: its states the store's), dsm.view.list (the tools' views). A test gives
# a store's item workflow (states:, the store's values) or an item schema of its own (priority:,
# a field's range: another schema, so another class), else the kernel's.
module ModelSchemas
  DIR = File.join(__dir__, "fixtures", "schemas")
  SCHEMAS = %w[record item document unit report adr].to_h do |name|
    ["anfs/#{name}", JSON.parse(File.read(File.join(DIR, "#{name}.json"))).freeze]
  end.freeze
  VIEWS = [{ "tool" => "wim", "package" => "anfs/wim" }, { "tool" => "wim.units", "package" => "anfs/wim" },
           { "tool" => "rsm", "package" => "anfs/rsm" }].freeze
  METHODS = %w[dsm.schema.list dsm.schema.show dsm.view.list].freeze

  module_function

  def handles?(method) = METHODS.include?(method)

  # The answer to one of the models' schema reads; item_type: a store's item type as a test
  # gives it (its states the store's values; its schema's priority, when it differs, the item
  # schema's); without: schemas the store has not (their addresses)
  def answer(method, params, item_type: nil, without: [])
    shows = shows(item_type).except(*without)
    case method
    when "dsm.view.list" then VIEWS
    when "dsm.schema.list" then list(shows)
    when "dsm.schema.show" then show(shows, params["address"], params["store"], item_type)
    end
  end

  def list(shows)
    shows.map do |address, show|
      { "schema" => address, "version" => show["version"], "kinds" => show["kinds"], "status" => "ok",
        "source" => "anfs/kernel", "dir" => nil, "hash" => Digest::SHA256.hexdigest(JSON.generate(show))[0, 16],
        "declared" => {} }
    end
  end

  def show(shows, address, store, item_type)
    show = shows.fetch(address) { return { "exit" => 1, "error" => "dsm: no schema #{address}" } }
    return show unless store && address == "anfs/item" && item_type&.key?("states")

    show.merge("states" => item_type["states"])
  end

  # The kernel's schemas; the item's priority a test's own when its item type gives another
  def shows(item_type)
    priority = item_type&.dig("schema", "properties", "priority")
    item = SCHEMAS.fetch("anfs/item")
    return SCHEMAS if priority.nil? || priority == item.dig("schema", "properties", "priority")

    props = item["schema"]["properties"].merge("priority" => priority)
    SCHEMAS.merge("anfs/item" => item.merge("schema" => item["schema"].merge("properties" => props)))
  end
end
