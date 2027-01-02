---
name: anfs-ui-page
description: Add or change a page of the anfs ui (anfs/ui, the dashboard), in core or as a package's ui plugin (anfs/wim's ui/ is the example) - a filtered list page built from the shared parts (Anfs::Facets, Views::FilterSidebar's facet_list, Views::ListTable, Views::ListPage), a show page, its entry in the rail (a nav with section:, icon:, children), and the tests and headless browser check that prove it. Use when asked for a new ui page or list, a filter sidebar, a table with sortable columns, a rail entry or section, or a ui plugin's pages; not for hand-rolling a list's filters or layout.
---

# A page of the anfs ui

The ui runs as the native service (`anfs/ui`, `packages/ui`: io.anfs.ui or anfs-ui.service;
anfs-0ha10): run and test it through `anfs ui` (`restart`, `logs`, `console`; a job's ui `anfs-ui
__serve`), never pcm: the container way is on hold.

The rules are the standard **Roda apps** (the anfs space's docs, `standards/roda-apps.md`: paths,
matchers, Phlex views, the shared list page, the rail). The parts are documented where they live:
core's `containers/ui/README.md` ("One list page", "Plugins", "Test") and the toolkit's README
(anfs-ui-kit, the sdk's `ui-kit/`, vendored at `containers/ui/vendor/anfs-ui-kit`: the shared
parts, the plugin host, the rail, the Shell layout). This skill is the order of the work and where
to look; read those before writing.

## Core or a plugin

- **anfs's ui** (`containers/ui/`): anfs's own pages (a kind, Events, Spaces). Routes in `app.rb`,
  views in `views/`, models in `lib/anfs/`. A kind's rail entry comes from `lib/anfs/kinds.rb`
  (Toolkit); Observe's are `Views::AnfsMenu`'s. The shared parts (`Anfs::Facets`, the list page,
  the rail, `Anfs::Plugin`) are the toolkit's: change them in the sdk's `ui-kit/`, then vendor
  it again (`bin/vendor-ui-kit`).
- **The fleet's ui** (`containers/fleet-ui/`, anfs-k61py): the node, its fleet, its tools (what was
  System). The same toolkit, its pages at the top (`/nodes`, `/packages`), no bus.
- **A plugin**: a package's own pages. `meta: {ui: {plugin: ui}}` in its package.yml (and
  `fleet: {plugin: ui}` for the fleet's ui too), and the
  directory: `plugin.rb` (`Anfs::Plugin.define`), `views/`, `lib/`, `public/`, `test/`. Copy the
  shape of `packages/wim/ui/` (Items, Board, a unit's page) or `packages/dsm/ui/` (Documents, the Register). A plugin brings no gems.

## Where a page is: its path

A page belongs to Admin (`/admin/...`, the machine's) or to a space of an organisation:
`/<org>/<space path>/<resource>[/<sub-resource>]` (anfs-r569a), no `/spaces/` segment. The root
space's resources are the organisation's (`/anfs/items`, `/anfs/containers`), a child space's follow
its path (`/anfs/technical/docs`, `/roteoh/clients/acme/items`); the path is read segment by
segment and a resource's name ends the space path, so every resource name (core's
`OrganizationRoutes::RESOURCES`, a plugin's `organization_pages`) is a kind of the kinds register
(`anfs kind list`: core's `distro/lib/anfs/kinds`, a package's `package.yml` `meta: kinds`),
or a `<word> resource <whose>` line of the kernel's `distro/lib/anfs/reserved-names` for a page of
no kind (`events`); wsm refuses it as a space's name, the ui a plugin whose organisation page is
neither. A new kind declares itself in its package; a resource kind with no page of its own gets
the ui's generic catalog pages (`/<org>/<kind>`, `/<org>/<kind>/<name>`) from the register. Build links
with the named paths only (`item_path(id)`; a plugin writes `/items/...` and the ui places it at
the request's space: `place_path`), never by hand, and never with `?repo=` or another query that
says which store or space the path already says.

**Routing is the path's** (the person, 2026-12-25; anfs-ucuop): an organisation, a space, a store or
one resource is in the path and only there; a GET param only filters, searches, sorts, pages or sets
the view. A list inside a place drops the facets and columns the place fixes (`Facets.except("source")`
on an organisation's Spaces), and a value that is a place links to its path (`/<org>/spaces`), not
to `?source=`.

## A store's rules: declarations, never copies

A store's rules are declarations any client applies, never code a client copies (the person,
2026-12-30; sagebrush, anfs-89xei, Q5 d): its ids' and names' grammars, each record kind's place
(`items/{id}-{slug}.md`) and the pattern of its paths, its workflow states and their categories.
dsm gives them (`dsm store list|show --json`'s `rules`, `dsm index --json`'s; `dsm help stores`);
a page reads them through the SDK's Store object (anfs-model's `Anfs::Model::Store`), one per
store, kept until their version moves. No regexp of an id, no `items/` and no state's name in a
view or a plugin's lib: a route takes a path segment's shape and asks the store what it is.

```ruby
store = Anfs::Model::Store.load(row, item_type:)   # dsm store list's row, wim type show's (reads)
r.get(:record_seg) do |seg|
  next not_found unless store.ref?(seg)            # an id by the store's grammar, not a copy
  ...
end
record = store.record_for(path)                    # items/anfs-x1y2-a-title.md => kind items, id anfs-x1y2
link = item_path(record.id) if record&.kind == store.id_kind.name
store.state("ready").category                      # "open": bind to a category, never a name
```

## A list page

Four pieces, never a hand-rolled sidebar, toolbar or table. The worked example is
`containers/ui/test/list_page_test.rb`; the real ones are Events (`views/events.rb`,
`lib/anfs/event_filters.rb`) and wim's Items (`packages/wim/ui/views/items_list.rb`, `ui/lib/filters.rb`).

1. **The model**: subclass `Anfs::Facets` (the toolkit's `lib/anfs/facets.rb`, its header is the reference):
   `facet` per filter, `sorts` its columns (`Anfs::Sort::Column`), `text` for the search;
   `parse(request.query_string, rows)` in the route. Every choice is in the query string.
2. **The sidebar**: subclass `Views::FilterSidebar` (the toolkit's `lib/views/filter_sidebar.rb`) with an id, path
   and Turbo frame; `sections` from `search` and one `facet_list(Filters["key"])` per facet;
   `hidden_fields` calls `not_fields` and `order_fields`.
3. **The table**: subclass `Views::ListTable` (the toolkit's `lib/views/list_page.rb`): `COLUMNS` of `Column`
   (a sortable one gets its `SortHead`; `sort: false` for one that is not), and `row(record)`.
   Paging, the phone's Sort select, the fold arrow and "nothing matches" with Clear come with it.
4. **The page**: `Views::ListPage.new(filters:, sidebar:, title:, noun:) { render Table }`,
   inside the page's Turbo frame.

What you get, and must not break: on a desktop the list and the filters are panes that each
scroll on their own in a fixed page; the filters fold away (the arrow at the table's corner);
the header holds the title, the count and Clear (and Filters, which opens the sheet on a phone).

## A show page

A named matcher for the id and a named path for the link (`matcher :thing_id, /.../`,
`path(:thing) { |id| "/things/#{id}" }`), the route `r.is(:thing_id) { |id| ... }` returning a
Phlex component (`plugin_page(title, component)` in a plugin). Give it `Views::Crumbs` with
`Anfs::Back` for the way back; a list of what belongs to it renders the list's own component.
wim's `ui/views/items_item.rb` is one.

## The rail entry

In a plugin, `nav label, path, section:, icon:` (the toolkit's `lib/anfs/plugin_navs.rb`; a plugin may also declare kinds, `kind key: ...`, as pcm's does): `section:` is
`:work`, `:toolkit`, `:observe` or a name of its own (after Toolkit); `icon:` a key of
`Views::Rail::ICONS` or SVG path data; `count: -> { n }` for a number; a `nav` in its block is a
child (any depth), `children: -> { [...] }` a tree read when the page is drawn. See wim's
`ui/plugin.rb`. A plugin's pages show as tabs (`Views::PageTabs`).

## Tests

- Tests beside the code (Minitest, as Ruby ships it: `test "what it does" do`, no RSpec): core's in
  `containers/ui/test/`, a plugin's in its `test/` with `test/plugin_helper.rb` (a class of
  `PluginTest`; `plugin_app(dir) { |method, params| fixture }`, real `--json` recorded as
  fixtures keyed by the method and params the page reads with (`plugin.read { it.wim.item.list(store: repo) }`,
  the SDK's typed methods; a stack tool's by name);
  `write(path, params)` for a write). Cover the route's HTML (count, Clear, a facet's counts, a sort
  link, a show page), not only the model.
- Run them in the dev image, as the README's "Test" says: `podman run --rm -v "$PWD":/app:ro -v
  "$PWD/../..":/core:ro -e _ANFS_UI_DOCS_DIR=/core/docs localhost/anfs-ui:dev bundle exec rake` in
  `containers/ui` (the tests, then RuboCop); a plugin's with `containers/ui/bin/plugin-test <plugin
  dir>`. RuboCop clean.

## The headless browser check

Tests do not see layout. Before calling it done, load the page in Playwright's own headless browser
(from npx, `chromium.launch()` with no `channel`: its chromium-headless-shell; never `channel:
"chrome"`, whose every killed launch leaves a ~2 GB `code_sign_clone` of Google Chrome on macOS,
anfs-g00vb) against a ui running your code (a trial beside the live
one, `_ANFS_UI_APP=<worktree>/containers/ui` the app it runs, or the live ui after `anfs ui
restart`; `anfs ui status` says which app it runs), at 1440x900 and 390x844, light and dark:
tick a box (the count and Clear change, the sidebar keeps its scroll), sort by a header, page,
fold the filters, open the phone's Filters sheet, scroll each pane on its own; no page errors in
the console. Say in the item's Log what you checked.
