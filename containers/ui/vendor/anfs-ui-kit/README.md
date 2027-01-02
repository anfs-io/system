# anfs-ui-kit

The toolkit anfs's uis are built on (anfs-k61py): anfs's ui (kernel `containers/ui`: spaces,
items, agents, the bus) and the fleet's (kernel `containers/fleet-ui`: the node, its tools). Roda
and Phlex 2, ruby_ui on Tailwind 4, Turbo and Stimulus. The name is provisional (Claude's choice,
not confirmed by the person).

## What is in it

| Part | Where |
|---|---|
| The Roda plugin: the guards (hosts, CSRF, same origin, local-only writes), CSP, the static files, the page updates, a plugin's assets, the stale banner's Restart, Telemetry, the error pages, a kind's row actions | `lib/anfs/ui_kit/roda.rb` (`plugin :anfs_ui_kit`) |
| Per-process settings: name, brand, service, top, root, plugins variable, the sessions' secret file | `lib/anfs/ui_kit/config.rb` (`Anfs::UIKit.configure`) |
| The sessions' secret (anfs-iwhln): made once in the app's state (`secret_file:`, by default `$ANFS_STATE_HOME/tools/<name>/session.secret`), this user's regular file, 0600, made atomically, never printed; read at every start, so a restart keeps every open page's session and CSRF token | `lib/anfs/ui_kit/session_secret.rb` (`Anfs::UIKit::SessionSecret`) |
| A failed write says so where the person acted: a refusal (`refuse(status, message)`, `REFUSALS`), a token that does not check (403 `STALE_PAGE` with `anfs-reload: 1`) and a write's error (500, its line) are plain text (JSON to a fetch asking for it), shown before the form, in its dialog (`write_errors.js`: the message, and Reload for a page out of date); `plugin_act` with a block answers as the plugin says (the job and the request), `plugin_job(id, subject)` one of its jobs again | `lib/anfs/ui_kit/roda.rb`, `lib/anfs/plugin_routes.rb`, `public/write_errors.js` |
| The plugin host and loader: `Anfs::Plugin.define`, navs, sections, attentions, banners, branches, matchers, paths, a plugin's kinds (`kind ...`), reload in development | `lib/anfs/plugin*.rb`, `lib/anfs/plugin_routes.rb` |
| The kinds register: `Anfs::Kind`, `Anfs::KINDS` (each key one owner: the app or a plugin); core's kinds (`Anfs::CoreKinds`: sources, stacks, packages), which an app registers when it shows them | `lib/anfs/kind.rb`, `lib/anfs/core_kinds.rb` |
| Every kind's path from the kinds register (anfs-54g1f): `<noun>_path(id)` and Roda's `path(record)` for the SDK's typed results, `/<kind>/<id>` placed where the request is (`Anfs::RecordPaths.mount(app, kinds)`) | `lib/anfs/record_paths.rb` |
| The lister: the store kept current through the toolkit API alone, no bus (`Anfs::Lister`) | `lib/anfs/lister.rb` |
| The RPC client: `Anfs::RPC` on the Ruby SDK (`../ruby`), its reads through the client's cache (the SDK's `Anfs::SDK::Cache`; `rpc.models`, the client anfs-model reads through) | `lib/anfs/rpc.rb`, `lib/anfs/read_cache.rb` |
| List and show page parts: facets, the filter sidebar, sortable tables, the pager, crumbs, markdown, panels, row actions, jobs | `lib/anfs/{facets,sort,pager,store,jobs}.rb`, `lib/views/*` |
| The item graph (elk, anfs-m8uj0): `Anfs::GraphLayout` (where the cards and edges go: Backlog.md's `layoutFlow` ported, below), `Views::GraphMap` (the cards over the edges in one SVG, the independent and the unresolved, the selection's bar; a stacked list under 38rem of its own width) and the `graph` controller (the selection, the lit path, `?at=`) | `lib/anfs/graph_layout.rb`, `lib/views/graph_map.rb`, `public/graph.js`, `public/controllers/graph_controller.js` |
| The charts (elk Q6, Q11): `Anfs::Scales` (Backlog.md's `scales.ts` ported: nice ticks, the chart number, a linear scale, the smooth line and area), `Views::ChartFrame` (caption, note, legend of swatches and words, Show data as a table) and `Views::Charts` (`StackedBar`, `Sparkline`, `Histogram`, `Trend`: Phlex SVG on the server, a mark's colour its swatch's class, its `<title>` its tooltip; no donut or gauge), on the series tokens (`--series-1`..`3`, the dataviz skill's first three slots, validated on the card light and dark) and the states' | `lib/anfs/scales.rb`, `lib/views/chart_frame.rb`, `lib/views/charts.rb` |
| The peek: `Views::Peek`, a native dialog holding a Turbo frame of a record's page, opened by a `data-peek` link or the page's `?item=` (the `peek` controller); `Views::Segmented` (a page's views as links), `Views::Empty` (an empty state and its next step, ListTable's "nothing matches") | `lib/views/peek.rb`, `lib/views/segmented.rb`, `lib/views/empty.rb`, `public/controllers/peek_controller.js` |
| Search or jump to: `Views::Jump`, a native dialog in every page's Shell opened by ⌘K (Ctrl+K), its field filling a Turbo frame (`jump`) from the search plugin's page (dsm's answers it: the results by kind, All results); a page's own commands (`data-jump-command`) its first group while a row is selected; arrows, Enter, Esc (the `jump` controller, `public/jump.js`) | `lib/views/jump.rb`, `public/jump.js`, `public/controllers/jump_controller.js` |
| The layout: `Views::Shell` (top bar, tab bar, rail, keys help, theme) and its hooks; the rail (`Views::Rail`, `Rail::Menu`) and the plugins' nav (`Views::PluginNav`) | `lib/views/shell.rb`, `lib/views/rail.rb`, `lib/views/plugin_nav.rb` |
| The design tokens, the source of truth (anfs-1fws Q8): DTCG 2025.10 files, a base set, an accent modifier (`indigo`, the logo's and the default; `teal`; `blue`: the themes' `primary`, so links, the selected tab, focus and what can move) and a theme modifier (light, dark), built by `bin/tokens` into `public/tokens.css` (each colour `light-dark()`; `--accent <name>` another accent, `--out <file>` elsewhere, `--check` whether it is current); elk Q9's roles beside shadcn's names (`--paper`, `--ink-2`, `--ink-3`, `--line-soft`, `--you`, `--you-surface`, `--accent-strong`), the states' (`--state-ready`, `-active`, `-blocked`, `-waiting`, `-done`: the map's cards and legend, a list's state marks; each 4.5:1 on its surfaces, light and dark, the three hues apart under the dataviz validator's CVD checks), the radii (panel, control, chip), motion by kind, the faces (Geist and Geist Mono, self-hosted in `public/fonts/` with their `OFL.txt`: `--type-sans`, `--type-mono`, Tailwind's `font-sans` and `font-mono`; mono for ids, counts and dates); `.caption` and `.chip` | `design/tokens/`, `lib/anfs/tokens.rb`, `bin/tokens` |
| The theme and the scripts: Tailwind's entry, app.css, the Stimulus controllers, Turbo, the vendored libraries | `assets/app.tailwind.css`, `public/` |
| The installed web app (anfs-k8nhl): the badge (`badge_count` on the icon), the reload when another process serves the app (`Anfs::UIKit.boot`, `Views::Served`, sent by the page updates on connect), the service worker (the assets by content, the offline page, push notifications), "Notify me here" (the push controller) | `public/pwa.js`, `public/sw.js`, `public/offline.*`, `public/controllers/{badge,reload,push}_controller.js` |
| Health and telemetry: the request log, OpenTelemetry traces and logs, GlitchTip's errors, the Telemetry page | `lib/anfs/telemetry*.rb`, `lib/anfs/error_reports.rb`, `lib/views/telemetry.rb` |
| The reloader's side: what is stale (`Anfs::Stale`), the restart (`Anfs::Restart`) | `lib/anfs/stale.rb`, `lib/anfs/restart.rb` |
| Test support: FakeTools, ManualClock, FakeJobs, Latch, UiTest | `lib/anfs/ui_kit/testing.rb` |

**Routing is the path's** (the person, 2026-12-25; anfs-ucuop): where a page is (an organisation, a
space, a store, one resource, even which page's updates: `/updates/<show>`) is in its path and only
there; a GET param only filters, searches, sorts, pages or sets the view of the list the path names
(`Anfs::Facets`, `Anfs::Sort`, `Anfs::Pager`; `back=` carries a list's own view to a show page's
crumb). A list inside a place drops the facets the place fixes (`Facets.except("source")`), and a
cell whose value is a place links to that place's path, never to `?<facet>=` it.

## The RPC client works against either server

`Anfs::RPC` talks to the toolkit API through the SDK's client, and the protocol is one: core's
`anfs rpc` (a process per connection: launchd's `io.anfs.rpc` on macOS, TCP 127.0.0.1:47100, or
the pipe to `anfs rpc` on the host) and anfsd's resident server (faster: several requests in
flight on one connection, each answered as it is ready). `ANFS_RPC_URL` (tcp or unix, with
`ANFS_RPC_TOKEN`) picks the socket; with none it execs `anfs rpc`. The app does not know which
server it has, and needs neither anfsd nor NATS for it: the fleet's ui runs on `anfs rpc` alone.
`test/anfs/rpc_servers_test.rb` holds it against both kinds of server.

