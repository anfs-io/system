# frozen_string_literal: true

require "test_helper"

class HelpDocsTest < UiTest
  DIR = File.join(__dir__, "../fixtures/docs")

  def setup
    @store = Anfs::Store.new
    @store.put("sources", rows_result("sources", [{ "source" => "anfs/kernel", "url" => "git@github.com:acme/system",
                                                    "branch" => "main" }]))
    @help = Anfs::Help.new(dir: DIR, store: @store)
  end

  attr_reader :help

  test "reads the index, a document by its path without .md, and a directory by its README" do
    assert_attributes help.index, file: "README.md", title: "anfs documentation", slug: nil
    assert_attributes help["guides/start"], file: "guides/start.md", title: "Getting started", section: "guides"
    assert_attributes help["reference"], file: "reference/README.md", title: "Reference", section: nil
    assert_equal "README.md", help["README"].file
  end

  test "reads nothing outside docs/: no dots, no other file, no link out of it" do
    %w[../README guides/../../app guides/start.md /etc/passwd guides%2F..%2F.. missing guides].each do |slug|
      assert_nil help[slug], slug
    end
    Dir.mktmpdir do |tmp|
      FileUtils.mkdir_p(File.join(tmp, "docs/guides"))
      File.write(File.join(tmp, "secret.md"), "# Secret\n")
      File.symlink(File.join(tmp, "secret.md"), File.join(tmp, "docs/guides/escape.md"))
      assert_nil Anfs::Help.new(dir: File.join(tmp, "docs"))["guides/escape"]
    end
  end

  test "lists every document by section, in the sections' order" do
    sections = help.sections.map { |label, docs| [label, docs.map(&:slug)] }
    assert_equal [["Architecture", ["architecture/overview"]], ["Guides", ["guides/start"]],
                  ["Reference", ["reference"]]], sections
  end

  test "makes a link between documents the hub's page, and one out of docs/ the file at the origin" do
    from = "guides/start.md"
    assert_equal "/help/architecture/overview#doc-the-bus",
                 help.href("../architecture/overview.md#the-bus", from:)
    assert_equal "/help", help.href("../README.md", from:)
    assert_equal "/help/reference", help.href("reference/README.md", from: "README.md")
    assert_equal "#doc-next-steps", help.href("#next-steps", from:)
    assert_equal "https://github.com/acme/system/blob/main/packages/ppm/README.md",
                 help.href("../../packages/ppm/README.md", from:)
    assert_equal "https://github.com/acme/system/tree/main/skills", help.href("../../skills", from:)
    assert_equal "https://github.com/acme/system/blob/main/docs/guides/missing.md", help.href("missing.md", from:)
    assert_equal "../../../../etc/passwd", help.href("../../../../etc/passwd", from:)
    assert_equal "https://anfs.io/", help.href("https://anfs.io/", from:)
    assert_equal "/admin/events", help.href("/admin/events", from:)
  end

  test "says where a document is on the web from the Sources row, and nothing before it is read" do
    assert_equal "https://github.com/acme/system/blob/main/docs/guides/start.md",
                 help.web(help["guides/start"])
    assert_equal "On GitHub", help.origin.label
    assert_nil Anfs::Help.new(dir: DIR, store: Anfs::Store.new).web(help.index)
  end

  test "reads a remote's web address in its usual forms" do
    assert_equal "https://github.com/anfs-io/system", Anfs::Help.web("git@github.com:anfs-io/system.git")
    assert_equal "https://github.com/anfs-io/system", Anfs::Help.web("https://github.com/anfs-io/system.git")
    assert_equal "https://git.example.com/a/b", Anfs::Help.web("ssh://git@git.example.com:2222/a/b")
    assert_nil Anfs::Help.web("/srv/git/core")
    assert_nil Anfs::Help.web(nil)
  end

  test "is not available when its directory is not there" do
    assert_attributes Anfs::Help.new(dir: "/nowhere"), available?: false, index: nil, all: []
  end
end
