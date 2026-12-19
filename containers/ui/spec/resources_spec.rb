# frozen_string_literal: true

require_relative "spec_helper"

# The Resource hub's contents (anfs-a4jut): docs/README.md's sections, and the lint that it reaches
# every document
RSpec.describe Anfs::Resources do
  let(:fixtures) { described_class.new(dir: File.join(__dir__, "fixtures/docs")) }

  def docs(files)
    Dir.mktmpdir.tap do |dir|
      files.each do |file, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, file)))
        File.write(File.join(dir, file), text)
      end
    end
  end

  it "reads README.md's sections in its order: key, heading, text, the documents each links; not Elsewhere" do
    contents = fixtures.contents

    expect(contents.map { [it.key, it.title] }).to eq(
      [%w[architecture Architecture], %w[guides Guides], %w[reference Reference]]
    )
    expect(contents.first.text).to start_with("How the pieces fit.").and include("[Overview](architecture/overview.md)")
    expect(contents.first.docs.map(&:title)).to eq(["Overview"])
    expect(contents.last.docs.map(&:file)).to eq(["reference/README.md"])
    expect(fixtures.section("guides").title).to eq("Guides")
    expect(fixtures.section("elsewhere")).to be_nil
  end

  it "keys a section whose links are in several directories by its heading; reads README.md again on a change" do
    dir = docs("README.md" => "# Docs\n\n## Start here, first\n\n- [A](a/one.md): a.\n- [B](b/two.md): b.\n",
               "a/one.md" => "# One\n", "b/two.md" => "# Two\n")
    resources = described_class.new(dir:)
    expect(resources.contents.map(&:key)).to eq(["start-here-first"])

    File.write(File.join(dir, "README.md"), "# Docs\n\n## B\n\n- [B](b/two.md): b.\n")
    File.utime(Time.now + 5, Time.now + 5, File.join(dir, "README.md"))
    expect(resources.contents.map { [it.key, it.title] }).to eq([%w[b B]])
  end

  it "lints: the documents no link from README.md reaches, through the documents it links" do
    dir = docs("README.md" => "# Docs\n\n## Ref\n\n- [Ref](ref/README.md)\n- [Out](https://x.io/)\n",
               "ref/README.md" => "# Ref\n\n[Deep](deep.md#a), [up](../README.md)\n\n```\n[no](lost.md)\n```\n",
               "ref/deep.md" => "# Deep\n", "ref/lost.md" => "# Lost\n", "orphan.md" => "# Orphan\n")

    expect(described_class.new(dir:).unreached).to eq(%w[orphan.md ref/lost.md])
    expect(fixtures.unreached).to eq([])
  end

  # The lint on core's own docs/: where the ui reads them (compose.yml's mount; on the host, the
  # checkout's). The spec run in the dev image mounts them as the container does.
  it "reaches every document of core's docs/ from its README.md" do
    core = described_class.new
    skip "core's docs/ is not at #{core.dir}" unless core.available?

    expect(core.unreached).to eq([]), "not in docs/README.md's contents (nor linked from a page it lists)"
    expect(core.contents.map(&:title)).to include("Guides")
  end
end
