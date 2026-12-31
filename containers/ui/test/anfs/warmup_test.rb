# frozen_string_literal: true

require "test_helper"

# Anfs::Warmup: the Home drawn once after start, following its redirects, as a person on this
# machine asks for it; a failure is the log's, never raised
class WarmupTest < Minitest::Test
  def app(asked)
    lambda do |env|
      asked << [env["PATH_INFO"], env["HTTP_HOST"]]
      raise "no page asked for: #{env["HTTP_ACCEPT"]}" unless env["HTTP_ACCEPT"] == "text/html"
      return [302, { "location" => "http://127.0.0.1/anfs" }, []] if env["PATH_INFO"] == "/"
      return [302, { "location" => "/anfs/technical" }, []] if env["PATH_INFO"] == "/anfs"

      [200, {}, ["home"]]
    end
  end

  def test_draws_the_home_and_follows_its_redirects
    asked = []
    assert_equal ["/", "/anfs", "/anfs/technical"], Anfs::Warmup.visit(app(asked))
    assert_equal [["/", "127.0.0.1"], ["/anfs", "127.0.0.1"], ["/anfs/technical", "127.0.0.1"]], asked
  end

  def test_follows_at_most_three
    looping = ->(_env) { [302, { "location" => "/again" }, []] }
    assert_equal ["/", "/again", "/again"], Anfs::Warmup.visit(looping)
  end

  def test_a_failure_is_said_not_raised
    broken = ->(_env) { raise "no bus" }
    _, err = capture_io { assert_equal ["/"], Anfs::Warmup.visit(broken) }
    assert_match(/anfs-ui: warm-up: RuntimeError: no bus/, err)
  end

  def test_each_organisations_home_first_then_the_admins
    orgs = Struct.new(:all).new([Struct.new(:path).new("/anfs"), Struct.new(:path).new("/cnfs")])
    assert_equal ["/anfs", "/cnfs", "/"], Anfs::Warmup.paths(orgs).to_a
  end

  # A space's page and an item's were 10.9 s and 7.2 s the first time after a restart (harvest,
  # anfs-qypns): each space of the organisations' (never a root, nor another's) and its Items, read
  # once the homes are drawn
  def test_then_each_space_and_its_items_read_after_the_homes
    orgs = Struct.new(:all).new([Struct.new(:path).new("/anfs"), Struct.new(:path).new("/cnfs")])
    spaces = -> { %w[anfs anfs/technical cnfs/technical/x lgat/next anfs/technical] }
    drawn = Anfs::Warmup.paths(orgs, spaces:).to_a

    assert_equal ["/anfs", "/cnfs", "/", "/anfs/technical", "/anfs/technical/items", "/cnfs/technical/x",
                  "/cnfs/technical/x/items"], drawn
  end

  def test_the_spaces_are_asked_for_only_after_the_homes_are_drawn
    orgs = Struct.new(:all).new([Struct.new(:path).new("/anfs")])
    drawn = []
    seen = nil
    Anfs::Warmup.paths(orgs, spaces: -> { (seen = drawn.dup) && %w[anfs/technical] }).each { drawn << it }
    assert_equal ["/anfs", "/"], seen
  end

  def test_runs_in_the_background_over_each_path_it_is_given
    asked = []
    Anfs::Warmup.start(app(asked)).join(5)
    assert_equal 3, asked.size
    asked.clear
    Anfs::Warmup.start(app(asked), paths: -> { ["/anfs", "/cnfs"] }).join(5)
    assert_equal ["/anfs", "/anfs/technical", "/cnfs"], asked.map(&:first)
  end
end
