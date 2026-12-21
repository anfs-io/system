# frozen_string_literal: true

require "test_helper"

# The Resource hub's contents (anfs-a4jut): docs/README.md's sections, and the lint that it reaches
# every document
class ResourcesContentsTest < UiTest
  def fixtures = Anfs::Resources.new(dir: File.join(__dir__, "fixtures/docs"))

  def docs(files)
    Dir.mktmpdir.tap do |dir|
      files.each do |file, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, file)))
        File.write(File.join(dir, file), text)
      end
    end
  end

  test "reads README.md's sections in its order: key, heading, text, the documents each links; not Elsewhere" do
    contents = fixtures.contents

    assert_equal([%w[architecture Architecture], %w[guides Guides], %w[reference Reference]],
                 contents.map { [it.key, it.title] })
    assert contents.first.text.start_with?("How the pieces fit.")
    assert_has contents.first.text, "[Overview](architecture/overview.md)"
    assert_equal ["Overview"], contents.first.docs.map(&:title)
    assert_equal ["reference/README.md"], contents.last.docs.map(&:file)
    assert_equal "Guides", fixtures.section("guides").title
    assert_nil fixtures.section("elsewhere")
  end

  test "keys a section whose links are in several directories by its heading; reads README.md again on a change" do
    dir = docs("README.md" => "# Docs\n\n## Start here, first\n\n- [A](a/one.md): a.\n- [B](b/two.md): b.\n",
               "a/one.md" => "# One\n", "b/two.md" => "# Two\n")
    resources = Anfs::Resources.new(dir:)
    assert_equal ["start-here-first"], resources.contents.map(&:key)

    File.write(File.join(dir, "README.md"), "# Docs\n\n## B\n\n- [B](b/two.md): b.\n")
    File.utime(Time.now + 5, Time.now + 5, File.join(dir, "README.md"))
    assert_equal([%w[b B]], resources.contents.map { [it.key, it.title] })
  end

  test "lints: the documents no link from README.md reaches, through the documents it links" do
    dir = docs("README.md" => "# Docs\n\n## Ref\n\n- [Ref](ref/README.md)\n- [Out](https://x.io/)\n",
               "ref/README.md" => "# Ref\n\n[Deep](deep.md#a), [up](../README.md)\n\n```\n[no](lost.md)\n```\n",
               "ref/deep.md" => "# Deep\n", "ref/lost.md" => "# Lost\n", "orphan.md" => "# Orphan\n")

    assert_equal %w[orphan.md ref/lost.md], Anfs::Resources.new(dir:).unreached
    assert_equal [], fixtures.unreached
  end

  # The lint on core's own docs/: where the ui reads them (compose.yml's mount; on the host, the
  # checkout's). The test command mounts them as the container does.
  test "reaches every document of core's docs/ from its README.md" do
    core = Anfs::Resources.new
    skip "core's docs/ is not at #{core.dir}" unless core.available?

    assert_equal [], core.unreached, "not in docs/README.md's contents (nor linked from a page it lists)"
    assert_includes core.contents.map(&:title), "Guides"
  end
end
