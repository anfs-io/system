# frozen_string_literal: true

# What each status means (a ? beside every Status header, and Spaces' Note), and the Packages
# page: grouped by source, categories as tags, a package's description on its name.
RSpec.describe "help and the packages page" do
  include Rack::Test::Methods

  let(:job) do
    Anfs::Jobs::Job.new("ab12", "packages", "stack/node", "install", %w[ppm install -y stack/node], "failed", 1,
                        ["ppm: no"], Time.utc(2026, 10, 24, 8, 1, 2))
  end
  let(:app) do
    store = store_with
    jobs = instance_double(Anfs::Jobs, latest: {}, all: [job])
    Class.new(App) { opts.merge!(store:, jobs:, local_only: true) }.app
  end

  before { header "Host", "localhost" }

  def body(path)
    get path
    last_response.body
  end

  # A status as Views::Badge shows it: a badge (ruby_ui's, its tone a class) when it needs attention or
  # is alive, else quiet text
  def badge(status)
    text = Regexp.escape(CGI.escapeHTML(status))
    if %i[warn bad].include?(Anfs.tone(status)) || Views::Badge::NOTABLE.include?(status)
      %r{<span class="[^"]*badge tone-#{Anfs.tone(status)}[^"]*">#{text}</span>}
    else
      %r{<span class="status-text [^"]*">#{text}</span>}
    end
  end

  it "shows a normal state as quiet text, a badge only for what needs attention or is alive" do
    expect(Views::Badge.new("clean").call).to include('class="status-text', ">clean<")
    expect(Views::Badge.new("running").call).to include("badge tone-good")
    expect(Views::Badge.new("outdated").call).to include("badge tone-warn")
  end

  # The popover with id, as one string.
  def popover(page, id) = page[%r{<div id="#{id}" popover class="help-pop".*?</dl></div>}m]

  it "puts a ? on every kind's Status that opens what each of its statuses means, as badges" do
    Anfs::KINDS.each_value do |kind|
      page = body("/#{kind.key}")
      next unless page.include?("<table")

      id = "help-#{kind.key}-status"
      expect(page).to include(%(popovertarget="#{id}"))
      help = popover(page, id)
      expect(help).to include("<strong>#{kind.label}: Status</strong>")
      kind.meanings.each do |status, meaning|
        expect(help).to match(/<dt>#{badge(status)}/)
        expect(help).to include("<dd>#{CGI.escapeHTML(meaning)}</dd>")
      end
    end
  end

  it "says what makes an image stale, and what to do about it" do
    images = [{ "image" => "core/debian-13", "status" => "stale", "arch" => "arm64", "backend" => "qemu" }]
    store = store_with(ROWS.merge("images" => images))
    page = Class.new(App) { opts.merge!(store:) }.app.then do |images_app|
      Rack::MockRequest.new(images_app).get("/images", "HTTP_HOST" => "localhost").body
    end
    help = popover(page, "help-images-status")
    expect(help).to match(badge("stale")).and include("changed since", "Build makes it again")
  end

  it "explains Spaces' Note column, each note in code" do
    help = popover(body("/spaces"), "help-spaces-note")
    expect(body("/spaces")).to include('popovertarget="help-spaces-note"')
    expect(help).to include("<strong>Spaces: Note</strong>", "<dt><code>N missing</code></dt>",
                            "<dt><code>duplicate id (also &lt;space&gt;)</code></dt>", "wsm id --new")
  end

  it "explains Activity's statuses, every one a job can have" do
    help = popover(body("/jobs"), "help-jobs-status")
    expect(body("/jobs")).to include('popovertarget="help-jobs-status"')
    Anfs::Jobs::STATUSES.values.reduce({}, :merge).each_key do |status|
      expect(help).to match(badge(status))
    end
  end

  it "puts the popovers outside the table, so a phone's sort control opens the same one" do
    page = body("/packages")
    expect(page.index('<div id="help-packages-status"')).to be > page.index("</table>")
    expect(page.scan('popovertarget="help-packages-status"').size).to eq(2)
  end

  describe "the packages page" do
    it "groups the packages by source, in the list's order, each an accordion with its count and statuses" do
      page = body("/packages?all=1")
      groups = page.scan(/<tbody data-controller="accordion" data-accordion-key-value="packages" (?:[^>]*)>/)
      expect(groups.map { it[/name-value="([^"]+)"/, 1] }).to eq(%w[stack core])
      expect(groups).to all(include('data-filter-target="group"'))
      stack = page[%r{data-accordion-name-value="stack".*?</tbody>}m]
      expect(stack).to include('<tr class="group" data-sort-fixed><th colspan="5" scope="rowgroup">',
                               'aria-expanded="true" data-accordion-target="trigger" data-action="accordion#toggle"',
                               "<strong>stack</strong>", '<span class="muted">2 packages</span>',
                               '<span class="tone-good">1 installed</span>',
                               '<span class="tone-mute">1 available</span>')
      expect(stack.scan('data-filter-target="row"').size).to eq(2)
      expect(page[%r{data-accordion-name-value="core".*?</tbody>}m]).to include("1 package<",
                                                                                '<span class="tone-warn">1 outdated')
    end

    it "shows the categories as tags, filterable as category:<name>" do
      page = body("/packages?all=1")
      expect(page).to include('data-tokens="source:stack status:installed category:pde category:pdt"',
                              '<td data-sort-value="pde, pdt"><span class="tag">pde</span><span class="tag">pdt</span>',
                              'data-tokens="source:stack status:available"')
      expect(page).to include('placeholder="Filter, e.g. source:stack status:dirty category:pde…"')
    end

    it "gives a package's name its description as a tooltip, its title without JS" do
      page = body("/packages?all=1")
      expect(page).to include('<span class="tip" title="Ruby with its build deps, and gem, pry, RuboCop and LSP ' \
                              'config" tabindex="0" data-controller="tip">stack/<wbr>ruby</span>')
      expect(page).to include('<td data-sort-value="stack/node">stack/<wbr>node</td>') # none: no tip
    end

    it "keeps the other kinds one table body, ungrouped" do
      expect(body("/containers")).not_to include("accordion", "<tbody data-")
    end
  end
end
