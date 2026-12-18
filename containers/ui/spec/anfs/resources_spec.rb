# frozen_string_literal: true

RSpec.describe Anfs::Resources do
  let(:dir) { File.join(__dir__, "../fixtures/docs") }
  let(:store) { Anfs::Store.new }
  let(:resources) { described_class.new(dir:, store:) }

  def sources(*rows) = store.put("sources", Anfs::Result.new(rows:, error: nil, exit_code: 0))

  before { sources({ "source" => "core", "url" => "git@github.com:acme/system", "branch" => "main" }) }

  it "reads the index, a document by its path without .md, and a directory by its README" do
    expect(resources.index).to have_attributes(file: "README.md", title: "anfs documentation", slug: nil)
    expect(resources["guides/start"]).to have_attributes(file: "guides/start.md", title: "Getting started",
                                                         section: "guides")
    expect(resources["reference"]).to have_attributes(file: "reference/README.md", title: "Reference", section: nil)
    expect(resources["README"].file).to eq("README.md")
  end

  it "reads nothing outside docs/: no dots, no other file, no link out of it" do
    %w[../README guides/../../app guides/start.md /etc/passwd guides%2F..%2F.. missing guides].each do |slug|
      expect(resources[slug]).to be_nil, slug
    end
    Dir.mktmpdir do |tmp|
      FileUtils.mkdir_p(File.join(tmp, "docs/guides"))
      File.write(File.join(tmp, "secret.md"), "# Secret\n")
      File.symlink(File.join(tmp, "secret.md"), File.join(tmp, "docs/guides/escape.md"))
      expect(described_class.new(dir: File.join(tmp, "docs"))["guides/escape"]).to be_nil
    end
  end

  it "lists every document by section, in the sections' order" do
    expect(resources.sections.map { |label, docs| [label, docs.map(&:slug)] }).to eq(
      [["Architecture", ["architecture/overview"]], ["Guides", ["guides/start"]], ["Reference", ["reference"]]]
    )
  end

  it "makes a link between documents the hub's page, and one out of docs/ the file at the origin" do
    from = "guides/start.md"
    expect(resources.href("../architecture/overview.md#the-bus", from:))
      .to eq("/resources/architecture/overview#doc-the-bus")
    expect(resources.href("../README.md", from:)).to eq("/resources")
    expect(resources.href("reference/README.md", from: "README.md")).to eq("/resources/reference")
    expect(resources.href("#next-steps", from:)).to eq("#doc-next-steps")
    expect(resources.href("../../packages/ppm/README.md", from:))
      .to eq("https://github.com/acme/system/blob/main/packages/ppm/README.md")
    expect(resources.href("../../skills", from:)).to eq("https://github.com/acme/system/tree/main/skills")
    expect(resources.href("missing.md", from:)).to eq("https://github.com/acme/system/blob/main/docs/guides/missing.md")
    expect(resources.href("../../../../etc/passwd", from:)).to eq("../../../../etc/passwd")
    expect(resources.href("https://anfs.io/", from:)).to eq("https://anfs.io/")
    expect(resources.href("/events", from:)).to eq("/events")
  end

  it "says where a document is on the web from the Sources row, and nothing before it is read" do
    expect(resources.web(resources["guides/start"])).to eq("https://github.com/acme/system/blob/main/docs/guides/start.md")
    expect(resources.origin.label).to eq("On GitHub")
    expect(described_class.new(dir:, store: Anfs::Store.new).web(resources.index)).to be_nil
  end

  it "reads a remote's web address in its usual forms" do
    expect(described_class.web("git@github.com:anfs-io/system.git")).to eq("https://github.com/anfs-io/system")
    expect(described_class.web("https://github.com/anfs-io/system.git")).to eq("https://github.com/anfs-io/system")
    expect(described_class.web("ssh://git@git.example.com:2222/a/b")).to eq("https://git.example.com/a/b")
    expect(described_class.web("/srv/git/core")).to be_nil
    expect(described_class.web(nil)).to be_nil
  end

  it "is not available when its directory is not there" do
    expect(described_class.new(dir: "/nowhere")).to have_attributes(available?: false, index: nil, all: [])
  end
end
