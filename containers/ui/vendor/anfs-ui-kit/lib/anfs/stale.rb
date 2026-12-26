# frozen_string_literal: true

require "yaml"

module Anfs
  # Whether the code this process started with is still the code on disk (anfs-30d7). In
  # development the views and the plugins' lib reload (config.ru, anfs-xhlj), but app.rb, lib/ and
  # the other top-level Ruby are loaded once: a new or changed file there (anfs/ui 0.12.0's
  # Anfs::Back) is missing until the process restarts (natively `anfs ui restart`; a container's
  # rebuild does not restart it: its source is mounted). Every page says so, with the command
  # (UIKit.config.restart_command), while it is so: the version on disk against the one it started
  # with, and the files' names, sizes and times. Read again at most every `every` seconds.
  class Stale
    FILES = %w[app.rb config.ru page_updates.rb plugin_routes.rb container.yml lib/**/*.rb].freeze
    def self.restart = UIKit.config.restart_command

    attr_reader :started_version

    def initialize(root: UIKit.root, every: 2,
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @root = root
      @every = every
      @clock = clock
      @started = fingerprint
      @started_version = version
      @checked_at = clock.call
      @message = nil
    end

    # What a page says, or nil when the code on disk is what is running
    def message
      now = @clock.call
      return @message if now - @checked_at < @every

      @checked_at = now
      @message = (fingerprint == @started ? nil : say)
    end

    def version
      YAML.safe_load_file(version_file)&.fetch("version", nil)&.to_s
    rescue StandardError
      nil
    end

    private

    def say
      now = version
      what = if now && now != @started_version
               "#{UIKit.name} #{now} is on disk, #{@started_version || "an older one"} is running"
             else
               "#{UIKit.name}'s code changed on disk since it started"
             end
      "#{what}: restart it (#{self.class.restart}) to run it"
    end

    # Where the version is: the app's (UIKit.config.version_at: the native app's package.yml), else
    # its root's container.yml
    def version_file = UIKit.config.version_at || File.join(@root, "container.yml")

    # The files' names, sizes and times, and the version file's (natively a package.yml outside
    # the app's directory: anfs-0ha10)
    def fingerprint
      paths = Dir.glob(FILES, base: @root).sort.map { File.join(@root, it) }
      (paths | [version_file]).map do |path|
        stat = File.stat(path)
        [path, stat.size, stat.mtime.to_f]
      rescue SystemCallError
        [path]
      end
    end
  end
end
