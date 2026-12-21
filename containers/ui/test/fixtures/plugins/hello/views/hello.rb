# frozen_string_literal: true

module Views
  module Hello
    class Page < Phlex::HTML
      def initialize(result:)
        @result = result
      end

      def view_template
        section(id: "hello") do
          render Views::PluginFlash.new
          next p(class: "tone-bad") { @result.error } unless @result.ok?

          ul do
            @result.rows.each { |row| li(data: { keys_row: "" }) { row["name"] } }
          end
          render Views::Markdown.new("**hi** <script>x</script>")
        end
      end
    end
  end
end
