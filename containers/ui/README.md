# anfs-ui

A local dashboard over the anfs tools. It runs each tool's list command with `--json`, shows the results, and updates open pages as they change. Packages can be installed and removed, containers and machines brought up and down, images built, spaces installed and removed, missing repositories cloned, skills synced, and sources with unpushed commits pushed (`anfs src push`), from their rows. Each runs as a background command listed on the Activity page (`/jobs`) with its output, newest first; that list is in memory, so a restart of the ui clears it.

Push is a plain `git push` (never forced) of a source whose status says `unpushed` (`dirty, unpushed` too: only the commits go). It asks first ("Push <source>?"), as Remove does. It runs where every command does: through the toolkit API, on the host, unattended (stdin `/dev/null`), so it succeeds only with credentials git can use without asking (an ssh agent's key, a credential helper). Otherwise it fails, and Activity shows the failure with what git printed.

**Four places** (anfs-xhlj S1 B). **Home** (`/`) is what needs you, in order: what waits on you (a plugin's attention: Items' Waiting on you, its first three and how many more), what is **Broken** (a status in a bad tone: a missing repository; the bus down; a plugin that did not load; commands that failed today), what is **Behind** (a status in a warn tone: outdated packages, unpushed or dirty sources, partial spaces), each line a link to the list filtered to it; then one compact row of counts per kind. On a quiet day it says "Nothing needs you." **Work** is the plugins' pages (Items), its count what waits on you. **System** (`/system`) is every kind: a card each (its count, a bar of its statuses, each status a link), then sources against kinds (the old Overview's table); on a desktop System is also a menu of the kinds (ruby_ui's DropdownMenu). **Activity** is what happened: Commands (`/jobs`) and Events (`/events`), as two tabs. On a desktop the places are the top bar; on a phone the top bar keeps the brand, the bus (a dot; "Bus down" in words when it is) and the theme, and the places are a **tab bar at the bottom** (56 px targets, clear of the home indicator), so nothing is ever off the edge of the screen; there Work opens what waits on you when something does.

**Installed on a phone's home screen** it is a web app: `public/manifest.webmanifest` (standalone), `icon-192.png`, `icon-512.png` (also maskable), `apple-touch-icon.png` (180 px; all made from `public/icon.svg`), `theme-color` per scheme, `viewport-fit=cover` with the safe-area insets on the bars. On a touch screen every input is 16 px (iOS zooms on a smaller one), there is no double-tap delay or tap flash, and `prefers-reduced-motion` turns transitions off. Colours: muted text is 4.8:1 on the page (WCAG AA), a bar's neutral segment 3:1; one accent (indigo: `--accent`, ruby_ui's `primary` and `ring`) marks selection, focus, links in text and the current place, never a status; green, amber and red are only for status. A status is a badge only when it needs attention (warn, bad) or is alive (running); a normal state (clean, installed, ok) is quiet text (`Views::Badge`). Every page starts with a skip link to `main`.

**Open on your phone** (anfs-cy0m): System has a section (`/system#phone`; also the last entry of System's menu) with this ui's tailnet address, a QR code of it (`Views::QRCode`: the [rqrcode](https://github.com/whomwah/rqrcode) gem's modules as one inline SVG path, black on white in either theme), a Copy button (the `copy` controller; `public/phone.js`) and how to add it to the Home Screen (iPhone in Safari, Android in Chrome). Home has a one-line version, closed for good by its × (the `dismiss` controller, `localStorage`). The address is stack/tailscale's `tsm serve list` (what `tailscale serve` publishes from this host, a read that package declares for the toolkit API: `meta.rpc`), through `Anfs::Tailnet` (`lib/anfs/tailnet.rb`: read on the first page that asks, kept 60 s, then read again behind the page, which re-renders when it changed): the ui's own URLs are the entries whose target is the port it is published on (`ANFS_UI_PORT`, else `PORT`), the rest (a VM's ui on `:8443`) are listed apart, folded. It warns when the address is on Funnel (the internet), when Tailscale is stopped, and when `ANFS_UI_HOSTS` lacks the name (the ui would refuse the phone). Not served, it says how (`tailscale serve --bg <port>`, tailnet only, never funnel; anfs-c0gi automates it); no tsm, `ppm install stack/tailscale`. The ui only reads: it never changes tailscale (who may write from the tailnet is anfs-4ojg's). **From a terminal**: `tsm serve ls` prints the same URLs (`tsm serve ls --json`: each with its target's `port`).

A kind's page lists the rows that need attention first (bad, then warn), then the healthy, then the rest; the **absent** ones (not created, not installed, available) are hidden until **Show all N** (`?all=1`, kept in the address), or a `status:` filter asks for them, and the count says "1 of 17".

**Long lists page** (anfs-i1rk): a kind's page, Events and Commands (Activity), and a plugin's list (Items) show 50 rows a page, `?page=2`, and `?per=` from 1 to 200 (anything else is 50), in the address beside the page's filter. One way everywhere: `Anfs::Pager` (`lib/anfs/pager.rb`) does the maths with [pagy](https://ddnexus.github.io/pagy/) 43 (`Pagy::Offset` over the array, through its Rack-free `Pagy::Method` with the request as a Hash: no Rails, none of pagy's HTML helpers), and `Views::Pager` draws it with ruby_ui's `Pagination`: "51–100 of 307 items", Previous, the page numbers (pagy's series: 1 … 7 8 9 … 20, the current one `aria-current="page"`) and Next, links Tab reaches, `[` and `]` as Previous and Next; on a phone "Page 2 of 7" between Previous and Next, 44 px targets. A list that fits one page shows no pager; a page past the last says so and links the last. Links keep the page's other params (page 1 and the default per left out), and a changed filter starts at page 1. A kind's filter is the server's: the words (`?q=`) and Show all (`?all=1`) are applied before the paging (each word in a row's text or its `source:` `status:` `category:` tokens); typing hides this page's rows at once, then after a pause fetches the page again with them (a Turbo morph: the field keeps the focus), and the count and Show all are the server's. A grouped kind (Packages) pages its rows in their groups' order, the groups within the page, a group's header counting all of it. Sorting by a header sorts the whole list before it is paged (below). The event stream renders the page it was opened with (the layout puts the page's `q`, `all`, `page`, `per`, `sort`, `dir` and a detail page's `back` on its address), and an action answers with the page it was posted from (the row's form sends it as `back=`). Events keeps the latest 500, Activity 200, in memory. Packages open the source groups with something to do (outdated) until you close one, which is remembered. The command a list is read with and when it last changed are in the `?` beside the title.

Every time is shown in the browser's own zone, wherever the page is opened from (another Mac, a phone): the server writes `<time datetime="<UTC ISO 8601>">` with UTC text as the fallback, and the `local-time` controller (`public/local_time.js`) rewrites it with `Intl.DateTimeFormat`: the time alone today, else the date and time; the tooltip has the full date, time and zone. The container runs in UTC and needs no `TZ`. Sorting reads each cell's ISO value, never the text shown.

**A long list sorts on the server** (anfs-6vcb): a kind's page, Events and Commands sort by the header clicked, the whole list (after the filter) and then the page, so page 2 continues page 1: `?sort=<column>&dir=asc|desc` in the address beside the filter and the page (`Anfs::Sort`, `lib/anfs/sort.rb`). A header is a link (`Views::SortHead`, on ruby_ui's `TableHead`: Tab reaches it, it works without JS): its first click is A to Z (a time's: the newest first), the sorted column's the other way, from page 1, every other param kept; the sorted column says so with `aria-sort` and an arrow, the others show a faint ⇅ on hover and focus. Versions sort by version (0.10.0 after 0.9.0), times by time, numbers by number, text without case and naturally (item2 before item10), blanks last either way, ties in the list's own order. Nothing chosen, the list's own order stands (attention first; the newest first). A grouped kind (Packages) sorts within each group. The order rides with the pager's links, the filter's fetch, the event stream (`sort`, `dir`) and an action's `back=`. On a phone, where the headers are hidden, two selects above the table (`Views::SortSelect`: the column and the order, sent on change by the `sort-form` controller; a Sort button without JS) make the same choice. ruby_ui 1.6's `DataTable` and `DataTableSortHead` were the first choice and do not fit: the sort head cycles asc, desc, none, sets no `aria-sort`, puts no attributes on its link (a plugin's Turbo frame) and replaces its class, and the DataTable is a frame and a div the pages already have. System's small tables (not paged) keep the browser's sort (`Views::Sortable`, the `sort` controller, `public/sort.js`: the choice kept per table in `localStorage`).

**Breadcrumbs** (anfs-6vcb): a detail page says where it sits with ruby_ui's `Breadcrumb` (`Views::Crumbs`): a command's page is Activity › Commands › the command, a plugin's (an item) Work › Items › its id. The list's crumb goes back to the list as it was (its filter, order, grouping and page): the list's links carry it as `?back=<path?query>` (the referrer policy is no-referrer, so the browser does not say), and `Anfs::Back` takes only a path on this site that the page allows (no scheme, host, `//`, backslash or fragment; else the plain list); Esc goes there too (`data-keys-back`). One line on a phone: the crumbs before the last truncate (their text in a tooltip), the last keeps most of the line. core has no detail page for a package, a container, a machine or an event yet (their rows are the record); one gets the same crumbs when it comes.

It ships as a pcm service of core (`containers/ui`), started (running) by the `chorus` stack (stack's `stacks/chorus`, with core/nats, core/anfsd and stack/chorus); the base, `core/system`, runs no background process. **The bus is a dependency**: `container.yml`'s `depends: [nats, anfsd]` has pcm install core/nats and core/anfsd (`ppm install --if-missing --by container:core/ui`) before it starts the ui, so `pcm up ui` on the base brings the bus too, and `pcm remove ui` lets go of them (removed once nobody else asks). In the container it reaches the tools through the toolkit API (`anfs rpc`, core AGENTS.md "The toolkit API"), and hears what changes from the bus (core/nats and anfsd, core AGENTS.md "The bus").

Every Status header has a `?` in a circle beside its label (Spaces' Note too): it opens what each value the column can show means and what to do about it (`stale`: what changed since the build, and that Build makes it again). It is the browser's own popover: a click outside or Esc closes it, Tab reaches the `?`, and the `help` controller places it under the button (centred without JS). On a phone, where the headers are hidden, the same `?` sits under the Sort control. The meanings are each kind's `statuses:` in `lib/anfs/kinds.rb` (by tone: they are the badges' colours too) and `Anfs::Jobs::STATUSES` for Activity; a spec holds each kind's to every status core AGENTS.md's keys table lists for its command.

Packages are grouped by source, in the sources' order: a row per source (its name, how many packages, how many of each status) opens and closes its packages (`accordion` controller). The groups open are kept per browser (`localStorage`), so an update's re-render and the next visit keep them; without JS every group is open. Typing a filter opens the groups it matches in and hides the others; clearing it brings back the groups as they were. Sorting sorts within each group. A package's categories (`categories:` in its package.yml) are tags in the Categories column, filterable as `category:<name>`, and hovering (or focusing) its name shows its description (`description:`), with the browser's title as the fallback without JS.

The accordion is still the ui's own (ruby_ui's Accordion's pattern in its Phlex markup and app.css, on a table's `<tbody>` so the groups stay one sortable, filterable table); pages move to ruby_ui gradually (below).

## Styles: Tailwind and ruby_ui

The ui is styled by Tailwind CSS 4 and [ruby_ui](https://rubyui.com)'s Phlex components (decided 2026-12-16), beside its hand-written `public/app.css`, which keeps working while pages move over one at a time.

- **No Node.** Tailwind is the `tailwindcss-ruby` gem, which ships Tailwind's standalone binary. `bin/tailwind` builds from `assets/app.tailwind.css` (Tailwind's theme and utilities, no preflight: its reset would restyle every page app.css styles; `@source` the ui's `views/`, `lib/`, `app.rb`, `plugin_routes.rb`), adding the sources only known when it runs: ruby_ui's components in the installed gem, and **every plugin in `ANFS_UI_PLUGINS`**, so a plugin's classes exist. It writes `$TMPDIR/anfs-ui/tailwind.css` (`ANFS_UI_TAILWIND_CSS`; `/app` is read-only), served at `/tailwind.css`.
- **The cascade** (`public/styles.css`, linked first): `@layer app, theme, base, components, utilities`, app.css imported into `app`, the lowest, so a utility class (a ruby_ui component's) wins over an app.css element rule (`button`, `th`). A plugin's `plugin.css` stays outside the layers and wins over both. ruby_ui's colour names (`bg-background`, `text-muted-foreground`, `border-border`, …) are mapped in `assets/app.tailwind.css` onto app.css's variables (`--surface`, `--text`, `--muted`, `--line`), so its components match the pages and follow dark mode (the system's, or the nav's toggle); its own `:root` block is not used (its `--muted` is a background, app.css's a text colour).
- **Starting** (`bin/serve`, the Containerfile's CMD in both targets, and on the host): `bin/tailwind` once, then Puma. **Development** adds `bin/tailwind --watch` beside Puma. A watcher inside the podman machine on macOS never hears an edit made on the host (no inotify across the mount), so each page also rebuilds the CSS first when a ui or plugin source is newer than the build (`Anfs::Styles.refresh`, ~150 ms), and the layout links it as `/tailwind.css?v=<mtime>` with `data-turbo-track="reload"`, so a new build reloads the page at the next visit: edit a view's classes, reload, see them.
- **Release**: the CSS is built at image build (`public/tailwind.css`) **and again at every start**, because plugins are mounted at `/plugins` when the container runs, after the image was built: a CSS built only at image build would miss every plugin's classes. The image's build is the fallback when the start's fails (`Anfs::Styles.file`); with neither, the pages have app.css alone.
- **ruby_ui** (1.6, with `tailwind_merge`): its gem's own require defines nothing (its generator is Rails-only), so `lib/anfs/ruby_ui.rb` makes `RubyUI` a `Phlex::Kit` and requires every component from the gem (not `Codeblock`, which needs rouge). A view does `include RubyUI` and calls them by name, `Badge(variant: :outline, size: :sm, class: "px-0") { "ready" }` (classes merged: yours win), or `render RubyUI::Badge.new(...)`. A component's Stimulus controller works only when it is copied from the gem into `public/controllers/ruby_ui/` (imports pointed at `public/vendor/`, no import map) and registered in `app.js` as `ruby-ui--<name>`; until then its `data-action`s do nothing. Copied: `combobox` (with `@floating-ui/dom`, vendored in `public/vendor/floating-ui/`), `toggle`, `dropdown_menu` (System's menu; one change, marked: Escape closes it) and `theme_toggle` (the nav's dark/light switch: `.dark` or `.light` on `<html>`, kept in `localStorage.theme`, put back before the paint by `public/theme.js`; none chosen is the system's). Known gaps of 1.6: DataTableSearch's controller submits only on `input` (a select needs your own), DataTable's frame takes no attributes (render the `turbo-frame` yourself for `data-turbo-action="advance"`), its sort and page links target `_top`, DataTableSortHead replaces `class` instead of merging, its pagy adapter calls `pagy.items` (gone in pagy 9).

## Plugins

Other packages add pages (anfs-skck). A package declares `meta: {ui: {plugin: <dir>}}` in its package.yml (a directory inside it, not under `home/`; stack/chorus's `ui/` is the Items pages); `container.yml`'s `plugins: ui.plugin` has pcm mount each installed one read-only at `/plugins/<source>/<package>` and list them in `ANFS_UI_PLUGINS` (core AGENTS.md "pcm: containers"). Installing or removing one takes `pcm up ui` (the container is recreated). A plugin's directory:

| Path | What |
|---|---|
| `plugin.rb` | `Anfs::Plugin.define("items", label: "Items") { ... }`, once (`lib/anfs/plugin.rb`) |
| `views/` | Phlex, under `Views::<Name>`; loaded before `plugin.rb`, reloaded on change in development as the ui's are |
| `lib/` | its own Ruby, required by `plugin.rb` (`require_relative`); in development a changed file is loaded again, then `plugin.rb` (`Anfs::Plugins#refresh`, on every request): no restart |
| `public/` | served at `/plugins/<name>/`; `index.js` and `plugin.css`, when there, are added to every page |
| `spec/` | its specs, run with the ui's bundle: `bin/plugin-spec <dir>` |

What `define`'s block gives:

- `nav label, path, count: -> { n }`: the plugin's pages; the first plugin's first page is where Work goes, and the counts (kept 30 s) are Work's count; on a phone Work opens the first entry whose count is not zero. A plugin shows its own pages as tabs (`Views::PageTabs`).
- `attention label, path { [Anfs::Plugin::Line.new(text:, href:, note:)] }`: a section of Home's "needs you" (Items: Waiting on you), its lines most urgent first (the first three shown, then how many more), kept 30 s; none, no section.
- `routes { |r| ... }`: Roda routing under the plugin's prefix (its name; refused when the ui or a kind has it: `stream events jobs up plugins`, the kinds' keys), inside the host check. The block runs in the app: `plugin` is the plugin, `plugin_page(title, component)` renders a page in the layout (its nav, keys, CSP), `response.set_cookie` keeps a setting per browser. Roda's `all_verbs`, `symbol_matchers`, `path` and `typecast_params` are loaded (a param of the wrong shape answers 400), as anfs's standard "Roda apps" (the anfs-dev docs, `standards/roda-apps.md`) asks.
- `branch(prefix) { |r| ... }`: another top-level resource of the plugin's, its routes as `routes`' under `/<prefix>` (Roda's convention: a resource with a page of its own is a top-level path, chorus's `/units/:unit` and `/docs`, not under the plugin's own name), refused as a name is (the ui's, a kind's, another plugin's or its branch's). The page's nav and failure page are the plugin's.
- `read(tool, *argv)`: the tool's `--json`, any shape (`Anfs::CLI#read`, beside the list-only `run`), through the toolkit API or from `ANFS_BIN`, kept 15 s and forgotten when a command started from the plugin ends. Older than 15 s (up to 10 minutes) it is still served at once while it is read again in the background (stale while revalidate), so a page waits for a slow tool (`chorus list`: seconds) only on its very first read. A tool outside the toolkit is reachable only as its package's `meta.rpc` allows (core AGENTS.md "The toolkit API").
- `matcher name, regexp { |*captures| value }`: a named matcher, Roda's `symbol_matcher` on the app (core/ui loads `symbol_matchers`), so a route matches by name, `r.is(:item_id) { |id| ... }`, never with a regexp of its own; the block (optional) converts the captures, nil a 404. `path(name) { |*args| "/..." }`: a named path, Roda's `path` on the app, `item_path(id)` in the routes; in a view through its context (`context[:app].item_path(id)`: every returned component is rendered with the app as `context[:app]`), and outside a request (an attention's lines) as `paths.item_path(id)`. Both are the plugin's own names: Roda's (`d`, `w`, `rest`) or another plugin's is refused at load.
- `action name { |params| argv or nil }`: what a write runs. A write is a route of the plugin's own, the verb on the resource (`all_verbs` is loaded: `r.patch`, `r.delete`), which calls `plugin_act(name, subject)`: the block gets the request's params with `subject`, and the argv it returns runs as a job (Activity lists it); nil, or anything not an array of strings, is 422. The ui's checks come first: same origin, the session's CSRF token (`route_csrf`, one token per session: the layout's `<meta name="csrf-token">`, which Turbo sends as `X-CSRF-Token` with a form whose `method` is `patch`; or a `_csrf` param), local unless `ANFS_UI_REMOTE_ACTIONS=1`: else 403. The answer is a Turbo Stream into `#plugin-flash` (put `Views::PluginFlash.new` on the page); when the job ends the page is refreshed in place (a Turbo morph, the scroll kept). Chorus's: `PATCH /items/:id` with `state=` or `priority=`. (Until core/ui 0.16 a plugin's actions were `POST /<name>/action` with `verb=`; that path is gone.)

What every plugin may use: Tailwind's utilities and ruby_ui's components (`include RubyUI`; "Styles" above: a plugin's files are scanned, so its classes exist), `Views::Markdown.new(text)` (GitHub-flavoured: kramdown with kramdown-parser-gfm, so hard-wrapped text reads right: a list right after a line, a code span across a wrap, a line break a space, no smart typography; a table in its own scroll box, `.markdown-table`; raw HTML in the text is shown as text, `javascript:` and other addresses dropped, ``` fences, task boxes), `Views::Sortable`, `Views::Help`, `Views::Clock`, `Views::PluginFlash`, `Views::Crumbs` (with `Anfs::Back` for its way back), a long list's order (`Anfs::Sort` over the list, then `Views::SortHead` per header and `Views::SortSelect` for the phone), a long list's pages (`Anfs::Pager.new(rows, path:, params: r.GET)`, then `render Views::Pager.new(pager:, noun: "items", link: {turbo_frame: ...})`: above), the filter controller (`key:value` words over a row's `data-tokens`), badges (`badge tone-good|warn|bad|mute`), and the keyboard layer: every page's `<body>` has the `keys` controller (`public/controllers/keys_controller.js`, `public/keys.js`): J/K (and the arrows) move through the page's `data-keys-row` elements (`aria-selected`, a `keys:select` event on the row), Enter opens the selected one (`data-href`, else its first link), `/` goes to the filter, `?` lists the keys, Esc leaves a field, closes a popover or goes to the page's `data-keys-back`; any element with `data-key="s"` (`"mod+k"`, `"mod+shift+."`: ⌘ or Ctrl) and `data-key-label` is clicked by its key, the selected row's first. A plugin's `public/index.js` imports the ui's Stimulus application (`import { application } from "/app.js"`) and registers its controllers as `<name>--<controller>`. A plugin brings no gems: one it needs goes into this Gemfile, reviewed here. One that fails to load is skipped, named on Home (Broken) and System with its error. A page that raises (a plugin's or the ui's) answers 500 with what broke, where, and what to do (`Views::Failure`): the restart, `pcm down ui && pcm up ui`, or for a missing gem the rebuild, `pcm build ui && pcm up ui`.

On the host, `ANFS_UI_PLUGINS` is set by hand: `ANFS_UI_PLUGINS=~/.local/share/anfs/sources/stack/packages/chorus/ui bin/serve`.

## Run

```sh
pcm up ui               # http://localhost:9292 (bound to 127.0.0.1 only)
pcm down ui && pcm up ui   # after an edit to app.rb or lib/ (views/ and a plugin's code reload); every page says so
                           # while it is needed (Anfs::Stale: container.yml's version, or app.rb and lib/ changed)
# after a Gemfile change the dev image needs building again; pcm up then makes the container
# again on the new image (a container on an image its tag no longer names is recreated)
pcm build ui && pcm up ui
```

Where it listens is `.env.schema` (`varlock load --path .` checks it). Overrides go in `~/.config/pcm/containers/ui/local.env`, then `pcm up ui` (it recreates the container when its environment changed):

```sh
# every interface: the LAN can reach it. There is no login, so name what you browse to
ANFS_UI_BIND=0.0.0.0
ANFS_UI_HOSTS=mymac.local,192.168.1.20
# or one address only (the Mac's LAN IP, a tailscale IP): ANFS_UI_BIND=100.64.0.7
```

| Variable | Default | Purpose |
|---|---|---|
| `ANFS_UI_BIND` | `127.0.0.1` | Host address the port is published on; on macOS podman's VM forwards it to the host |
| `ANFS_UI_PORT` | `9292` | Host port (the container's is 9292) |
| `ANFS_UI_HOSTS` | none | Names and IPs you browse to, when not localhost |
| `ANFS_UI_REMOTE_ACTIONS` | `0` | `1` lets other machines run commands. No login, and the container holds the toolkit's write grant |
| `ANFS_UI_BUS_URL` | `nats://host.containers.internal:47222` | Where the container reaches NATS; change it only with `ANFS_NATS_PORT` in `nats.local.env`. NATS listens on the host's loopback: on macOS gvproxy reaches it there, on Linux core/podman's `containers.conf.d/50-anfs.conf` maps `host.containers.internal` to it (pasta's `--map-host-loopback`) |

The reader's password is not a setting: `compose.yml` mounts core/nats's own `~/.local/state/nats/users/reader` read-only at `/run/secrets/anfs-bus-reader` (allowed by `x-pcm.allow_mounts`); core/nats, installed first, makes it. It is never in the image, the environment or a log.

Or on the host, for quick work on it with the tools reachable:

```sh
bundle install
bin/serve               # the styles (bin/tailwind), then puma: http://localhost:9292, on the host's bus
```

**The tools, two modes, one switch** (`Anfs::RPC.from_env`): with `ANFS_RPC_URL` set (`tcp://host:port` or `unix:///path`; pcm sets it from `container.yml`'s `toolkit: write`) every list and command goes through the toolkit API: lists as `{"run":[...]}`, commands as a stream with `yes`. The token line goes first when `ANFS_RPC_TOKEN` is set. Without it the tools run from `ANFS_BIN` (on the host). With neither, every panel says the tools are not reachable. A command that needs a terminal (exit 77) shows "Run this in a terminal: <command>"; a write refused under a read grant says so.

**What changes, from the bus** (`lib/anfs/bus.rb`, `poller.rb`): the ui is NATS's `reader` user, with the durable consumer `ui` on stream `ANFS` (every `anfs.>` subject, `anfs.<scope>.<type without io.>` for every layer, e.g. `anfs.host.anfs.container.started`; made once, new events only; the type is read from the event, never the subject), and each event updates the kind it names and nothing else:

| Event | Updates |
|---|---|
| `container.started`, `.created`, `.died`, `.stopped`, `.paused`, `.unpaused`, `.removed` | the service's row in Containers (`data.pcm`), from the event's data: no command |
| `podman.connected`, `podman.disconnected` | Containers: one `pcm list` |
| `source.updated` | Sources: one `anfs src list` |
| `lease.claimed`, `.released`, `.expired` with subject `coordinator` | the space's Coordinator in Spaces (by the id in its source), from the event: no command. Claimed is the actor, `working`; released is free |
| the rest (`report.*`, `run.*`, `pod.*`, `container.health`), and every other layer's (`io.cnfs.*`: shown by its short type, `cnfs.partitia.report.filed`, its space from `/cnfs/spaces/<id>/...`) | only the Events page |

Reads and re-renders an event causes are coalesced: the first at once, then at most one per kind every 2 s. Every kind is also listed every 5 minutes (`Anfs::RECONCILE`), and when a command run from here ends; Spaces with `wsm lease list`, for each space's coordinator (its holder and status: `claude:5a52b1c0 (listening)`; a renewal is no event, so a holder that went on to listen reads `working` until that list). Stacks, packages, images, machines, spaces, repositories and skills have no events yet, so a change made in a terminal shows at the next of those. The bus **unreachable** (down): the overview and the Events page say so, with why, `anfs bus status` to see why on the host ("cannot connect to nats://…:47222 (is it running? anfs bus status): Connection refused"), and the next try (1, 2, 5, 10, 30, then every 60 s), and the 5-minute lists go on. The bus **broken** (the reader's password missing or unreadable: core/nats is broken or half-installed): "Bus broken: … reinstall it (ppm install -r core/nats), then pcm down ui && pcm up ui", looked for again every 60 s, and the 5-minute lists go on. Neither says to install anything: the bus comes with the ui. The stream removed and made again (by hand, with anfsd stopped): the pull on the deleted consumer fails, the ui is unreachable until anfsd makes `ANFS` again, then makes `ui` again (new events only) at its next try; no restart. The password is never logged.

## Telemetry

Traces to stack/telemetry's collector (anfs-37q5x), off by default. On: `ANFS_UI_OTLP_ENDPOINT=http://host.containers.internal:4318` in `~/.config/pcm/containers/ui/local.env` (the host's loopback, macOS and Linux), `pcm up telemetry`, then `pcm down ui && pcm up ui`. compose.yml passes it as `OTEL_EXPORTER_OTLP_ENDPOINT` with `OTEL_SERVICE_NAME=anfs-ui`; it is not an `x-pcm.depends_on`, so the ui never starts telemetry. Empty, `config.ru` loads nothing of OpenTelemetry.

On, `Anfs::Telemetry` (`lib/anfs/telemetry.rb`) configures OpenTelemetry's SDK with the OTLP/HTTP exporter and uses the Rack instrumentation's middleware (`Rack::Events`): one SERVER span per request (`GET`, `url.path`, `http.response.status_code`; a 404 is a span, not an error), `/up` and `/stream` untraced (the heartbeat, and a stream that never ends). The `error_handler` puts the exception on the request's span and makes it an error, as it answers the 500 itself. In Tempo (Grafana, Explore): `{ resource.service.name = "anfs-ui" && status = error }`.

**The collector down** costs a request nothing (measured with the endpoint on a closed port: 2.5 against 2.7 ms median for single requests, 3.0 against 4.0 ms under 16 concurrent clients, which is the span itself, collector or not; memory flat after the first load, about 25 MB more than off for the SDK and the queue; boot as usual):

| | What happens |
|---|---|
| A request | Its span ends into the BatchSpanProcessor's queue (a mutex, no I/O); export is the processor's own thread, never a request's |
| The queue | 2048 spans (`OTEL_BSP_MAX_QUEUE_SIZE`); full, the oldest are dropped. Exported every 5 s, 512 at a time |
| An export | The SDK retries a refused or timed-out connection up to 5 times, sleeping `rand(2**n)` s. Our 5 s timeout (`OTEL_EXPORTER_OTLP_TIMEOUT`; the processor's own 30 s otherwise) stops new tries, but not a sleep already begun: an export took 5 to 17 s against a closed port. The batch is then dropped |
| The log | The SDK logs every failed batch; ours logs a warning at most once a minute: `OpenTelemetry: Unable to export 512 spans (and 6 more since the last)` |
| Stop | `at_exit` gives the last batch 2 s: `podman stop` took 3 s (Puma's 1 s, then 2 s), against 0.2 s off |
| Boot | The exporter connects at its first export, not at start |

## The image

`Containerfile` has two targets:

| Target | What |
|---|---|
| `dev` | Ruby and the gems (`bundle install` from `Gemfile.lock`, Tailwind's binary among them), no app source. `compose.yml` builds it and mounts this directory read-only at `/app`, with `RACK_ENV=development`; `bin/serve` builds the styles, watches them and starts Puma |
| `release` | `dev` plus `COPY . /app`, `RACK_ENV=production`, the styles built into `public/tailwind.css` (the fallback); `bin/serve` builds them again at start, with the plugins: what a published image will be |

Gems are in the image (`/usr/local/bundle`) and puma writes only under `/tmp`, so `/app` stays read-only. In development `config.ru` reloads `views/` when a file changes (rack-unreloader), so a view edited on the host shows on the next request; ruby_ui's components are required before them, outside the reloader (a view subclasses one). A plugin's `views/`, `lib/` and `plugin.rb` reload too (Plugins above). `app.rb` and `lib/` hold the store, the hub and the poller's threads, which a reload would orphan: restart for those.

| Variable | Default | Purpose |
|---|---|---|
| `HOST` | `localhost` | Address to bind; `0.0.0.0` for every interface |
| `PORT` | `9292` | Port to listen on |
| `ANFS_UI_PORT` | `PORT` | The host port it is published on (compose passes pcm's): its tailnet address is the `tailscale serve` entry whose target has it |
| `ANFS_UI_TAILWIND_CSS` | `$TMPDIR/anfs-ui/tailwind.css` | Where `bin/tailwind` writes the built CSS and the app reads it |
| `ANFS_RPC_URL` | none | The toolkit API: `tcp://host:port` or `unix:///path`. Set, it replaces `ANFS_BIN` and `anfs.log` |
| `ANFS_RPC_TOKEN` | none | Sent as the first line, `{"token":"..."}` (the macOS listener) |
| `ANFS_BIN` | `~/.local/bin` | Where the tools are without `ANFS_RPC_URL`; when one is not there its panel says the tools are not reachable |
| `ANFS_UI_HOSTS` | none | Extra host names to answer to, comma-separated (required whenever it is reached by another name) |
| `ANFS_UI_REMOTE_ACTIONS` | off | `1` lets other machines run commands, not only view. There is no login |
| `ANFS_BUS_URL` | `nats://127.0.0.1:<~/.local/state/nats/port>` | The bus (compose sets it from `ANFS_UI_BUS_URL`) |
| `ANFS_BUS_USER` | `reader` | Its user |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | none | Telemetry: the collector's OTLP/HTTP base URL (compose sets it from `ANFS_UI_OTLP_ENDPOINT`); unset, off |
| `ANFS_BUS_PASSWORD_FILE` | `~/.local/state/nats/users/reader` | The file holding its password (in the container `/run/secrets/anfs-bus-reader`) |

## Test

```sh
bundle exec rspec       # the bus's specs also run against a throwaway nats-server when one is on PATH,
                        # and sort_spec runs node --test spec/js (sort.js, local_time.js, place.js, keys.js, phone.js) when node is
bundle exec rubocop
# or in the dev image, without the gems on the host:
podman run --rm -v "$PWD":/app:ro localhost/anfs-ui:dev sh -c 'bundle exec rspec && bundle exec rubocop'
# a plugin's specs and RuboCop, with this ui's bundle (the dev image; --host: here)
bin/plugin-spec ~/.local/share/anfs/sources/stack/packages/chorus/ui
```

`spec/plugin_helper.rb` is what a plugin's specs require: `plugin_app(dir) { |argv| data }` loads the plugin with its reads answered by a `FakeAPI` (the block gets each request's argv; record the tool's real `--json` as fixtures), `plugin_jobs.started` is what its writes started, `write(path, params)` sends a PATCH (`method: :delete`, ...) as this machine, same origin, with the session's CSRF token (read from the plugin's first page). The ui's own suite holds the seam with `spec/fixtures/plugins/hello` (nav, matcher, path, route, read, a PATCH write, assets; `broken` fails to load).

## Layout

| Path | What it is |
|---|---|
| `app.rb` | Roda app: plugins and every route |
| `config.ru` | Starts the bus and the poller; reloads `views/` in development |
| `Containerfile`, `compose.yml`, `container.yml` | The pcm service: image targets, how pcm runs it, its manifest |
| `event_stream.rb` | The SSE connection that pushes Turbo Streams |
| `lib/anfs/kinds.rb` | The table of asset kinds: command, interval, status and what each means, source, columns, grouping |
| `lib/anfs/cli.rb` | Runs a tool and parses its JSON |
| `lib/anfs/store.rb`, `hub.rb`, `poller.rb` | Cache, fan-out, and the refresh threads; what an event updates |
| `lib/anfs/bus.rb`, `bus_config.rb`, `bus_status.rb` | The bus: the consumer, its backoff, its state for the pages |
| `lib/anfs/container_rows.rb` | Containers kept current from container.* events |
| `lib/anfs/coordinators.rb` | Each space's coordinator (Spaces' Coordinator column) from `wsm lease list` and lease.* events |
| `lib/anfs/coalescer.rb`, `event_log.rb` | The 2 s guard for re-renders; the latest events for `/events` |
| `lib/anfs/tailnet.rb`, `views/phone.rb` | Where the ui is on the tailnet (`tsm serve list`), and System's "Open on your phone" with its QR code |
| `lib/anfs/telemetry.rb` | Traces to the telemetry stack, when `OTEL_EXPORTER_OTLP_ENDPOINT` is set ("Telemetry") |
| `lib/anfs/jobs.rb` | Commands that change something, run in the background: a kind's row action, or any owner's argv (a plugin's) |
| `lib/anfs/plugin.rb`, `plugin_routes.rb` | Plugins: the loader, `Anfs::Plugin.define`, and the app's side (routes, pages, actions) |
| `bin/plugin-spec`, `spec/plugin_helper.rb` | A plugin's specs, with the ui's bundle |
| `bin/serve`, `bin/tailwind`, `assets/app.tailwind.css`, `lib/anfs/styles.rb`, `lib/anfs/ruby_ui.rb` | Styles: how the ui starts, the Tailwind build, where it is, ruby_ui's components ("Styles") |
| `views/` | Phlex components (`Views::Markdown`, `Views::PluginNav`, `Views::PluginFlash` for plugins); `Views::SortHead` and `Views::SortSelect` (sorting.rb) a long list's server sort (`Anfs::Sort`, `lib/anfs/sort.rb`); `Views::Crumbs` a detail page's breadcrumb (`Anfs::Back`, `lib/anfs/back.rb`, its way back); `Views::Sortable` (components.rb) makes a small table sortable in the browser: `sortable_table(key)`, `sort_header(label, type:, help:)`, cells' `data-sort-value`; `Views::Help` a column's popover; `Views::Clock#clock(time)` writes a time for the browser to show in its zone |
| `public/` | CSS (`styles.css`: the layers; `app.css`), the Stimulus controllers (filter, sort, sort-form, local-time, accordion, help, tip, keys, copy, dismiss; ruby_ui's in `controllers/ruby_ui/`), `keys.js` (what a key is called), `sort.js` (how values compare), `local_time.js` (how times show), `place.js` (where a popover or tooltip goes), `phone.js` (copy, a hint closed), vendored Turbo 8.0.23, Stimulus 3.2.2 and Floating UI 1.8.0 (`vendor/floating-ui/`, ruby_ui's popovers) |

To add a kind of asset, add an entry to `KINDS`. To give its rows a button, give the entry an `action`. Nothing else needs to change.
