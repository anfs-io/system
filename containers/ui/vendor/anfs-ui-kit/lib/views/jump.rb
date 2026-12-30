# frozen_string_literal: true

module Views
  # Search or jump to (elk Q12; Backlog.md's): a <dialog> on every page, opened by ⌘K (Ctrl+K) or the
  # top bar's box. What is typed is the search plugin's (dsm's search, over the store and those above
  # it): its page answers this frame (`jump`) with its results grouped by kind, each a link; arrows
  # move, Enter opens, Esc closes; Enter with nothing chosen opens the search page. A page's own
  # commands (elements in its main marked data-jump-command="<label>", wim's for the selected row)
  # are the first group while a row is selected: choosing one clicks it. / stays the page's filter.
  #
  # search: the plugin's (Anfs::Plugin#search: path, label), nil for none (the commands alone)
  class Jump < Phlex::HTML
    register_element :turbo_frame

    FRAME = "jump"

    def initialize(search: nil)
      @search = search
    end

    def view_template
      dialog(class: "jump", aria_label: "Search or jump to",
             data: { controller: "jump", jump_path_value: @search&.path.to_s,
                     action: "click->jump#veil keydown->jump#key close->jump#closed" }) do
        field do
          input(type: "search", name: "q", placeholder: @search ? "Search or jump to…" : "Jump to…",
                autocomplete: "off", maxlength: 200, aria_label: "Search or jump to", role: "combobox",
                aria_controls: "jump-list", aria_expanded: "true",
                data: { jump_target: "input", action: "input->jump#type" })
          render(RubyUI::ShortcutKey.new(class: "jump-esc")) { "esc" }
        end
        div(id: "jump-list", class: "jump-list", role: "listbox", aria_label: "Results") do
          div(class: "jump-group", hidden: true, data: { jump_target: "commands" }) do
            p(class: "caption") { "Commands" }
            ul
          end
          turbo_frame(id: FRAME, target: "_top", data: { jump_target: "frame" }) if @search
          p(class: "jump-hint", data: { jump_target: "hint" }) do
            plain @search ? "Type to search items, units, documents and questions here and above. " : ""
            plain "↑↓ to move, Enter to open."
          end
        end
      end
    end

    private

    # The field: in a GET form to the search page; with no search plugin, no form (the commands alone)
    def field(&)
      return div(class: "jump-form", &) unless @search

      form(action: @search.path, method: "get", role: "search", class: "jump-form",
           data: { action: "submit->jump#submit" }, &)
    end
  end
end
