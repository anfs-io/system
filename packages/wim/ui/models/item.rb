# frozen_string_literal: true

# wim's ui plugin's addition to the Item built from a store's item type (anfs-model's extension
# file: Registry#load_extensions; keel, anfs-klmu0): only what the pages add, never a rule (the
# schema's or wim's). repo: the wsm repository of the store a row is of, when it is not the page's
# (Admin's list: every store's rows, each linked at its store's space), set by the page that read
# it (WimUi::Models); nil, the page's own.
class Item
  attr_accessor :repo
end
