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
    assert_equal ["/anfs", "/cnfs", "/"], Anfs::Warmup.paths(orgs)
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
