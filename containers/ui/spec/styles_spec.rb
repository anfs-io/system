# frozen_string_literal: true

# The styles: Tailwind built by bin/tailwind (Anfs::Styles), served at /tailwind.css and linked
# with its version under public/styles.css's layers; ruby_ui's components (lib/anfs/ruby_ui.rb).
RSpec.describe "the styles" do
  include Rack::Test::Methods

  let(:app) { Class.new(App) { opts[:store] = store_with }.app }
  let(:dir) { Dir.mktmpdir }

  before do
    header "Host", "localhost"
    stub_const("ENV", ENV.to_h.merge("ANFS_UI_TAILWIND_CSS" => File.join(dir, "tailwind.css")))
    allow(Anfs::Styles).to receive(:fallback).and_return(File.join(dir, "none.css"))
  end

  after { FileUtils.rm_rf(dir) }

  it "serves the built Tailwind and links it, tracked, after app.css's layers" do
    File.write(File.join(dir, "tailwind.css"), ".flex{display:flex}")

    get "/tailwind.css"
    expect(last_response).to be_ok
    expect(last_response.headers["content-type"]).to eq("text/css; charset=utf-8")
    expect(last_response.body).to eq(".flex{display:flex}")

    get "/"
    styles = '<link rel="stylesheet" href="/styles.css\\?v=\\h{10}" data-turbo-track="reload">'
    link = Regexp.new("#{styles}<link rel=\"stylesheet\" href=\"/tailwind.css\\?v=\\d+\" ")
    expect(last_response.body).to match(link)
    expect(last_response.body).to include('data-turbo-track="reload">')
  end

  it "serves styles.css importing app.css at its versioned URL" do
    get "/styles.css"
    expect(last_response.headers["cache-control"]).to eq("no-cache")
    expect(last_response.body).to match(%r{@import url\("/app\.css\?v=\h{10}"\) layer\(app\);})
  end

  it "versions styles.css by app.css too: a changed app.css is a new URL, so Turbo reloads" do
    roots = { "" => Dir.mktmpdir }
    File.write(File.join(roots[""], "styles.css"), '@import url("/app.css");')
    File.write(File.join(roots[""], "app.css"), ".a{}")
    before = Anfs::Assets.bundle("/styles.css", ["/app.css"], roots)
    File.write(File.join(roots[""], "app.css"), ".a{color:red}")
    expect(Anfs::Assets.bundle("/styles.css", ["/app.css"], roots)).to match(%r{\A/styles\.css\?v=\h{10}\z})
      .and(satisfy { it != before })
  ensure
    FileUtils.rm_rf(roots[""])
  end

  it "has app.css alone when nothing is built" do
    get "/tailwind.css"
    expect(last_response.status).to eq(404)

    get "/"
    expect(last_response.body).to include('href="/styles.css?v=')
    expect(last_response.body).not_to include("/tailwind.css")
  end

  it "puts app.css in the lowest cascade layer, under Tailwind's" do
    css = File.read(File.expand_path("../public/styles.css", __dir__))

    expect(css).to include("@layer app, theme, base, components, utilities;", '@import url("/app.css") layer(app);')
  end

  it "rebuilds in development when a source is newer than the build, once per change" do
    out = File.join(dir, "tailwind.css")
    File.write(out, "")
    File.utime(Time.at(0), Time.at(0), out)
    allow(Anfs::Styles).to receive(:system).and_return(true)

    Anfs::Styles.refresh(ENV)
    Anfs::Styles.refresh(ENV)

    expect(Anfs::Styles).to have_received(:system).once
  end

  it "gives every view ruby_ui's components (Phlex::Kit), their classes merged" do
    view = Class.new(Phlex::HTML) do
      include RubyUI

      def view_template = Badge(variant: :outline, size: :sm, class: "px-0") { "ready" }
    end

    expect(view.new.call).to include('<span class="inline-flex items-center rounded-md font-medium ring-1 ring-inset ' \
                                     'py-0.5 text-xs text-foreground bg-background ring-border px-0">ready</span>')
  end
end
