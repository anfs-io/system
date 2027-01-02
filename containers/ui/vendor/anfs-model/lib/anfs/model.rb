# frozen_string_literal: true

require "active_model"
require "anfs/sdk"
require_relative "model/version"
require_relative "model/errors"
require_relative "model/refusal"
require_relative "model/spec"
require_relative "model/relation"
require_relative "model/querying"
require_relative "model/associations"
require_relative "model/persistence"
require_relative "model/base"
require_relative "model/gateway"
require_relative "model/store/rules"
require_relative "model/store"
require_relative "model/schemas"
require_relative "model/quire"
require_relative "model/catalog"
require_relative "model/registry"

module Anfs
  # anfs's records as ActiveModel models over the SDK (anfs-sbfx0): one per noun of the toolkit
  # API whose commands have list and show, generated from the schema (generated/), the grammar's
  # gaps by hand (overrides/). Anfs::Space, Anfs::Package, ...; every one Anfs::Model::<Tool>::<Noun>.
  # A store's records are the classes its schemas build at load (Model.load: Anfs::Item,
  # Anfs::Report, one per schema; registry.rb, catalog.rb).
  #
  #   require "anfs/model"
  #   Anfs::Space.where(organization: "anfs")          # wsm.space.list(spec: "anfs/")
  #   Anfs::Space.find("anfs").children                # the tree from the path
  #   Anfs::Model::Wim::Item.where(space: "anfs", state: "draft")
  #   item.state = "done"; item.save                   # wim.item.update, the changed fields only
  #   Anfs::Model.load(store: "anfs/technical")        # the store's schemas' classes (Anfs::Item)
  module Model
    class << self
      # The client every model calls (each model's client= overrides it): by default
      # Anfs.client (ANFS_RPC_URL, else a pipe to the installed anfs under the read grant)
      def client = @client ||= ::Anfs.client

      attr_writer :client

      # Every model class, generated or not (a registry's subclass of one is not another: keel)
      def models
        ObjectSpace.each_object(Class).select { it < Base && it.instance_variable_get(:@spec) }.sort_by(&:name)
      end
    end
  end
end

require_relative "model/generated/models"
Dir[File.join(__dir__, "model", "overrides", "*.rb")].each { require it }
