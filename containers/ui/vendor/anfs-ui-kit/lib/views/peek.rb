# frozen_string_literal: true

module Views
  # The peek (elk Q7; Backlog.md's task panel, as a design): a record read without leaving the list
  # under it. A native <dialog> (modal: the page beneath inert, behind a veil) holding a Turbo frame
  # whose src is the record's page; the page answers a request for that frame (its Turbo-Frame
  # header, FRAME) with the record's body alone. A panel from the right, full width on a phone, with
  # the sheet's motion (the tokens'; none with reduced motion).
  #
  # It opens on a click on a link marked data-peek="<id>" (its href the record's page; not with a
  # modifier key: those still open the page), and on the page's ?<param>=<id> (a reload, a shared
  # link: the href template's __ID__ the id). Esc, x or a click on the veil close it, the focus goes
  # back to what opened it, and ?<param>= leaves the address; Expand goes to the record's page. The
  # peek controller (public/controllers/peek_controller.js) does it; with no script a data-peek link
  # is a link.
  #
  #   render Views::Peek.new(href: item_path("__ID__"), open: params["item"] && item_path(params["item"]))
  class Peek < Phlex::HTML
    register_element :turbo_frame

    FRAME = "peek"
    PLACEHOLDER = "__ID__"

    # href: the record's page with PLACEHOLDER for its id; param: the query's name (item); open: the
    # id asked by the page's query, when it names one; label: what it shows, for a screen reader
    def initialize(href:, param: "item", open: nil, label: "Item")
      @href = href
      @param = param
      @open = open
      @label = label
    end

    def view_template
      dialog(class: "peek", aria_label: @label,
             data: { controller: "peek", peek_href_value: @href, peek_param_value: @param,
                     peek_open_value: @open.to_s, action: "click->peek#veil close->peek#closed" }) do
        div(class: "peek-head") do
          a(href: (@open ? @href.sub(PLACEHOLDER, @open) : "#"), class: "peek-expand",
            data: { peek_target: "expand" }, target: "_top") { "Expand" }
          button(type: "button", class: "peek-close", aria_label: "Close", data: { action: "peek#close" }) { "×" }
        end
        turbo_frame(id: FRAME, class: "peek-body", target: "_top", data: { peek_target: "frame" }) do
          p(class: "peek-loading muted text-sm") { "Loading…" }
        end
      end
    end
  end
end
