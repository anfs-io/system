# frozen_string_literal: true

require "test_helper"

class KindTest < UiTest
  def kind(key) = Anfs::KINDS.fetch(key)

  test "takes a row's source from before the / of its resource, and none from a plain name" do
    assert_equal "anfs", kind("containers").source[row_of("containers", "container" => "anfs/ui")]
    assert_equal "anfs", kind("spaces").source[row_of("spaces", "space" => "anfs")]
    assert_equal "lgat", kind("spaces").source[row_of("spaces", "space" => "lgat/tech/web")]
    assert_equal "lgat", kind("repos").source[row_of("repos", "repository" => "lgat/main/app")]
    assert_nil kind("machines").source[row_of("machines", "machine" => "web1")]
    assert_equal "anfs/kernel", kind("sources").source[row_of("sources", "source" => "anfs/kernel")]
  end

  test "reads status, and names a null one" do
    assert_equal "outdated", kind("packages").status[row_of("packages", "status" => "outdated")]
    assert_equal "available", kind("packages").status[row_of("packages", "status" => nil)]
    assert_equal "not installed", kind("stacks").status[row_of("stacks", "status" => nil)]
    assert_equal "not installed", kind("spaces").status[row_of("spaces", "status" => nil, "dir" => nil)]
    assert_equal "partial", kind("spaces").status[row_of("spaces", "status" => "partial", "dir" => "/x")]
  end

  test "shows a space's directory, its coordinator and what is wrong with it, and no level" do
    assert_equal({ "Space" => "space", "Directory" => "dir", "Coordinator" => "holder", "Note" => "note" },
                 kind("spaces").columns)
    assert_equal(%i[good warn], %w[ok partial].map { Anfs.tone(it) })
    assert_equal :warn, Anfs.tone("not in the source")
    assert_equal :bad, Anfs.tone("invalid")
  end

  test "warns of a clone with work not on its remote" do
    states = ["dirty", "unpushed", "no upstream", "dirty, unpushed", "dirty, no upstream"]
    assert_equal [:warn], states.map { Anfs.tone(it) }.uniq
    assert_equal :good, Anfs.tone("clean")
  end

  def call(method, params) = Anfs::Request.of(method, params)

  test "builds the typed call of an action on the qualified resource" do
    assert_equal call("pmm.image.build", image: "anfs/debian-13"), kind("images").action_call("build", "anfs/debian-13")
    assert_equal call("ppm.package.install", package_spec: "anfs/ruby"), kind("packages").action_call("install", "anfs/ruby")
    assert_equal %w[up anfs/ui],
                 kind("containers").action[row_of("containers", "container" => "anfs/ui", "status" => "stopped")]
    assert_nil kind("containers").action[row_of("containers", "container" => "x/ui", "status" => "running, shadowed")]
    assert_nil kind("stacks").action
    assert_equal call("anfs.source.push", source_arg: "anfs/extensions"),
                 kind("sources").action_call("push", "anfs/extensions")
    repo = ->(status) { row_of("repos", "repository" => "lgat/next/docs", "status" => status) }
    assert_equal %w[install lgat/next/docs], kind("repos").action[repo["missing"]]
    assert_equal call("wsm.repo.install", spec_or_repository: "lgat/next/docs"),
                 kind("repos").action_call("install", "lgat/next/docs")
    assert_nil kind("repos").action[repo["not installed"]]
    # unpushed, dirty or not: wsm repo push (a plain git push); no upstream is never offered one
    assert_equal %w[push lgat/next/docs], kind("repos").action[repo["dirty, unpushed"]]
    assert_equal call("wsm.repo.push", spec_or_repository: "lgat/next/docs"),
                 kind("repos").action_call("push", "lgat/next/docs")
    ["dirty", "no upstream", "dirty, no upstream", "clean"].each do |status|
      assert_nil kind("repos").action[repo[status]], status
    end
  end

  test "reads only fields its list's typed rows have (the schema's columns), Spaces' holder besides" do
    Anfs::KINDS.each_value do |kind|
      fields = Anfs::SDK::RESULTS.fetch(kind.list_method).first.members
      fields |= [:holder] if kind.key == "spaces"
      wanted = [kind.id, "status", *kind.columns.values, kind.tip, *kind.tags.keys].compact.map(&:to_sym)

      assert_empty wanted - fields, "#{kind.key}: #{kind.list_method} has no such field"
    end
  end

  test "lists with a read of the toolkit API, and acts with its writes: every kind's methods are the SDK's" do
    Anfs::KINDS.each_value do |kind|
      assert_equal "read", Anfs::SDK::GRANTS[kind.list_method], kind.list_method
      verbs = [kind.action, kind.fix].compact.empty? ? [] : kind.subjects.keys
      refute_empty kind.subjects, "#{kind.key} acts with no subject param" if kind.action
      verbs.each do |verb|
        request = kind.action_call(verb, "x/y")
        assert_equal "write", Anfs::SDK::GRANTS[request.method], request.method
      end
    end
  end
end

class StatusMeaningTest < UiTest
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
    # what it lists by default: the statuses only another option shows (with `--all` ...) are not
    inside = row[open...close].split(/;?\s*with `--/).first
    # a status is a backquoted word a comma, a colon or the end follows (not a word in its meaning)
    words = inside.scan(/`([^`]+)`(?=[,:;]|\z)/).flatten
    if inside.include?("clone's state")
      words += text[/A clone's state \(.*?\): (.*?)`ahead`/m,
                    1].scan(/`([^`]+)`/).flatten
    end
    [words.reject { it.start_with?(", ") || it.end_with?(" ") || it.match?(%r{[./<:]}) }.uniq, inside.include?("null")]
  end

  test "has a meaning for every status core AGENTS.md lists for each kind's command, and for a null one" do
    skip "no core checkout here (CORE)" unless CORE

    text = File.read(File.join(CORE, "AGENTS.md"))
    Anfs::KINDS.each_value do |kind|
      words, null = documented(text, kind.list)
      refute_empty words
      missing = words - kind.meanings.keys
      assert_empty missing, "#{kind.list}: #{missing} have no meaning"
      next unless null

      assert_kind_of String, kind.unset, "#{kind.list} says null: the kind needs an unset"
      assert_includes kind.meanings, kind.unset
    end
  end

  test "has a meaning for each kind's unset, and only meanings it can show" do
    Anfs::KINDS.each_value do |kind|
      assert_includes kind.meanings, kind.unset if kind.unset
      kind.meanings.each_value { assert_match(/\A\S.*\S\z/m, it) }
      assert_empty kind.statuses.keys - Anfs::TONE_ORDER
    end
  end

  test "gives a word one tone wherever it is shown" do
    pairs = [*Anfs::KINDS.values.map(&:statuses), Anfs::Jobs::STATUSES].flat_map do |by_tone|
      by_tone.flat_map { |tone, statuses| statuses.keys.map { [it, tone] } }
    end
    conflicts = pairs.group_by(&:first).transform_values { it.map(&:last).uniq }.select { |_, tones| tones.size > 1 }
    assert_empty conflicts
    assert_equal :warn, Anfs.tone("stale")
    assert_equal :mute, Anfs.tone("unbuilt")
    assert_equal :warn, Anfs.tone("needs a terminal")
    assert_equal :mute, Anfs.tone("something new")
  end

  test "has a meaning for every status a job can have" do
    produced = [Anfs::Jobs::RUNNING, Anfs::Jobs::FAILED, *Anfs::Jobs::FINISHED.values]
    assert_equal produced.sort, Anfs::Jobs::STATUSES.values.flat_map(&:keys).sort
  end
end
