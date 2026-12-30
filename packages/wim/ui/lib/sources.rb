# frozen_string_literal: true

module WimUi
  # The sources each space works on (its source: entries), as its repositories: wsm space list's
  # sources, each with its link's status (anfs-pdmzq; lib/wim_ui.rb's addressable, continued)

  # Of wsm's lists stores_read reads only these columns (addressable's, source_repos'): wsm asks no
  # clone's git nor the spaces' skills (3-4 s cold, jersey anfs-6deiy). [method, params], as a
  # test's fixtures key the reads
  REPO_COLUMNS = "repository,dir"
  SPACE_COLUMNS = "space,dir,sources"
  WSM_REPOS = ["wsm.repo.list", { "columns" => REPO_COLUMNS }].freeze
  WSM_SPACES = ["wsm.space.list", { "columns" => SPACE_COLUMNS }].freeze

  module_function

  # Each space's sources, by the entry's path, as [<space>/<path>, its directory]
  def source_repos(spaces)
    Array(spaces).flat_map do |space|
      sources = space.respond_to?(:sources) ? space.sources : nil
      sources.is_a?(Hash) ? sources.filter_map { |path, src| source_repo(space, path, src) } : []
    end
  end

  # One source of <space>: the link in the space, else (not linked in) the source's own clone
  def source_repo(space, path, src)
    return unless src.is_a?(Hash) && space.space

    dir = src["status"] == "ok" && space.dir ? File.join(space.dir, path.to_s) : src["dir"]
    ["#{space.space}/#{path}", dir] if dir
  end
end
