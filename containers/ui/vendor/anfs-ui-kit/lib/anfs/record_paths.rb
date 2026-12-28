# frozen_string_literal: true

require "uri"

module Anfs
  # One path per kind, from the kinds register (anfs-54g1f): Rails's path(record) for a Roda app.
  # One loop over the register's kinds registers, for each, Roda's named path <noun>_path(param,
  # **query) and Roda's path(record) for its records, both '/<kind>/<param>' placed where the
  # request is (App#place_path: /<org>/<space path>/items/x, Admin's /admin/items/x). The route key
  # is the kind's name, its collection (items, register, harnesses): REST and plural, no tool
  # segment (the standard "Roda apps"; elk Q1).
  #
  #   Anfs::RecordPaths.mount(App, kinds)   # kinds: the register's (key, noun, tool), at boot
  #   item_path("anfs-7k3q")                # /anfs/technical/items/anfs-7k3q, in that space
  #   path(row)                             # a typed result's row: /anfs/technical/items/anfs-7k3q
  #
  # Over today's results until the ui reads anfs-model's records (cloud, anfs-7dl17): a row is a
  # typed result of the SDK (Anfs::SDK::Tools::<Tool>::<Noun>::ListResult, ShowResult), its kind
  # the noun its class is under, its param (model_name's) its to_param, else id, else the field
  # named for its noun (job, harness, package), else name, else path. A record that has a
  # model_name (an ActiveModel model) is placed by its route_key and to_param.
  #
  # A path a plugin already declares under the same name is left to it: one that does more than
  # place a path (wim's item and unit, dsm's doc and notice carry a record to its store's space).
  module RecordPaths
    # A record's route key (its kind's name, the collection) and its param (its id in the path)
    Name = Data.define(:route_key, :param)

    # The fields a row's param is read from, after its noun's field (id first, as Rails's to_param)
    PARAMS = %i[name path].freeze
    # A typed result's class under its noun (the SDK's generated tools)
    RESULTS = %i[ListResult ShowResult].freeze

    module_function

    # The loop: each kind's named path (unless the app has one by that name) and its typed
    # results' path(record), on app before it is frozen; the kinds kept for model_name
    def mount(app, kinds)
      self.kinds = kinds
      kinds.reject { it.noun.to_s.empty? }.each do |kind|
        named(app, kind)
        typed(app, kind)
      end
      app.include(Placed) unless app.include?(Placed)
      app
    end

    # A kind's <noun>_path(param, **query), unless the app has one by that name (a plugin's own)
    def named(app, kind)
      key = kind.key.to_s
      name = identifier(kind.noun)
      return if app.method_defined?(:"#{name}_path")

      app.path(name) { |param, **query| record_placed(RecordPaths.build(key, param, **query)) }
    end

    # path(record) for each typed result class of a kind's noun
    def typed(app, kind)
      key = kind.key.to_s
      results(kind).each do |klass|
        app.path(klass) do |record, query = {}|
          record_placed(RecordPaths.build(key, RecordPaths.param(record), **query))
        end
      end
    end

    # The path of a record of kind key: /<key>/<param>[?query]; each segment of a param escaped as
    # a path's (a document's path keeps its slashes)
    def build(key, param, **query)
      segments = param.to_s.split("/").map { URI.encode_uri_component(it) }
      query = query.compact.reject { |_, value| value.to_s.empty? }
      path = "/#{key}/#{segments.join("/")}"
      query.empty? ? path : "#{path}?#{URI.encode_www_form(query)}"
    end

    # A record's Name: its model_name's (an ActiveModel model) or, for a typed result, its kind's
    # name and param; nil for a record of no kind of the register
    def model_name(record)
      if record.respond_to?(:model_name) && record.respond_to?(:to_param)
        return Name.new(route_key: record.model_name.route_key, param: record.to_param)
      end

      kind = kind_of(record.class)
      kind && Name.new(route_key: kind.key.to_s, param: param(record, kind))
    end

    # A record's param: to_param, id, its noun's field, name, path; nil when it has none
    def param(record, kind = kind_of(record.class))
      return record.to_param if record.respond_to?(:to_param) && record.respond_to?(:model_name)

      fields = [:id, kind && identifier(kind.noun).to_sym, *PARAMS].compact
      field = fields.find { record.respond_to?(it) && !record.public_send(it).to_s.empty? }
      field && record.public_send(field).to_s
    end

    # The kind a typed result's class is of (the noun its class is under, its tool's), nil for none
    def kind_of(klass)
      match = /::Tools::(\w+)::(\w+)::\w+Result\z/.match(klass.name.to_s)
      match && (@by_class || {})[match.captures]
    end

    # The typed result classes of a kind's noun in the SDK (none when the SDK has no such group)
    def results(kind)
      group = sdk_group(kind)
      return [] unless group

      RESULTS.filter_map { group.const_get(it, false) if group.const_defined?(it, false) }
    end

    def sdk_group(kind)
      return unless defined?(Anfs::SDK::Tools)

      tool = class_name(kind.tool)
      noun = class_name(kind.noun)
      return unless Anfs::SDK::Tools.const_defined?(tool, false)

      tools = Anfs::SDK::Tools.const_get(tool, false)
      tools.const_get(noun, false) if tools.const_defined?(noun, false)
    rescue NameError
      nil
    end

    def kinds=(kinds)
      @by_class = kinds.to_h { [[class_name(it.tool), class_name(it.noun)], it] }.freeze
    end

    # A word as the SDK's generator names it: a Ruby identifier (harness, secret_account), a class
    # name (Harness, SecretAccount)
    def identifier(word) = word.to_s.downcase.gsub(/[^a-z0-9]+/, "_").gsub(/\A_+|_+\z/, "")
    def class_name(word) = identifier(word).split("_").map(&:capitalize).join

    # The app's side: a path placed where the request is (App#place_path), as it is in an app
    # with none
    module Placed
      private

      def record_placed(path) = respond_to?(:place_path) ? place_path(path) : path
    end
  end
end
