# frozen_string_literal: true

require "test_helper"

# The styles: Tailwind built by bin/tailwind (Anfs::Styles), served at /tailwind.css and linked
# with its version under public/styles.css's layers; ruby_ui's components (lib/anfs/ruby_ui.rb).
class StylesTest < AppTest
  def app = (@app ||= Class.new(App) { opts[:store] = store_with }.app)

  def run(...)
    Dir.mktmpdir do |dir|
      @dir = dir
      with_env("ANFS_UI_TAILWIND_CSS" => File.join(dir, "tailwind.css")) do
        replacing(Anfs::Styles, :fallback, -> { File.join(dir, "none.css") }) { super }
      end
    end
  end

  def setup = header("Host", "localhost")

  test "serves the built Tailwind and links it, tracked, after app.css's layers" do
    File.write(File.join(@dir, "tailwind.css"), ".flex{display:flex}")

    get "/tailwind.css"
    assert last_response.ok?
    assert_equal "text/css; charset=utf-8", last_response.headers["content-type"]
    assert_equal ".flex{display:flex}", last_response.body

    get "/admin"
    styles = '<link rel="stylesheet" href="/styles.css\\?v=\\h{10}" data-turbo-track="reload">'
    assert_match Regexp.new("#{styles}<link rel=\"stylesheet\" href=\"/tailwind.css\\?v=\\d+\" "), last_response.body
    assert_has last_response.body, 'data-turbo-track="reload">'
  end

  test "serves styles.css importing app.css at its versioned URL" do
    get "/styles.css"
    assert_equal "no-cache", last_response.headers["cache-control"]
    assert_match %r{@import url\("/app\.css\?v=\h{10}"\) layer\(app\);}, last_response.body
  end

  test "versions styles.css by app.css too: a changed app.css is a new URL, so Turbo reloads" do
    roots = { "" => @dir }
    File.write(File.join(@dir, "styles.css"), '@import url("/app.css");')
    File.write(File.join(@dir, "app.css"), ".a{}")
    before = Anfs::Assets.bundle("/styles.css", ["/app.css"], roots)
    File.write(File.join(@dir, "app.css"), ".a{color:red}")
    after = Anfs::Assets.bundle("/styles.css", ["/app.css"], roots)
    assert_match %r{\A/styles\.css\?v=\h{10}\z}, after
    refute_equal before, after
  end

  test "has app.css alone when nothing is built" do
    get "/tailwind.css"
    assert_equal 404, last_response.status

    get "/admin"
    assert_has last_response.body, 'href="/styles.css?v='
    refute_has last_response.body, "/tailwind.css"
  end

  test "puts app.css in the lowest cascade layer, under Tailwind's" do
    css = File.read(File.expand_path("../vendor/anfs-ui-kit/public/styles.css", __dir__))

    assert_has css, "@layer app, theme, base, components, utilities;", '@import url("/app.css") layer(app);'
  end

  test "rebuilds in development when a source is newer than the build, once per change" do
    out = File.join(@dir, "tailwind.css")
    File.write(out, "")
    File.utime(Time.at(0), Time.at(0), out)
    builds = 0
    replacing(Anfs::Styles, :system, ->(*) { (builds += 1) && true }) do
      Anfs::Styles.refresh(ENV)
      Anfs::Styles.refresh(ENV)
    end

    assert_equal 1, builds
  end

  test "gives every view ruby_ui's components (Phlex::Kit), their classes merged" do
    view = Class.new(Phlex::HTML) do
      include RubyUI

      def view_template = Badge(variant: :outline, size: :sm, class: "px-0") { "ready" }
    end

    assert_has view.new.call, '<span class="inline-flex items-center rounded-md font-medium ring-1 ring-inset ' \
                              'py-0.5 text-xs text-foreground bg-background ring-border px-0">ready</span>'
  end
end
