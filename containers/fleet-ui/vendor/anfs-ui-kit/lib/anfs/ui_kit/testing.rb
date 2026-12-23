# frozen_string_literal: true

# What an app's tests (and a plugin's) use (Minitest): require "anfs/ui_kit/testing" from its
# test_helper, after the app or the toolkit. Every test reaches the tools through FakeTools, the
# apps' one seam to them (Anfs::RPC) over the SDK's public fake of the toolkit API: never the real
# API, never the host's tools.
#
#   FakeTools     Anfs::RPC over an in-process transport: answers from a table or a block, records calls
#   ManualClock   Anfs::Clock on a time the test moves (the poller, the coalescer, a plugin's cache)
#   FakeJobs      Anfs::Jobs in a page's test: the jobs it shows, what a row's action started
#   Latch         a gate a thread waits at until the test opens it
#   UiTest        the base: `test "what it does" do ... end`, assert_has, refute_has, with_env, replacing
require "minitest/autorun"
require "rack/test"
require "tmpdir"
require "anfs/ui_kit"
require_relative "testing/fake_tools"
require_relative "testing/manual_clock"
require_relative "testing/fake_jobs"
require_relative "testing/latch"

# The base of every test: `test "what it does" do ... end` names a test as the behaviour it holds,
# and a few assertions read as the pages are checked (every part of a body, none of them).
class UiTest < Minitest::Test
  make_my_diffs_pretty!

  def self.test(name, &)
    method = "test_#{name.gsub(/\s+/, "_")}"
    raise ArgumentError, "#{self}: a second test named #{name.inspect}" if method_defined?(method)

    define_method(method, &)
  end

  # Every part is in text
  def assert_has(text, *parts)
    refute_nil text, "expected text, got nil"
    parts.each { assert_includes text, it }
  end

  # None of the parts is in text
  def refute_has(text, *parts)
    parts.each { refute_includes text.to_s, it }
  end

  # The object's attributes are these (RSpec's have_attributes)
  def assert_attributes(object, **attributes)
    attributes.each do |name, value|
      actual = object.public_send(name)
      value.nil? ? assert_nil(actual, name.to_s) : assert_equal(value, actual, name.to_s)
    end
  end

  # ENV with these values while the block runs (nil: unset)
  def with_env(values)
    saved = values.keys.to_h { [it, ENV.fetch(it, nil)] }
    values.each { |key, value| value.nil? ? ENV.delete(key) : ENV.store(key, value) }
    yield
  ensure
    saved.each { |key, value| value.nil? ? ENV.delete(key) : ENV.store(key, value) }
  end

  # object's method name answers with the block while the block given last runs, then is itself again
  def replacing(object, name, implementation)
    original = object.method(name)
    object.define_singleton_method(name, &implementation)
    yield
  ensure
    object.singleton_class.send(:remove_method, name)
    object.define_singleton_method(name, original) unless object.respond_to?(name)
  end
end
