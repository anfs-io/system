# frozen_string_literal: true

module Anfs
  # The words the ui keeps at the top of its URLs (/admin, /help, /new: anfs-ky0g6), where no
  # organisation's pages can start: the kernel's data file distro/lib/anfs/reserved-names, the one
  # list `anfs organization add` refuses too. Read from core as installed: beside its docs (the
  # container mounts it at /core/distro/lib/anfs/reserved-names, the docs at /core/docs), or on the
  # host this checkout's own. One word a line, # a comment; none when the file is not there.
  module ReservedNames
    PATH = "distro/lib/anfs/reserved-names"

    def self.file = File.join(File.dirname(Help.default_dir), PATH)

    def self.words(file = self.file)
      return [] unless File.file?(file)

      File.readlines(file, chomp: true).map(&:strip).reject { it.empty? || it.start_with?("#") }.freeze
    end

    # Read once: the ui keeps its words while it runs
    def self.all = (@all ||= words)
  end
end
