# frozen_string_literal: true

module Anfs
  # The words the ui keeps in its URLs: the kernel's data file distro/lib/anfs/reserved-names, the
  # one list bash reads too. Its lines are `<word> <where> [<whose>]`:
  # - top (anfs-ky0g6): the top of its URLs (/admin, /help, /new), where no organisation's pages
  #   can start; `anfs organization add` refuses them. A line with no <where> is one too.
  # - resource (anfs-r569a): a space's resources (/<org>/<space path>/<resource>: a segment that
  #   is one ends the space path), <whose> the ui's (core) or a plugin's; `wsm new` refuses a space
  #   named as one, and the ui answers no organisation page that is not one (Anfs::Plugins).
  # Read from core as installed: beside its docs (the container mounts it at
  # /core/distro/lib/anfs/reserved-names, the docs at /core/docs), or on the host this checkout's
  # own; # a comment; none when the file is not there.
  module ReservedNames
    PATH = "distro/lib/anfs/reserved-names"
    Word = Data.define(:word, :where, :whose)

    def self.file = File.join(File.dirname(Help.default_dir), PATH)

    # Every line, as Words
    def self.lines(file = self.file)
      return [] unless File.file?(file)

      File.readlines(file, chomp: true).filter_map { word(it) }.freeze
    end

    # A line's Word, nil for a blank line or a comment
    def self.word(line)
      word, where, whose = line.strip.split(/\s+/, 3)
      return if word.nil? || word.start_with?("#")

      where ||= "top"
      Word.new(word:, where:, whose: (whose || "core" if where == "resource"))
    end

    # The top's words
    def self.words(file = self.file) = lines(file).select { it.where == "top" }.map(&:word).freeze

    # A space's resources: {word => whose}
    def self.resource_words(file = self.file)
      lines(file).select { it.where == "resource" }.to_h { [it.word, it.whose] }
    end

    # Read once: the ui keeps its words while it runs
    def self.all = (@all ||= words)
    def self.resources = (@resources ||= resource_words)
    def self.resource?(word) = resources.key?(word.to_s)
  end
end
