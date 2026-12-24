# frozen_string_literal: true

require "test_helper"

# What each status means (a ? beside every Status header, and Spaces' Note), and the Packages
# page: grouped by source, categories as tags, a package's description on its name.
class HelpTest < AppTest
  def setup = header("Host", "localhost")

  def app
    job = Anfs::Jobs::Job.new("ab12", "packages", "anfs/node", "install", %w[ppm install -y anfs/node], "failed", 1,
                              ["ppm: no"], Time.utc(2026, 10, 24, 8, 1, 2))
    store = store_with
    jobs = FakeJobs.new(all: [job])
    @app ||= Class.new(App) { opts.merge!(store:, jobs:, local_only: true) }.app
  end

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

  # The popover with id, as one string.
  def popover(page, id) = page[%r{<div id="#{id}" popover class="help-pop".*?</dl></div>}m]

  test "shows a normal state as quiet text, a badge only for what needs attention or is alive" do
    assert_has Views::Badge.new("clean").call, 'class="status-text', ">clean<"
    assert_includes Views::Badge.new("running").call, "badge tone-good"
    assert_includes Views::Badge.new("outdated").call, "badge tone-warn"
  end

  test "puts a ? on every kind's Status that opens what each of its statuses means, as badges" do
    Anfs::KINDS.each_value do |kind|
      page = body("/#{kind.key}")
      next unless page.include?("<table")

      id = "help-#{kind.key}-status"
      assert_includes page, %(popovertarget="#{id}")
      help = popover(page, id)
      assert_includes help, "<strong>#{kind.label}: Status</strong>"
      kind.meanings.each do |status, meaning|
        assert_match(/<dt>#{badge(status)}/, help)
        assert_includes help, "<dd>#{CGI.escapeHTML(meaning)}</dd>"
      end
    end
  end

  test "says what makes an image stale, and what to do about it" do
    images = [{ "image" => "anfs/debian-13", "status" => "stale", "arch" => "arm64", "backend" => "qemu" }]
    store = store_with(ROWS.merge("images" => images))
    images_app = Class.new(App) { opts.merge!(store:) }.app
    page = Rack::MockRequest.new(images_app).get("/admin/images", "HTTP_HOST" => "localhost").body
    help = popover(page, "help-images-status")
    assert_match badge("stale"), help
    assert_has help, "changed since", "Build makes it again"
  end

  test "explains Spaces' Note column, each note in code" do
    help = popover(body("/admin/spaces"), "help-spaces-note")
    assert_includes body("/admin/spaces"), 'popovertarget="help-spaces-note"'
    assert_has help, "<strong>Spaces: Note</strong>", "<dt><code>N missing</code></dt>",
               "<dt><code>duplicate id (also &lt;space&gt;)</code></dt>", "wsm id create"
  end

  test "puts the popovers outside the table, so a phone's sort control opens the same one" do
    page = body("/admin/packages")
    assert_operator page.index('<div id="help-packages-status"'), :>, page.index("</table>")
    assert_equal 2, page.scan('popovertarget="help-packages-status"').size
  end

  # the packages page

  test "the packages page groups the packages by source, in the list's order, each an accordion with its counts" do
    page = body("/admin/packages?all=1")
    groups = page.scan(/<tbody data-controller="accordion" data-accordion-key-value="packages" (?:[^>]*)>/)
    assert_equal(%w[anfs acme], groups.map { it[/name-value="([^"]+)"/, 1] })
    groups.each { assert_includes it, 'data-filter-target="group"' }
    anfs = page[%r{data-accordion-name-value="anfs".*?</tbody>}m]
    assert_has anfs, '<tr class="group" data-sort-fixed><th colspan="5" scope="rowgroup">',
               'aria-expanded="true" data-accordion-target="trigger" data-action="accordion#toggle"',
               "<strong>anfs</strong>", '<span class="muted">2 packages</span>',
               '<span class="tone-good">1 installed</span>', '<span class="tone-mute">1 available</span>'
    assert_equal 2, anfs.scan('data-filter-target="row"').size
    acme = page[%r{data-accordion-name-value="acme".*?</tbody>}m]
    assert_has acme, "1 package<", '<span class="tone-warn">1 outdated'
  end

  test "the packages page shows the categories as tags, filterable as category:<name>" do
    page = body("/admin/packages?all=1")
    assert_has page, 'data-tokens="source:anfs status:installed category:pde category:pdt"',
               '<td><span class="tag">pde</span><span class="tag">pdt</span>',
               'data-tokens="source:anfs status:available"',
               'placeholder="Filter, e.g. source:anfs status:dirty category:pde…"'
  end

  test "the packages page gives a package's name its description as a tooltip, its title without JS" do
    page = body("/admin/packages?all=1")
    assert_includes page, '<span class="tip" title="Ruby with its build deps, and gem, pry, RuboCop and LSP ' \
                          'config" tabindex="0" data-controller="tip">anfs/<wbr>ruby</span>'
    assert_includes page, "<td>anfs/<wbr>node</td>" # none: no tip
  end

  test "the packages page keeps the other kinds one table body, ungrouped" do
    refute_has body("/admin/containers"), 'data-controller="accordion"', "<tbody data-"
  end
end
