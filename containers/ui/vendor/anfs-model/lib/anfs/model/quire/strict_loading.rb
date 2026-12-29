# frozen_string_literal: true

require "active_support/concern"
require "active_support/core_ext/class/attribute"
require "active_support/logger"
require "active_support/notifications"

module Anfs
  module Model
    module Quire
      # Rails' strict loading (6.1, 7.0's strict_loading_mode :n_plus_one_only), its names, on the
      # built models (seaside Q8): Model.strict_loading, record.strict_loading!, a class default,
      # the class's mode, StrictLoadingViolationError, action_on_strict_loading_violation = :log
      module StrictLoading
        extend ActiveSupport::Concern

        MODES = %i[all n_plus_one_only].freeze

        included do
          # Rails' strict loading, its names: a class default, the class's mode, what a violation
          # does (:raise or :log; Rails 6.1's per-class setting)
          class_attribute :strict_loading_by_default, instance_accessor: false, default: false
          class_attribute :_strict_loading_mode, instance_accessor: false, default: :all
          class_attribute :action_on_strict_loading_violation, instance_accessor: false, default: :raise
          class_attribute :logger, instance_accessor: false, default: ActiveSupport::Logger.new($stderr)
        end

        class_methods do
          # strict_loading_mode :n_plus_one_only (or =); without an argument, the mode
          def strict_loading_mode(mode = nil)
            return _strict_loading_mode if mode.nil?

            self.strict_loading_mode = mode
          end

          def strict_loading_mode=(mode)
            raise ArgumentError, "strict_loading_mode: one of #{MODES.inspect}" unless MODES.include?(mode)

            self._strict_loading_mode = mode
          end

          def strict_loading_violation!(owner:, reflection:)
            message = "`#{owner}` is marked for strict_loading. The #{reflection.class_name} association named " \
                      "`:#{reflection.name}` cannot be lazily loaded."
            case action_on_strict_loading_violation
            when :raise then raise StrictLoadingViolationError, message
            when :log
              ActiveSupport::Notifications.instrument("strict_loading_violation.anfs_model", owner: owner,
                                                                                             reflection: reflection)
              logger&.warn(message)
            end
          end
        end

        def strict_loading?
          @strict_loading.nil? ? self.class.strict_loading_by_default : @strict_loading
        end

        # Rails' signature
        def strict_loading!(value = true, mode: :all) # rubocop:disable Style/OptionalBooleanParameter
          unless MODES.include?(mode)
            raise ArgumentError,
                  "The :mode option must be one of #{MODES.inspect} but #{mode.inspect} was provided."
          end

          @strict_loading_mode = mode
          @strict_loading = value
        end

        def strict_loading_mode = @strict_loading_mode || self.class.strict_loading_mode
        def strict_loading_n_plus_one_only? = strict_loading_mode == :n_plus_one_only
        def strict_loading_all? = strict_loading_mode == :all

        # Rails' violates_strict_loading?: never while validating; in n_plus_one_only the record
        # itself may load lazily (what its has_many read may not)
        def strict_loading_check!(reflection)
          return unless validation_context.nil?
          return unless strict_loading? && !strict_loading_n_plus_one_only?

          self.class.strict_loading_violation!(owner: self.class, reflection: reflection)
        end

        # Rails' set_strict_loading on what a lazy load read (a generated model's record has none)
        def strict_loading_for_target!(target, reflection)
          return unless target.respond_to?(:strict_loading!)

          if strict_loading? && strict_loading_n_plus_one_only? && reflection.collection?
            target.strict_loading!
          else
            target.strict_loading!(false, mode: strict_loading_mode)
          end
        end
      end
    end
  end
end
