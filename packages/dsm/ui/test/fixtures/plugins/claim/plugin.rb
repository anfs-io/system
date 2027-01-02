# frozen_string_literal: true

# A package's own page for a schema's records, for the generic pages' tests (beret T048): a record
# of anfs/adr drawn by its record_view, anfs/adr's list by its record_list
module ClaimFixture
  class Decision < Phlex::HTML
    def initialize(record) # rubocop:disable Lint/MissingSuper
      @record = record
    end

    def view_template = article(class: "claimed-adr") { "The decision #{@record.id}: #{@record["name"]}" }
  end

  class Decisions < Phlex::HTML
    def initialize(result) # rubocop:disable Lint/MissingSuper
      @result = result
    end

    def view_template = ul(class: "claimed-adrs") { @result.rows.each { |record| li { record.id } } }
  end
end

Anfs::Plugin.define("claim", label: "Claim") do
  record_view("anfs/adr") { |record, _context| ClaimFixture::Decision.new(record) }
  record_list("anfs/adr", label: "Decisions, claimed") { |result, _context| ClaimFixture::Decisions.new(result) }
end
