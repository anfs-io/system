# frozen_string_literal: true

module Anfs
  module SDK
    # What a secret shows as (core's log: --auth <sensitive>)
    MASKED = "<sensitive>"

    # Whether a method's param holds a secret (SENSITIVE: its x-anfs-sensitive)
    def self.sensitive?(method, param) = SENSITIVE.fetch(method.to_s, []).include?(param.to_s)

    # A call's params as a caller shows or logs them: each secret given (SENSITIVE) as MASKED, the
    # rest and the keys as they were given
    def self.mask(method, params)
      names = SENSITIVE[method.to_s]
      return params.to_h unless names

      params.to_h.to_h { |key, value| [key, names.include?(key.to_s) && !value.nil? ? MASKED : value] }
    end

    # One method of the toolkit API and its params (string keys, the nil ones left out), as a
    # client sends it. Client#request (or Anfs::SDK.request) builds one without sending it;
    # Client#call sends one.
    Request = Data.define(:method, :params) do # rubocop:disable Lint/DataDefineOverride -- JSON-RPC's word for it
      def self.of(method, params = {}) = new(method: method.to_s, params: params.to_h.compact.transform_keys(&:to_s))

      # Its words: the method, then key=value each (a list's values joined with ,; a secret MASKED)
      def words = [method, *SDK.mask(method, params).map { |key, value| "#{key}=#{Array(value).join(",")}" }]

      def to_s = words.join(" ")

      # Its secrets masked, as words are: what a log or an error shows of it
      def inspect = "#<#{self.class.name} #{method} #{SDK.mask(method, params).inspect}>"
    end

    # The tools' accessors with nothing behind them: a typed method returns the Request it would
    # send (its params checked as the method's keywords check them), and sends nothing
    class Builder
      include Tools::Accessors

      attr_reader :requests

      def initialize
        @requests = []
        @tools = {}
      end

      def call(method, params = {}) = Request.of(method, params).tap { @requests << it }

      private

      def tool(name, klass) = (@tools[name] ||= klass.new(self))
    end

    # The Request a typed call makes, not sent: request { it.wim.item.update(id:, assignment:) }; or one by
    # name, request("tool.group.verb", key: value). nil when the block's value is not a request it
    # made (a block that decides to make none).
    def self.request(method = nil, params = {})
      return Request.of(method, params) if method
      raise ArgumentError, "request: a method, or a block that makes one" unless block_given?

      builder = Builder.new
      made = yield builder
      made if made.is_a?(Request) && builder.requests.include?(made)
    end
  end
end