The bus (NATS) is not the toolkit's: pages fed by events are anfs's ui's own, shown when the bus
is installed.

## An app on it

```ruby
# lib/kit.rb: the SDK and the toolkit, vendored (bin/vendor-sdk, bin/vendor-ui-kit)
$LOAD_PATH.unshift(File.expand_path("../vendor/anfs-sdk/lib", __dir__),
                   File.expand_path("../vendor/anfs-ui-kit/lib", __dir__))
require "anfs/ui_kit"
Anfs::UIKit.configure(name: "fleet-ui", brand: "fleet", service: "fleet-ui", top: "",
                      root: File.expand_path("..", __dir__), plugins_env: "ANFS_FLEET_PLUGINS")

# app.rb
class App < Roda
  plugin :anfs_ui_kit
  opts[:store] = Anfs::Store.new
  opts[:hub] = Anfs::Hub.new
  opts[:jobs] = Anfs::Jobs.new(hub: opts[:hub])
  opts[:plugins] = Anfs::Plugins.new.mount(self)

  route do |r|
    check_host_authorization!
    kit_routes(r)
    # ... the app's pages, then its plugins': plugin_route(r, *plugins.at(segment))
  end

  def layout(title, show, content, updates: true) = MyLayout.new(title:, show:, nonce: page_nonce, content:, ...)
  def watch(show, params) = nil # the page updates a page follows (Anfs::UIKit::Watch)
end
```

