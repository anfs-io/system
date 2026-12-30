# frozen_string_literal: true

module Views
  # The charts (elk Q11): Phlex SVG drawn on the server on Anfs::Scales (scales.ts ported, Q6), each
  # in a Views::ChartFrame with its table. Thin marks, a surface gap between parts, one axis to a
  # panel (two measures: two panels), the grid and axes recessive, text in the inks; a mark's colour
  # is its class's (the series and state tokens: the CSP allows no style attribute, and a
  # presentation attribute takes no var()). A mark's <title> is its tooltip. No donut or gauge.
  module Charts
    # A whole cut into parts, one bar (a store's items by state): each part's share, a gap between
    # them; none when the whole is nothing. parts: [Part]; swatch: a ChartFrame legend's swatch
    class StackedBar < Phlex::HTML
      Part = Data.define(:label, :value, :swatch)
      WIDTH = 1000
      GAP = 4

      def initialize(parts:, label:)
        @parts = parts.select { it.value.to_i.positive? }
        @label = label
      end

      def view_template
        total = @parts.sum(&:value)
        return if total.zero?

        free = WIDTH - (GAP * (@parts.size - 1))
        x = 0.0
        svg(class: "chart-stack", viewBox: "0 0 #{WIDTH} 10", preserveAspectRatio: "none", role: "img",
            aria_label: "#{@label}: #{@parts.map { "#{it.label} #{it.value}" }.join(", ")}") do |s|
          @parts.each do |part|
            width = free * part.value.to_f / total
            s.rect(x: x.round(2), y: 0, width: width.round(2), height: 10, class: "chart-mark",
                   data: { swatch: part.swatch }) { s.title { "#{part.label}: #{part.value}" } }
            x += width + GAP
          end
        end
      end
    end

    # A small line of values in order, no axis (a weekly pace beside its figure); its last point
    # marked. Fewer than two values: none
    class Sparkline < Phlex::HTML
      WIDTH = 96
      HEIGHT = 24
      PAD = 3

      def initialize(values:, label:)
        @values = values.map(&:to_f)
        @label = label
      end

      def view_template
        return if @values.size < 2

        points = self.points
        svg(class: "chart-spark", width: WIDTH, height: HEIGHT, viewBox: "0 0 #{WIDTH} #{HEIGHT}", role: "img",
            aria_label: "#{@label}: #{@values.map { Anfs::Scales.number(it) }.join(", ")}") do |s|
          s.path(d: Anfs::Scales.line(points), class: "chart-line", fill: "none")
          s.circle(cx: points.last[0].round(2), cy: points.last[1].round(2), r: 2.5, class: "chart-dot")
        end
      end

      def points
        x = Anfs::Scales.linear([0, @values.size - 1], [PAD, WIDTH - PAD])
        y = Anfs::Scales.linear([0, [@values.max, 1].max], [HEIGHT - PAD, PAD])
        @values.each_with_index.map { |v, i| [x.call(i), y.call(v)] }
      end
    end

    # Counts by bucket (lead time, work in progress's age): a bar each, its count above it, its
    # bucket under it; an empty bucket a hairline. buckets: [[label, count], ...]
    class Histogram < Phlex::HTML
      SLOT = 80
      BAR = 60
      PLOT = 80
      TOP = 16

      def initialize(buckets:, label:, swatch: "series-1")
        @buckets = buckets.map { |b, n| [b.to_s, n.to_i] }
        @label = label
        @swatch = swatch
      end

      def view_template
        top = [@buckets.map(&:last).max.to_i, 1].max
        height = TOP + PLOT + 18
        svg(class: "chart-histogram", viewBox: "0 0 #{@buckets.size * SLOT} #{height}", role: "img",
            aria_label: "#{@label}: #{@buckets.map { |b, n| "#{b} #{n}" }.join(", ")}") do |s|
          @buckets.each_with_index { |(bucket, count), i| bar(s, i * SLOT, bucket, count, top) }
        end
      end

      private

      def bar(svg, left, bucket, count, top)
        x = left + ((SLOT - BAR) / 2)
        base = TOP + PLOT
        h = count.zero? ? 1 : [(PLOT * count.to_f / top).round(2), 2].max
        svg.rect(x:, y: (base - h).round(2), width: BAR, height: h, rx: 2, class: "chart-mark",
                 data: { swatch: count.zero? ? "none" : @swatch }) { svg.title { "#{bucket}: #{count}" } }
        if count.positive?
          svg.text(x: left + (SLOT / 2), y: (base - h - 4).round(2), class: "chart-value") do
            count.to_s
          end
        end
        svg.text(x: left + (SLOT / 2), y: base + 14, class: "chart-tick") { bucket }
      end
    end

    # The weeks' flow (Backlog.md's throughput and open scope): two panels, each its own axis, never
    # two scales on one: the week's created and done as bars side by side, then open scope as a
    # line over its area. weeks: [Week]; label: the week's tick (W51)
    class Trend < Phlex::HTML
      Week = Data.define(:label, :created, :done, :open)
      GUTTER = 34
      SLOT = 52
      BARS_TOP = 8
      BARS = 96
      LINE_TOP = BARS_TOP + BARS + 22
      LINE = 64

      def initialize(weeks:, label:)
        @weeks = weeks
        @label = label
      end

      def view_template
        return if @weeks.empty?

        width = GUTTER + (@weeks.size * SLOT) + 6
        height = LINE_TOP + LINE + 20
        svg(class: "chart-trend", viewBox: "0 0 #{width} #{height}", preserveAspectRatio: "xMinYMin meet", role: "img",
            aria_label: summary) do |s|
          bars(s)
          line(s)
          ticks(s)
        end
      end

      private

      def summary
        "#{@label}: " + @weeks.map { "#{it.label} #{it.created} created, #{it.done} done, #{it.open} open" }.join("; ")
      end

      def x_at(index) = GUTTER + (index * SLOT)

      def axis(svg, ticks, scale, right)
        ticks.each do |tick|
          y = scale.call(tick).round(2)
          svg.line(x1: GUTTER - 4, x2: right, y1: y, y2: y, class: "chart-grid")
          svg.text(x: GUTTER - 8, y: y + 3, class: "chart-tick chart-tick-y") { Anfs::Scales.number(tick) }
        end
      end

      def bars(svg)
        ticks = Anfs::Scales.ticks(0, @weeks.map { [it.created, it.done].max }.max.to_i, 3)
        y = Anfs::Scales.linear([0, ticks.last], [BARS_TOP + BARS, BARS_TOP])
        axis(svg, ticks, y, x_at(@weeks.size))
        @weeks.each_with_index do |week, i|
          [[week.created, "series-2", "created", 10],
           [week.done, "series-3", "done", 28]].each do |value, swatch, what, dx|
            next unless value.to_i.positive?

            top = y.call(value).round(2)
            svg.rect(x: x_at(i) + dx, y: top, width: 14, height: (BARS_TOP + BARS - top).round(2), rx: 2,
                     class: "chart-mark", data: { swatch: }) { svg.title { "#{week.label}: #{value} #{what}" } }
          end
        end
      end

      def line(svg)
        values = @weeks.map { it.open.to_i }
        ticks = Anfs::Scales.ticks(0, values.max, 3)
        y = Anfs::Scales.linear([0, ticks.last], [LINE_TOP + LINE, LINE_TOP])
        axis(svg, ticks, y, x_at(@weeks.size))
        points = values.each_with_index.map { |v, i| [x_at(i) + (SLOT / 2), y.call(v)] }
        svg.path(d: Anfs::Scales.area(points, LINE_TOP + LINE), class: "chart-area")
        svg.path(d: Anfs::Scales.line(points), class: "chart-line", fill: "none")
        points.each_with_index do |(px, py), i|
          svg.circle(cx: px, cy: py.round(2), r: 2.5, class: "chart-dot") do
            svg.title { "#{@weeks[i].label}: #{values[i]} open" }
          end
        end
      end

      # The weeks' ticks under the line, one in every few when there are many
      def ticks(svg)
        every = (@weeks.size / 8.0).ceil
        @weeks.each_with_index do |week, i|
          next unless (i % every).zero? || i == @weeks.size - 1

          svg.text(x: x_at(i) + (SLOT / 2), y: LINE_TOP + LINE + 15, class: "chart-tick") { week.label }
        end
      end
    end
  end
end
