# frozen_string_literal: true

# The fixture plugin's lib/ (plugin.rb requires it): reloaded in development when it changes
module HelloWords
  def self.greeting = "hello"
end
