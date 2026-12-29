# frozen_string_literal: true

require "base64" # GlobalID#to_param uses it and does not require it
require "globalid"

module Anfs
  module Model
    module Quire
      # GlobalID's locator for the stores a registry reaches (seaside, the domain-modeling
      # session): gid://<store_id>/<Kind>/<record_id> resolves through Store, by the store's id. A
      # store not reachable here reads unresolved: locate gives nil (a list never raises), locate!
      # raises StoreNotReachable (a sibling of RecordNotFound), GlobalID::Locator.fetch its
      # RecordUnavailable with that as the cause. What a preload located is kept until the
      # registry's next reset! or write, so gid.find after it makes no call.
      class Locator
        def initialize(registry)
          @registry = registry
          @located = {}
        end

        def model_class(gid) = @registry.model(gid.model_name.underscore)

        # The record; nil when its store is not reachable here (the gid kept); RecordNotFound when
        # the store is and the record is not (Rails' locate raises so too)
        def locate(gid, _options = {})
          return nil unless @registry.reachable?(gid.app)

          cached(gid) || model_class(gid).in(gid.app).find(gid.model_id)
        end

        def locate!(gid, _options = {})
          unless @registry.reachable?(gid.app)
            raise StoreNotReachable, "store #{gid.app} is not reachable here (#{gid})"
          end

          cached(gid) || model_class(gid).in(gid.app).find(gid.model_id)
        end

        # GlobalID's contract: gids of one app, one call per model. GlobalID::Locator.fetch calls
        # it with ignore_missing and turns a StoreNotReachable into its RecordUnavailable
        def locate_many(gids, options = {})
          app = gids.first.app
          raise StoreNotReachable, "store #{app} is not reachable here" unless @registry.reachable?(app)

          gids.group_by { model_class(it) }.each_value { locate_group(app, it) }
          out = gids.map { cached(it) }
          return out.compact if options[:ignore_missing]

          out.each_with_index do |r, i|
            r or raise RecordNotFound, "no #{gids[i].model_name} #{gids[i].model_id} in store #{app}"
          end
        end

        def remember(gid, record)
          @located[gid.to_s] = record && [record.row, record.store_id]
        end

        def reset! = @located.clear

        private

        def locate_group(app, list)
          missing = list.reject { cached(it) }
          return if missing.empty?

          model = model_class(list.first)
          model.in(app).where(model.kind.key => missing.map(&:model_id)).each { remember(it.to_gid, it) }
          missing.each { |g| @located[g.to_s] ||= nil }
        end

        # A fresh record from what was located (never the same object twice)
        def cached(gid)
          row, store_id = @located[gid.to_s]
          row && model_class(gid).instantiate(row, store_id)
        end
      end

      # The locator for an app no registry has claimed: a store id's shape goes to the current
      # registry's locator (Registry.current; none: unresolved), any other app to GlobalID's own
      module StoreLocator
        STORE_ID = /\A[a-z0-9]{10}\z/

        class Default
          def initialize(fallback)
            @fallback = fallback
          end

          def store_id?(gid) = gid.app.match?(STORE_ID)

          def locate(gid, options = {})
            return @fallback.locate(gid, options) unless store_id?(gid)

            Registry.current&.locator&.locate(gid, options)
          end

          def locate!(gid, options = {})
            return @fallback.locate(gid, options) unless store_id?(gid)

            locator = Registry.current&.locator or raise StoreNotReachable, "store #{gid.app} is not reachable here"
            locator.locate!(gid, options)
          end

          def locate_many(gids, options = {})
            return @fallback.locate_many(gids, options) unless store_id?(gids.first)

            locator = Registry.current&.locator or raise StoreNotReachable,
                                                         "store #{gids.first.app} is not reachable here"
            locator.locate_many(gids, options)
          end
        end

        module_function

        def install!
          return if GlobalID::Locator.default_locator.is_a?(Default)

          GlobalID::Locator.default_locator = Default.new(GlobalID::Locator.default_locator)
        end
      end

      # GlobalID#find! beside GlobalID#find: the record, or StoreNotReachable when its store is not
      # reachable here, RecordNotFound when the store is and the record is not
      module GlobalIDFind
        def find!(options = {})
          locator = GlobalID::Locator.locator_for(self)
          locator.respond_to?(:locate!) ? locator.locate!(self, options) : GlobalID::Locator.fetch(self, options)
        end
      end

      GlobalID.include(GlobalIDFind)
    end
  end
end
