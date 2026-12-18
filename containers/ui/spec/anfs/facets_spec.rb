# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe Anfs::Facets do
  # A kind's rows, as the generic pages (/skills, /spaces) will declare them
  let(:filters_class) do
    Class.new(described_class) do
      facet "status", "Status", fixed: %w[ok partial]
      facet "by", "By", order: :count
      facet "tags", "Tags"
      facet "subject", "Subject", open: true
      sorts [Anfs::Sort::Column.new(key: "skill", label: "Skill", value: ->(row) { row["skill"] })]
    end
  end
  let(:rows) do
    [{ "skill" => "chorus", "status" => "ok", "by" => "anfs", "tags" => %w[pm git], "subject" => "a" },
     { "skill" => "pcm", "status" => "missing", "by" => "anfs", "tags" => [], "subject" => "b" },
     { "skill" => "find", "status" => "ok", "by" => "vercel", "tags" => ["git"], "subject" => "c" }]
  end

  def filters(query) = filters_class.parse(query, rows)

  it "declares its facets once, a subclass's after its parent's, found by key" do
    expect(filters_class.facets.map(&:key)).to eq(%w[status by tags subject])
    expect(filters_class["by"].order).to eq(:count)
    expect { filters_class["nope"] }.to raise_error(KeyError)
    expect { Class.new(described_class) { facet "x", "X", order: :size } }.to raise_error(ArgumentError)
  end

  it "takes repeated and comma values, without case, as the rows write them; anything else dropped" do
    f = filters("status=OK,partial&status=ok&tags=GIT&by=nobody&q=x")
    expect(f.selected).to eq("status" => %w[ok partial], "tags" => ["git"]) # partial: fixed, so a choice
    expect(f.in_use).to eq(3)
    expect(filters("subject=zzz").selected).to eq("subject" => ["zzz"]) # open: any value
    expect(filters("q=%E0%A4%A&status=%").any?).to be(false)
  end

  it "matches any of a facet's values, every facet, a list's any value, none, negation and the words" do
    expect(filters("status=ok").apply.map { it["skill"] }).to eq(%w[chorus find])
    expect(filters("status=ok&by=vercel").apply.map { it["skill"] }).to eq(%w[find])
    expect(filters("tags=pm,git").apply.map { it["skill"] }).to eq(%w[chorus find])
    expect(filters("tags=none").apply.map { it["skill"] }).to eq(%w[pcm])
    expect(filters("status=ok&not=status").apply.map { it["skill"] }).to eq(%w[pcm])
    expect(filters("status=^ok").apply.map { it["skill"] }).to eq(%w[pcm])
    expect(filters("q=VERCEL+find").apply.map { it["skill"] }).to eq(%w[find])
  end

  it "counts each choice with the other facets held; by name every value the rows have, by count the top" do
    f = filters("status=ok")
    expect(f.counts(filters_class["by"])).to eq("anfs" => 1, "vercel" => 1)
    expect(f.counts(filters_class["status"])).to eq("ok" => 2, "missing" => 1)
    expect(f.choices(filters_class["status"])).to eq([["ok", 2], ["partial", 0], ["missing", 1]])
    expect(f.choices(filters_class["tags"])).to eq([["git", 2], ["pm", 1], ["none", 0]])
    expect(filters("").choices(filters_class["by"], max: 1)).to eq([["anfs", 2]])
    expect(filters("by=vercel").choices(filters_class["by"], max: 1)).to eq([["anfs", 2], ["vercel", 1]])
  end

  it "links the view with a part changed, the rest kept, the page dropped" do
    f = filters("status=ok&not=status&q=a+b&sort=skill&dir=desc&per=20&page=3")
    expect(f.href("/skills")).to eq("/skills?status=ok&not=status&q=a+b&sort=skill&dir=desc&per=20")
    expect(f.only("/skills", "by", "anfs"))
      .to eq("/skills?status=ok&by=anfs&not=status&q=a+b&sort=skill&dir=desc&per=20")
    expect(f.without("/skills", "status")).to eq("/skills?q=a+b&sort=skill&dir=desc&per=20")
    expect(f.toggled("/skills", "status")).to eq("/skills?status=ok&q=a+b&sort=skill&dir=desc&per=20")
    expect(f.sorted("/skills", "skill")).to eq("/skills?status=ok&not=status&q=a+b&sort=skill&dir=asc&per=20")
    expect(f.cleared("/skills")).to eq("/skills?sort=skill&dir=desc&per=20")
    expect(filters("per=999").per).to eq("200")
  end

  it "lets a subclass add what admits a row, what its links keep and what its rows' text is" do
    subclass = Class.new(filters_class) do
      def self.link_order = %i[facets mine query order per]
      def mine_pairs(_changes) = [%w[mine 1]]
      def admitted?(row) = row["skill"] != "pcm" && super
      def text(row) = row["skill"]
    end
    f = subclass.parse("q=chor", rows)
    expect(f.apply.map { it["skill"] }).to eq(%w[chorus])
    expect(f.href("/x")).to eq("/x?mine=1&q=chor")
    expect(subclass.parse("", rows).counts(subclass["status"])).to eq("ok" => 2)
  end
end
