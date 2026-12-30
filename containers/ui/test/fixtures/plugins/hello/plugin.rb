# frozen_string_literal: true

# The fixture plugin the ui's own specs hold the seam with (spec/plugin_spec.rb): a nav entry with
# a count, a page from a read, an item page with markdown, a matcher and a path, a banner, a write (PATCH
# /hello/w/:word, an action), an asset, a lib/ file, a page that raises, a branch (/greetings), a
# search box, its pages in an organisation (/<org>/hello).
require_relative "lib/hello_words"

Anfs::Plugin.define("hello", label: "Hello") do
  nav "Hello", "/hello"
  nav "Waiting", "/hello/waiting", count: -> { read { it.ppm.package.list }.rows&.size }
  # the top bar's search box
  search "/hello", label: "Search the greetings"
  matcher :word, /([a-z]+)/
  path(:word) { |word| "/hello/w/#{word}" }
  attention "Waiting on you", "/hello/waiting" do
    %w[alpha beta gamma delta].map { Anfs::Plugin::Line.new(text: it, href: paths.word_path(it), note: "3 days") }
  end

  # a group of figures on an organisation's Home
  figures "Greetings", "/hello" do |org|
    [Anfs::Plugin::Figure.new(label: "Waiting", value: 4, href: "/hello/waiting", note: "for #{org}", tone: "warning"),
     Anfs::Plugin::Figure.new(label: "Said", value: 12)]
  end

  banner do
    Anfs::Banner.new(key: "hello-new", text: "A new greeting is ready", href: "/hello", button: "Read it")
  end

  # its pages inside an organisation too: /<org>/hello
  organization_pages "hello"

  routes do |r|
    r.is do
      result = plugin.read { it.ppm.package.list }
      plugin_page("Hello", Views::Hello::Page.new(result:))
    end
    r.get "waiting" do
      plugin_page("Waiting", Views::Hello::Page.new(result: plugin.read { it.ppm.package.list(status: "outdated") }))
    end
    r.get("words") { HelloWords.greeting }
    r.is "w", :word do |word|
      r.get { word_path(word) }
      r.patch { plugin_act("greet", word) }
      r.delete { plugin_act("nope", word) } # no such action: 422
    end
    r.get("boom") { raise NoMethodError, "undefined method 'areas?' for module HelloWords" }
  end

  # another top-level resource of its own: /greetings/<word>
  branch("greetings") do |r|
    r.get(String) { |word| plugin_page(word, Views::Hello::Page.new(result: plugin.read { it.ppm.package.show(package: word) })) }
  end

  action("greet") do |params, anfs|
    anfs.ppm.package.install(package_spec: params["subject"]) if params["subject"].to_s.match?(/\A[a-z]+\z/)
  end
end
