# frozen_string_literal: true

require "test_helper"

class ResourcesTest < UiTest
  DIR = File.join(__dir__, "../fixtures/docs")

  def setup
    @store = Anfs::Store.new
    @store.put("sources", Anfs::Result.new(rows: [{ "source" => "core", "url" => "git@github.com:acme/system",
                                                    "branch" => "main" }], error: nil, exit_code: 0))
    @resources = Anfs::Resources.new(dir: DIR, store: @store)
  end

  attr_reader :resources

  test "reads the index, a document by its path without .md, and a directory by its README" do
    assert_attributes resources.index, file: "README.md", title: "anfs documentation", slug: nil
    assert_attributes resources["guides/start"], file: "guides/start.md", title: "Getting started", section: "guides"
    assert_attributes resources["reference"], file: "reference/README.md", title: "Reference", section: nil
    assert_equal "README.md", resources["README"].file
  end

  test "reads nothing outside docs/: no dots, no other file, no link out of it" do
    %w[../README guides/../../app guides/start.md /etc/passwd guides%2F..%2F.. missing guides].each do |slug|
      assert_nil resources[slug], slug
    end
    Dir.mktmpdir do |tmp|
      FileUtils.mkdir_p(File.join(tmp, "docs/guides"))
      File.write(File.join(tmp, "secret.md"), "# Secret\n")
      File.symlink(File.join(tmp, "secret.md"), File.join(tmp, "docs/guides/escape.md"))
      assert_nil Anfs::Resources.new(dir: File.join(tmp, "docs"))["guides/escape"]
    end
  end

  test "lists every document by section, in the sections' order" do
    sections = resources.sections.map { |label, docs| [label, docs.map(&:slug)] }
    assert_equal [["Architecture", ["architecture/overview"]], ["Guides", ["guides/start"]],
                  ["Reference", ["reference"]]], sections
  end

  test "makes a link between documents the hub's page, and one out of docs/ the file at the origin" do
    from = "guides/start.md"
    assert_equal "/resources/architecture/overview#doc-the-bus",
                 resources.href("../architecture/overview.md#the-bus", from:)
    assert_equal "/resources", resources.href("../README.md", from:)
    assert_equal "/resources/reference", resources.href("reference/README.md", from: "README.md")
    assert_equal "#doc-next-steps", resources.href("#next-steps", from:)
    assert_equal "https://github.com/acme/system/blob/main/packages/ppm/README.md",
                 resources.href("../../packages/ppm/README.md", from:)
    assert_equal "https://github.com/acme/system/tree/main/skills", resources.href("../../skills", from:)
    assert_equal "https://github.com/acme/system/blob/main/docs/guides/missing.md", resources.href("missing.md", from:)
    assert_equal "../../../../etc/passwd", resources.href("../../../../etc/passwd", from:)
    assert_equal "https://anfs.io/", resources.href("https://anfs.io/", from:)
    assert_equal "/events", resources.href("/events", from:)
  end

  test "says where a document is on the web from the Sources row, and nothing before it is read" do
    assert_equal "https://github.com/acme/system/blob/main/docs/guides/start.md",
                 resources.web(resources["guides/start"])
    assert_equal "On GitHub", resources.origin.label
    assert_nil Anfs::Resources.new(dir: DIR, store: Anfs::Store.new).web(resources.index)
  end

  test "reads a remote's web address in its usual forms" do
    assert_equal "https://github.com/anfs-io/system", Anfs::Resources.web("git@github.com:anfs-io/system.git")
    assert_equal "https://github.com/anfs-io/system", Anfs::Resources.web("https://github.com/anfs-io/system.git")
    assert_equal "https://git.example.com/a/b", Anfs::Resources.web("ssh://git@git.example.com:2222/a/b")
    assert_nil Anfs::Resources.web("/srv/git/core")
    assert_nil Anfs::Resources.web(nil)
  end

  test "is not available when its directory is not there" do
    assert_attributes Anfs::Resources.new(dir: "/nowhere"), available?: false, index: nil, all: []
  end
end
