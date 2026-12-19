# frozen_string_literal: true

RSpec.describe Anfs::Kind do
  def kind(key) = Anfs::KINDS.fetch(key)

  it "asks each tool for its current list" do
    expect(Anfs::KINDS.values.to_h { [it.key, it.command] }).to eq(
      "sources" => "anfs src list --json", "stacks" => "anfs list --json", "packages" => "ppm list --json",
      "containers" => "pcm list --json", "images" => "pmm image list --json", "machines" => "pmm list --json",
      "spaces" => "wsm list --json", "repos" => "wsm repo list --json", "skills" => "psm list --json"
    )
  end

  it "takes a row's source from before the / of its resource, and none from a plain name" do
    expect(kind("containers").source[{ "container" => "core/ui" }]).to eq("core")
    expect(kind("spaces").source[{ "space" => "anfs-dev" }]).to eq("anfs-dev")
    expect(kind("spaces").source[{ "space" => "lgat/tech/web" }]).to eq("lgat")
    expect(kind("repos").source[{ "repository" => "lgat/main/app" }]).to eq("lgat")
    expect(kind("machines").source[{ "machine" => "web1" }]).to be_nil
    expect(kind("sources").source[{ "source" => "core" }]).to eq("core")
  end

  it "reads status, and names a null one" do
    expect(kind("packages").status[{ "status" => "outdated" }]).to eq("outdated")
    expect(kind("packages").status[{ "status" => nil }]).to eq("available")
    expect(kind("stacks").status[{ "status" => nil }]).to eq("not installed")
    expect(kind("spaces").status[{ "status" => nil, "dir" => nil }]).to eq("not installed")
    expect(kind("spaces").status[{ "status" => "partial", "dir" => "/x" }]).to eq("partial")
  end

  it "shows a space's directory, its coordinator and what is wrong with it, and no level" do
    expect(kind("spaces").columns).to eq("Space" => "space", "Directory" => "dir", "Coordinator" => "holder",
                                         "Note" => "note")
    expect(%w[ok partial].map { Anfs.tone(it) }).to eq(%i[good warn])
    expect(Anfs.tone("not in the source")).to eq(:warn)
    expect(Anfs.tone("invalid")).to eq(:bad)
  end

  it "warns of a clone with work not on its remote" do
    states = ["dirty", "unpushed", "no upstream", "dirty, unpushed", "dirty, no upstream"]
    expect(states.map { Anfs.tone(it) }.uniq).to eq([:warn])
    expect(Anfs.tone("clean")).to eq(:good)
  end

  it "builds the command of an action on the qualified resource" do
    expect(kind("images").action_command("build", "core/debian-13")).to eq(%w[pmm image build -y core/debian-13])
    expect(kind("packages").action_command("install", "stack/ruby")).to eq(%w[ppm install -y stack/ruby])
    expect(kind("containers").action[{ "container" => "core/ui", "status" => "stopped" }]).to eq(%w[up core/ui])
    expect(kind("containers").action[{ "container" => "x/ui", "status" => "running, shadowed" }]).to be_nil
    expect(kind("stacks").action).to be_nil
    expect(kind("sources").action_command("push", "stack")).to eq(%w[anfs src push -y stack])
    repo = { "repository" => "lgat/next/docs", "status" => "missing" }
    expect(kind("repos").action[repo]).to eq(%w[install lgat/next/docs])
    expect(kind("repos").action_command("install", "lgat/next/docs")).to eq(%w[wsm repo install -y lgat/next/docs])
    expect(kind("repos").action[repo.merge("status" => "not installed")]).to be_nil
    # unpushed, dirty or not: wsm repo push (a plain git push); no upstream is never offered one
    expect(kind("repos").action[repo.merge("status" => "dirty, unpushed")]).to eq(%w[push lgat/next/docs])
    expect(kind("repos").action_command("push", "lgat/next/docs")).to eq(%w[wsm repo push -y lgat/next/docs])
    ["dirty", "no upstream", "dirty, no upstream", "clean"].each do |status|
      expect(kind("repos").action[repo.merge("status" => status)]).to be_nil
    end
  end
end

RSpec.describe "what each status means" do
  agents = File.expand_path("../../../../AGENTS.md", __dir__)

  # The statuses core AGENTS.md's keys table lists for a list command: the backquoted words in
  # its status (...), a clone's state's when it says so; null when it names one.
  def documented(text, list)
    row = text.lines.find { it.start_with?("| `#{list}`") && it.include?("`status` (") } or raise "no row: #{list}"
    open = row.index("`status` (") + "`status` (".size
    depth = 1
    close = (open...row.size).find do |i|
      depth += { "(" => 1, ")" => -1 }.fetch(row[i], 0)
      depth.zero?
    end
    inside = row[open...close]
    words = inside.scan(/`([^`]+)`/).flatten
    if inside.include?("clone's state")
      words += text[/A clone's state \(.*?\): (.*?)`ahead`/m,
                    1].scan(/`([^`]+)`/).flatten
    end
    [words.reject { it.start_with?(", ") || it.end_with?(" ") || it.match?(%r{[./<:]}) }.uniq, inside.include?("null")]
  end

  it "has a meaning for every status core AGENTS.md lists for each kind's command, and for a null one" do
    skip "no core AGENTS.md here (the container)" unless File.exist?(agents)

    text = File.read(agents)
    Anfs::KINDS.each_value do |kind|
      words, null = documented(text, kind.list)
      expect(words).not_to be_empty
      expect(kind.meanings.keys).to include(*words), "#{kind.list}: #{words - kind.meanings.keys} have no meaning"
      next unless null

      expect(kind.unset).to be_a(String), "#{kind.list} says null: the kind needs an unset"
      expect(kind.meanings).to include(kind.unset)
    end
  end

  it "has a meaning for each kind's unset, and only meanings it can show" do
    Anfs::KINDS.each_value do |kind|
      expect(kind.meanings).to include(kind.unset) if kind.unset
      expect(kind.meanings.values).to all(match(/\A\S.*\S\z/m))
      expect(kind.statuses.keys - Anfs::TONE_ORDER).to be_empty
    end
  end

  it "gives a word one tone wherever it is shown" do
    pairs = [*Anfs::KINDS.values.map(&:statuses), Anfs::Jobs::STATUSES].flat_map do |by_tone|
      by_tone.flat_map { |tone, statuses| statuses.keys.map { [it, tone] } }
    end
    conflicts = pairs.group_by(&:first).transform_values { it.map(&:last).uniq }.select { |_, tones| tones.size > 1 }
    expect(conflicts).to be_empty
    expect(Anfs.tone("stale")).to eq(:warn)
    expect(Anfs.tone("unbuilt")).to eq(:mute)
    expect(Anfs.tone("needs a terminal")).to eq(:warn)
    expect(Anfs.tone("something new")).to eq(:mute)
  end

  it "has a meaning for every status a job can have" do
    produced = [Anfs::Jobs::RUNNING, Anfs::Jobs::FAILED, *Anfs::Jobs::FINISHED.values]
    expect(Anfs::Jobs::STATUSES.values.flat_map(&:keys)).to match_array(produced)
  end
end
