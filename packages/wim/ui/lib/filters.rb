# frozen_string_literal: true

module WimUi
  # The filter sidebar's model (List and Board): anfs/ui's Anfs::Facets (anfs/ui 0.23, anfs-8fdma:
  # the base Events' filters share), each filter declared once, its choices taken from the items
  # wim listed, and only declared params read. A value must be one of its filter's choices
  # (matched case-insensitively, kept as the choice, in the choices' order); anything else is
  # dropped, so nothing raw reaches a match or a link. The URL is the view: every filter is in the
  # GET query string, so a filtered page is shared or bookmarked as it is.
  #
  #   ?state=ready&state=draft&unit=dsm&not=unit&q=rpc&group=unit&sort=updated&dir=desc&per=100
  #
  # A filter's values are any of (repeated, or a comma list: state=ready,draft); not=<key> negates
  # that filter (none of them), as does a leading ^ (state=^done,dropped: wim list's own form);
  # filters AND. q is words, each in an item's id, name or title. none is the choice of an item with no
  # value (no unit, no priority, no tags). Its own, beside the facets': group (none, the default,
  # state, unit, area), and done and
  # dropped left out of the list unless a state filter is set (shown, closed). sort and dir (the
  # list's order: Anfs::Sort over WimUi::SORT_COLUMNS) and per ride along; page does not.
  class Filters < Anfs::Facets
    # state's and priority's choices are the stores' item types' (Workflow, turnip): #facets
    facet "state", "State"
    facet "kind", "Kind"
    facet "unit", "Unit", value: lambda(&:unit_id)
    facet "priority", "Priority"
    facet "needs", "Needs"
    # What wim derives from after: (anfs-rbv2c): an open item waiting on an open one, or not
    facet "blocked", "Blocked", value: ->(item) { WimUi.blocked_value(item) }
    facet "tags", "Tags"
    # Which docs store: the page's own and each above it (wim list --up, anfs-hw0r8)
    facet "store", "Store", value: ->(item) { WimUi.store_label(item) }
    sorts SORT_COLUMNS, default: SORT_DEFAULT

    # The list's groupings (anfs-6vcb: a choice, none by default): none, by state, by unit, by product
    # area (area/ tags)
    GROUPS = %w[none state unit area].freeze
    NO_GROUP = "none"

    def self.link_order = %i[facets query view order per]

    attr_reader :group

    def initialize(items, raw = {})
      super
      @group = GROUPS.find { it == last("group") } || NO_GROUP
    end

    def items = records

    def href(path, **) = WimUi.with_query(path, pairs(**))

    # The declared facets, state's and priority's choices offered first in the stores' order (their
    # item types': Workflow), blocked's none for a closed item
    def facets
      @facets ||= self.class.facets.map do |facet|
        case facet.key
        when "state" then facet.with(fixed: Workflow.states)
        when "priority" then facet.with(fixed: Workflow.priorities)
        else facet
        end
      end
    end

    # The closed states (a category done or dropped: Workflow) are history: the list leaves them
    # out unless a state filter is set
    def hides_closed? = !@selected.key?("state")

    # The items the list shows: what the filters match, history left out unless asked for
    def shown = hides_closed? ? apply.reject { Workflow.closed?(it.state) } : apply

    # What the list left out: the closed items the filters match
    def closed = hides_closed? ? apply.select { Workflow.closed?(it.state) } : []

    def grouped? = group != NO_GROUP

    private

    def text(item) = "#{item.id} #{item.name} #{item.title}".downcase

    # The grouping, when not the default
    def view_pairs(changes)
      group = changes.fetch(:group, @group)
      group == NO_GROUP ? [] : [["group", group]]
    end
  end
end
