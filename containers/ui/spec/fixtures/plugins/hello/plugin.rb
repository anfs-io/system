# frozen_string_literal: true

# The fixture plugin the ui's own specs hold the seam with (spec/plugin_spec.rb): a nav entry with
# a count, a page from a read, an item page with markdown, an action, an asset.
Anfs::Plugin.define("hello", label: "Hello") do
  nav "Hello", "/hello"
  nav "Waiting", "/hello/waiting", count: -> { read("ppm", "list").rows&.size }

  routes do |r|
    r.is do
      result = plugin.read("ppm", "list")
      plugin_page("Hello", Views::Hello::Page.new(result:))
    end
    r.get "waiting" do
      plugin_page("Waiting", Views::Hello::Page.new(result: plugin.read("ppm", "list", "--status", "outdated")))
    end
  end

  action("greet") do |params|
    ["ppm", "install", params["subject"]] if params["subject"].to_s.match?(/\A[a-z]+\z/)
  end
end
