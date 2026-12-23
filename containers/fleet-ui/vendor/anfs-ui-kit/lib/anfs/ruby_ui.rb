# frozen_string_literal: true

require "phlex"
require "ruby_ui"

# ruby_ui's Phlex components (rubyui.com), for the ui and its plugins. The gem's own require
# defines only RubyUI::VERSION (its generator, Rails-only, copies components into an app), so they
# are required here from the gem, after RubyUI becomes a Phlex::Kit: a view that does
# `include RubyUI` calls them by name (`Badge(variant: :outline) { "x" }`), or renders them
# (`render RubyUI::Badge.new`). Their Tailwind classes are in the built CSS because bin/tailwind
# scans the gem; their Stimulus controllers are the ones copied into public/controllers/ruby_ui/
# (a component whose controller is not there renders, with data-actions that do nothing). Left
# out: Codeblock (it needs rouge) and the gem's docs.
module RubyUI
  extend Phlex::Kit

  DIR = File.join(Gem::Specification.find_by_name("ruby_ui").gem_dir, "lib", "ruby_ui")
  SKIP = %w[codeblock docs].freeze

  def self.component_files
    Dir[File.join(DIR, "*", "*.rb")].reject do |file|
      SKIP.include?(File.basename(File.dirname(file))) || file.end_with?("_docs.rb")
    end.sort
  end
end

require File.join(RubyUI::DIR, "base")
RubyUI.component_files.each { require it }
