# frozen_string_literal: true

module Views
  # A chart's frame (elk Q11; Backlog.md's chart card): its caption and a note beside it, the legend
  # (a swatch and its words: identity is never colour alone), the chart, and Show data, the chart's
  # numbers as a table in a <details> (no script; the dataviz skill's table view, which the series'
  # light steps under 3:1 need).
  #
  #   render Views::ChartFrame.new(caption: "Throughput", note: "+12 / -9",
  #                                legend: [["series-2", "Created"], ["series-3", "Done"]],
  #                                head: %w[Week Created Done], rows: [["W51", 2, 0]]) do
  #     render Views::Charts::Trend.new(...)
  #   end
  #
  # legend: [[swatch, label], ...], a swatch "series-<n>" (the series tokens), "state-<state>" (the
  # states' tokens) or "line" (the ink); head and rows: the table (none: no Show data)
  class ChartFrame < Phlex::HTML
    def initialize(caption:, note: nil, legend: [], head: nil, rows: nil, **attrs) # rubocop:disable Metrics/ParameterLists
      @caption = caption
      @note = note
      @legend = legend
      @head = head
      @rows = rows
      @attrs = attrs
    end

    def view_template(&chart)
      figure(**@attrs, class: ["chart-frame", @attrs[:class]].compact.join(" ")) do
        div(class: "chart-head") do
          p(class: "caption") { @caption }
          span(class: "chart-note tabular-nums") { @note } if @note
        end
        legend_row unless @legend.empty?
        div(class: "chart-body", &chart) if chart
        data if @head && @rows
      end
    end

    private

    def legend_row
      ul(class: "chart-legend") do
        @legend.each do |swatch, label|
          li do
            span(class: "chart-swatch", data: { swatch: }, aria_hidden: "true")
            plain label
          end
        end
      end
    end

    def data
      details(class: "chart-data") do
        summary { "Show data" }
        table do
          thead { tr { @head.each_with_index { |h, i| th(class: ("num" unless i.zero?)) { h } } } }
          tbody do
            @rows.each { |row| tr { row.each_with_index { |v, i| td(class: ("num" unless i.zero?)) { v.to_s } } } }
          end
        end
      end
    end
  end
end
