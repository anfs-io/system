# frozen_string_literal: true

require "test_helper"

class FacetsTest < UiTest
  Skill = Data.define(:skill, :status, :by, :tags, :subject)

  # A kind's rows, as the generic pages (/admin/skills, /spaces) will declare them
  def filters_class
    @filters_class ||= Class.new(Anfs::Facets) do
      facet "status", "Status", fixed: %w[ok partial]
      facet "by", "By", order: :count
      facet "tags", "Tags"
      facet "subject", "Subject", open: true
      sorts [Anfs::Sort::Column.new(key: "skill", label: "Skill", value: :skill.to_proc)]
    end
  end

  def rows
    [Skill.new(skill: "chorus", status: "ok", by: "anfs", tags: %w[pm git], subject: "a"),
     Skill.new(skill: "pcm", status: "missing", by: "anfs", tags: [], subject: "b"),
     Skill.new(skill: "find", status: "ok", by: "vercel", tags: ["git"], subject: "c")]
  end

  def filters(query) = filters_class.parse(query, rows)

  def skills(query) = filters(query).apply.map(&:skill)

  test "declares its facets once, a subclass's after its parent's, found by key" do
    assert_equal %w[status by tags subject], filters_class.facets.map(&:key)
    assert_equal :count, filters_class["by"].order
    assert_raises(KeyError) { filters_class["nope"] }
    assert_raises(ArgumentError) { Class.new(Anfs::Facets) { facet "x", "X", order: :size } }
  end

  test "takes repeated and comma values, without case, as the rows write them; anything else dropped" do
    f = filters("status=OK,partial&status=ok&tags=GIT&by=nobody&q=x")
    assert_equal({ "status" => %w[ok partial], "tags" => ["git"] }, f.selected) # partial: fixed, so a choice
    assert_equal 3, f.in_use
    assert_equal({ "subject" => ["zzz"] }, filters("subject=zzz").selected) # open: any value
    refute filters("q=%E0%A4%A&status=%").any?
  end

  test "matches any of a facet's values, every facet, a list's any value, none, negation and the words" do
    assert_equal %w[chorus find], skills("status=ok")
    assert_equal %w[find], skills("status=ok&by=vercel")
    assert_equal %w[chorus find], skills("tags=pm,git")
    assert_equal %w[pcm], skills("tags=none")
    assert_equal %w[pcm], skills("status=ok&not=status")
    assert_equal %w[pcm], skills("status=^ok")
    assert_equal %w[find], skills("q=VERCEL+find")
  end

  test "counts each choice with the other facets held; by name every value the rows have, by count the top" do
    f = filters("status=ok")
    assert_equal({ "anfs" => 1, "vercel" => 1 }, f.counts(filters_class["by"]))
    assert_equal({ "ok" => 2, "missing" => 1 }, f.counts(filters_class["status"]))
    assert_equal [["ok", 2], ["partial", 0], ["missing", 1]], f.choices(filters_class["status"])
    assert_equal [["git", 2], ["pm", 1], ["none", 0]], f.choices(filters_class["tags"])
    assert_equal [["anfs", 2]], filters("").choices(filters_class["by"], max: 1)
    assert_equal [["anfs", 2], ["vercel", 1]], filters("by=vercel").choices(filters_class["by"], max: 1)
  end

  test "links the view with a part changed, the rest kept, the page dropped" do
    f = filters("status=ok&not=status&q=a+b&sort=skill&dir=desc&per=20&page=3")
    assert_equal "/admin/skills?status=ok&not=status&q=a+b&sort=skill&dir=desc&per=20", f.href("/admin/skills")
    assert_equal "/admin/skills?status=ok&by=anfs&not=status&q=a+b&sort=skill&dir=desc&per=20",
                 f.only("/admin/skills", "by", "anfs")
    assert_equal "/admin/skills?q=a+b&sort=skill&dir=desc&per=20", f.without("/admin/skills", "status")
    assert_equal "/admin/skills?status=ok&q=a+b&sort=skill&dir=desc&per=20", f.toggled("/admin/skills", "status")
    assert_equal "/admin/skills?status=ok&not=status&q=a+b&sort=skill&dir=asc&per=20",
                 f.sorted("/admin/skills", "skill")
    assert_equal "/admin/skills?sort=skill&dir=desc&per=20", f.cleared("/admin/skills")
    assert_equal "200", filters("per=999").per
  end

  test "lets a subclass add what admits a row, what its links keep and what its rows' text is" do
    subclass = Class.new(filters_class) do
      def self.link_order = %i[facets mine query order per]
      def mine_pairs(_changes) = [%w[mine 1]]
      def admitted?(row) = row.skill != "pcm" && super
      def text(row) = row.skill
    end
    f = subclass.parse("q=chor", rows)
    assert_equal(%w[chorus], f.apply.map(&:skill))
    assert_equal "/x?mine=1&q=chor", f.href("/x")
    assert_equal({ "ok" => 2 }, subclass.parse("", rows).counts(subclass["status"]))
  end
end
