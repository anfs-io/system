# frozen_string_literal: true

module Views
  # A page that raised (App's error_handler): what broke, in the ui's frame, and what to do. A
  # plugin's page names the plugin and the restart that loads all of its code again: in
  # development views/, lib/ and plugin.rb reload by themselves, but code the ui itself loaded
  # (app.rb, the ui's lib/) or a gem the plugin needs and the image lacks takes a restart (or a
  # rebuild).
  class Failure < Phlex::HTML
    RESTART = "pcm down ui && pcm up ui"
    REBUILD = "pcm build ui && pcm up ui"

    # plugin: the Anfs::Plugin whose page this was, or nil
    def initialize(error:, plugin: nil)
      @error = error
      @plugin = plugin
    end

    def view_template
      section(class: "max-w-3xl") do
        render RubyUI::Alert.new(variant: :destructive) do
          render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { title }
          render RubyUI::AlertDescription.new do
            pre(class: "m-0 whitespace-pre-wrap") { "#{@error.class}: #{@error.message}" }
          end
        end
        p(class: "mt-4") { what_to_do }
        pre(class: "mt-2 rounded-md border border-border bg-background p-3") { code { command } }
        where
      end
    end

    private

    def title = @plugin ? "The #{@plugin.label} page failed (the #{@plugin.name} plugin)" : "This page failed"

    def missing_gem? = @error.is_a?(LoadError)

    def what_to_do
      return "A gem is missing from the ui's image (its Gemfile changed). Rebuild it and start again:" if missing_gem?

      "Its code may have changed in a way the ui cannot reload while it runs. Restart the ui:"
    end

    def command = missing_gem? ? REBUILD : RESTART

    # Where it raised, in the plugin's or the ui's own code
    def where
      line = Array(@error.backtrace).find { !it.include?("/gems/") } or return

      p(class: "mt-3 text-sm text-muted-foreground") do
        plain "Raised at "
        code { line.sub(%r{\A/(?:app|plugins)/}, "") }
      end
    end
  end
end
