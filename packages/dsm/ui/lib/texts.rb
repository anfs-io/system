# frozen_string_literal: true

require "date"

module DsmUi
  # What the pages say in words: how long ago (lib/dsm_ui.rb's reading of dsm's JSON, continued)

  module_function

  # How long ago a date was, in words: today, 1 day, 3 days, 2 weeks, 5 months
  def age(value, today: Date.today)
    days = (today - Date.iso8601(value.to_s)).to_i
    return "today" if days < 1
    return "#{days} #{days == 1 ? "day" : "days"}" if days < 14
    return "#{days / 7} weeks" if days < 60

    "#{days / 30} months"
  rescue Date::Error
    nil
  end
end
