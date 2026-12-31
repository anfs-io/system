# frozen_string_literal: true

require "active_model"
require "globalid"
require_relative "quire/schema"
require_relative "quire/types"
require_relative "quire/reader"
require_relative "quire/strict_loading"
require_relative "quire/declared"
require_relative "quire/base"
require_relative "quire/persistence"
require_relative "quire/relation"
require_relative "quire/reflection"
require_relative "quire/builder"
require_relative "quire/locator"
require_relative "quire/command_line"
require_relative "quire/models_dump"

module Anfs
  module Model
    # The models built from a store's item type, Quire's (keel, anfs-klmu0; seaside's Decided
    # lines; the quire-orm spike's ORM): Item and its relation, its associations from the schema's
    # x-quire-association, strict_loading, GlobalIDs, its writes through the tool. Registry builds
    # them; Gateway is their one way to anfsd.
    module Quire
    end
  end
end
