# frozen_string_literal: true

# Ported from Backlog.md 2.1.1's chart scales (src/web/components/charts/scales.ts; elk, anfs-m8uj0, Q6),
# under its licence:
#
#   MIT License
#
#   Copyright (c) 2025 Backlog.md
#
#   Permission is hereby granted, free of charge, to any person obtaining a copy of this software
#   and associated documentation files (the "Software"), to deal in the Software without
#   restriction, including without limitation the rights to use, copy, modify, merge, publish,
#   distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
#   Software is furnished to do so, subject to the following conditions:
#
#   The above copyright notice and this permission notice shall be included in all copies or
#   substantial portions of the Software.
#
#   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING
#   BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
#   NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
#   DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,

module Anfs
  # The charts' arithmetic (Views::Charts draw with it): an axis's nice ticks, a number as a chart
  # says it, a value's place on a linear scale, the smooth line and area through points. scales.ts's
  # donut arc is not ported (elk Q11: no donut or gauge).
  #
  #   Anfs::Scales.ticks(0, 37)               # => [0, 20, 40]
  #   Anfs::Scales.number(12_400)             # => "12k"
  #   y = Anfs::Scales.linear([0, 40], [120, 0]); y.call(10)  # => 90.0
  #   Anfs::Scales.line([[0, 10], [20, 4]])    # => "M 0.00 10.00 C 10.00 10.00, 10.00 4.00, 20.00 4.00"
  module Scales
    module_function

    # About count ticks from min to max, each step 1, 2 or 5 times a power of ten, covering both
    # (niceAxisTicks); none to show (max <= min): 0, half and a top above min
    def ticks(min, max, count = 4)
      count = [2, count].max
      return [0, 1] unless min.to_f.finite? && max.to_f.finite?
      return flat(min) if max <= min

      step = step(max - min, count)
      low = clean((min.to_f / step).floor * step)
      high = (max.to_f / step).ceil * step
      values = []
      value = low
      while value <= high + (step * 0.001)
        values << clean(value)
        value += step
      end
      values.size >= 2 ? values : [low, low + step]
    end

    def flat(min)
      top = min <= 0 ? 4 : (min * 1.25).ceil
      [0, (top / 2.0).round, top]
    end

    def step(span, count)
      raw = span.to_f / (count - 1)
      magnitude = 10**Math.log10(raw).floor
      norm = raw / magnitude
      factor = if norm <= 1 then 1
               elsif norm <= 2 then 2
               elsif norm <= 5 then 5
               else 10
               end
      factor * magnitude
    end

    # 10 significant digits (toPrecision(10)), an integer when it is one
    def clean(value)
      value = Float(format("%.10g", value))
      value == value.round ? value.round : value
    end

    # A number as a chart says it (formatChartNumber): 1.2M, 12k, 1.2k, 7, 3.5
    def number(value)
      return "0" unless value.is_a?(Numeric) && value.to_f.finite?

      size = value.abs
      return "#{short(value / 1_000_000.0)}M" if size >= 1_000_000
      return "#{(value / 1_000.0).round}k" if size >= 10_000
      return "#{short(value / 1_000.0)}k" if size >= 1_000

      value == value.to_i ? value.to_i.to_s : short(value)
    end

    def short(value) = format("%.1f", value).delete_suffix(".0")

    # A linear scale: the domain's values onto the range's (an empty domain onto its middle)
    def linear(domain, range)
      d0, d1 = domain.map(&:to_f)
      r0, r1 = range.map(&:to_f)
      return ->(_) { (r0 + r1) / 2 } if d1 == d0

      ->(value) { r0 + ((value.to_f - d0) / (d1 - d0) * (r1 - r0)) }
    end

    # The smooth line through points ([x, y] pairs), each segment a cubic with its controls at the
    # mid x (buildSmoothLinePath)
    def line(points)
      return "" if points.empty?
      return "M #{points[0][0]} #{points[0][1]}" if points.size == 1

      path = "M #{f2(points[0][0])} #{f2(points[0][1])}"
      points.each_cons(2) do |(x0, y0), (x1, y1)|
        mid = f2((x0 + x1) / 2.0)
        path << " C #{mid} #{f2(y0)}, #{mid} #{f2(y1)}, #{f2(x1)} #{f2(y1)}"
      end
      path
    end

    # The area under the smooth line, down to the baseline (buildSmoothAreaPath)
    def area(points, baseline)
      return "" if points.empty?

      "#{line(points)} L #{f2(points[-1][0])} #{f2(baseline)} L #{f2(points[0][0])} #{f2(baseline)} Z"
    end

    def f2(value) = format("%.2f", value)
  end
end