The layout subclasses `Views::Shell` and overrides its hooks: `places`, `rail_menu`, `logo`,
`after_brand`, `indicators`, `top_place`, `place_count`, `tab_href`, `brand_href`, `search`,
`badge_count` (the number on the installed app's icon; none: cleared).
`test/support/mini_app.rb` is the smallest such app; kernel's `containers/fleet-ui` a real one.

The app's `public/` is served before the toolkit's: its icons and manifest are its own, and so is
its `offline.html` (the service worker's page when the host does not answer: say the app's own
command to start it). The service worker keeps only assets linked by their content and the
offline page's files; a page with data is never kept. Push: a page with the push controller
(`data-controller="push"`, `data-push-key-value` the host's VAPID public key,
`data-push-url-value` the app's route that POSTs `{endpoint, p256dh, auth, label}` and DELETEs
`{endpoint}`, a `button` target with `push#toggle`, a `status` target); the worker shows a push's
`{title, link}` and opens the link on this origin only, and puts its `app_badge` (`anfs notification send
--badge`: what waits on the person; 0 clears it) on the app's icon, so it is right while the app is
closed.

## Plugins

A package's ui plugin is a directory pcm mounts at `/plugins/<source>/<package>` and lists in the
app's variable (`_ANFS_UI_PLUGINS` for `plugins: ui.plugin` in container.yml, `ANFS_FLEET_PLUGINS`
for `fleet.plugin`), from the package's `meta: {ui: {plugin: ui}, fleet: {plugin: ui}}`. Installed:
shown; absent: hidden. A plugin may declare kinds, which the app then lists as its own:

```ruby
Anfs::Plugin.define("pcm", label: "Containers") do
  kind key: "containers", label: "Containers", tool: "pcm", args: %w[container list], id: "container",
       columns: { "Container" => "container" }, action: Anfs::Kind.toggle("container"),
       statuses: { good: { "running" => "Running: Down stops it." } }
end
```

Every kind of a document store has the ui's generic pages, from its schema (dsm's plugin: a list
whose columns and facets are its fields, a record's page with its front matter, body and links).
A plugin claims a schema's pages with its own, shown only where the store has the schema; a
store without it, or a schema no plugin claims, gets the generic ones:

```ruby
Anfs::Plugin.define("rsm", label: "Reports") do
  record_view("anfs/report") { |record, context| Views::Reports::Show.new(record:, context:) }
  record_list("anfs/report", label: "Reports") { |records, context| Views::Reports::List.new(records:) }
end
# the host: plugins.record_view(%w[anfs/report anfs/document], schemas: store_schemas) => a claim or nil
```

## Using it

The apps vendor it, as they vendor the SDK (no gem install, no image rebuild):
`containers/ui/bin/vendor-ui-kit ~/spaces/anfs/sdk [<ref>|--worktree]`, which writes
`vendor/anfs-ui-kit/VENDORED`. `anfs-ui-kit.gemspec` is there for a bundler install later.

## What came from where

- `lib/anfs/graph_layout.rb` is a port of Backlog.md 2.1.1's `layoutFlow` (`src/web/lib/flow-layout.ts`),
  MIT, "Copyright (c) 2025 Backlog.md": its notice is in the file's header. The item graph's, the
  peek's and the tokens' designs (their layout, spacing, colour roles, motion) are lifted from
  Backlog.md's web ui as designs, not code (elk, anfs-m8uj0, its research 8).
- `lib/anfs/scales.rb` is a port of Backlog.md 2.1.1's `src/web/components/charts/scales.ts`, MIT, its
  notice in the file's header; the charts' designs are lifted as designs.
- `public/fonts/` holds Geist and Geist Mono (the variable woff2s, as Backlog.md 2.1.1 ships them),
  under the SIL Open Font License 1.1 (`public/fonts/OFL.txt`, "Copyright 2026 The Geist Project
  Authors").

## Tests

`bin/test` runs Minitest and RuboCop in anfs's ui's dev image (`localhost/anfs-ui:dev`, which has
every gem), the SDK beside it at `../ruby`; `bin/test --host` with this machine's bundle.
`test/js` holds the scripts' tests under node (`node --test test/js`).
