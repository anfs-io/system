# frozen_string_literal: true

module Anfs
  # A plugin's pages inside an organisation (Anfs::Plugin's DSL, anfs-ky0g6): which of its prefixes
  # (its name, its branches) answer under /<org>/ too. There the same routes run with the app's
  # organization set, so its reads keep to the organisation and its paths start with /<org>; its
  # navs under those prefixes are the organisation's rail entries.
  #
  #   organization_pages "items", "units", "docs", "register"
  module PluginOrganizations
    # The prefixes that answer under an organisation too (/<org>/<prefix>/...), and in each of its
    # spaces (/<org>/<space path>/<prefix>/...)
    def organization_pages(*names)
      unknown = names.map(&:to_s) - prefixes
      raise Plugin::Error, "organization_pages #{unknown.join(", ")}: not its name or a branch" unless unknown.empty?

      @organization_pages = names.map(&:to_s)
    end

    def organization_page?(prefix) = Array(@organization_pages).include?(prefix.to_s)

    # The prefixes it named (none: [])
    def organization_pages_declared = Array(@organization_pages)

    # Its navs whose page is one of its organisation pages (the organisation's rail)
    def organization_entries = entries.select { organization_page?(it.path.to_s.split("/")[1]) }
  end
end
