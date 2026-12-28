# fleet-ui

The fleet's dashboard (anfs-k61py): this node in its organisation's fleet, the fleet's nodes, this
machine's tools' kinds, its tailnet, the ui's performance. What anfs's ui's System page was, on
the same toolkit (anfs-ui-kit, the sdk's `ui-kit/`, vendored at `vendor/anfs-ui-kit`). An optional
package (`anfs/fleet-ui`, layer fleet-extensions; the stack `anfs/fleet-ui`), which brings pcm.

**On hold** (anfs-0ha10, the person 2026-12-23): its pages are anfs/fleet's plugin in the one
dashboard now (`packages/fleet/ui`: anfs/ui's Fleet section, `anfs ui status`). This container
way is deprecated: kept, not developed further, not removed yet.

It talks to the tools through the toolkit API alone: `anfs rpc` (core; launchd's `io.anfs.rpc`
per connection) or anfsd's resident server when it runs, the same protocol. No bus, no NATS, no
anfsd: a node with core and the fleet tool can run it. Pages fed by events are anfs's ui's.

## Pages

| Path | What it is |
|---|---|
| `/` | Home: the fleet (`fleet show`: its organisation, this node, how many, the source of this node's entry; how to join when it is in none), a tile per kind, the ui's performance (Grafana, GlitchTip), Open on your phone (`tsm serve list`), the sources against the kinds |
| `/nodes`, `/nodes/<node>` | The fleet's nodes (`fleet node list`), a node's entry (`fleet node show`: its facts, its organisations) |
| `/packages`, `/sources` | Core's kinds (ppm, anfs source), each a list with its row actions |
| `/containers`, `/images`, `/machines`, ... | A common tool's kinds, from its package's plugin (pcm's, pmm's): shown when the package is installed, absent when not |
| `/<plugin>` | A plugin's own pages |
| `/telemetry` | What is configured for traces and errors, the test error and the slow request |
| `/commands/<id>` | A command run from a row, and its output |

The fleet tool's reads (`fleet.show`, `fleet.node.list`, `fleet.node.show`) are in the toolkit
API by fleet's package.yml (`meta: {rpc: true}`); the SDK does not type them yet, so
`Fleet::Nodes` reads them by name.

## Plugins

A package's `meta: {fleet: {plugin: <dir>}}` is this ui's plugin (container.yml's
`plugins: fleet.plugin`; pcm lists them in `ANFS_FLEET_PLUGINS`). pcm and pmm declare theirs
(`packages/pcm/ui`, `packages/pmm/ui`, the same directory as anfs's ui's). The toolkit's README
says what a plugin may declare.

## Run

```sh
pcm up fleet-ui           # then http://localhost:9393
```

`.env.schema` holds every setting and its default (`_ANFS_FLEET_UI_BIND`, `_PORT`, `_HOSTS`,
`_REMOTE_ACTIONS`, the telemetry ones). Inside the container they are the toolkit's `ANFS_UI_*`.

## Test

In anfs's ui's dev image (the same Gemfile), core mounted at /core for pcm's plugin:

```sh
podman run --rm -v "$PWD":/app:ro -v "$PWD/../..":/core:ro localhost/anfs-ui:dev bundle exec rake
bin/plugin-test ../../packages/pcm/ui      # a plugin's tests against this ui
```

## Layout

| Path | What it is |
|---|---|
| `app.rb`, `config.ru` | The Roda app on the toolkit; the lister (`Anfs::Lister`: every kind listed at start, then every while, and when a command ends) |
| `lib/kit.rb` | The SDK and the toolkit on the load path, and this app's settings (`Anfs::UIKit.configure`: top `""`, brand fleet) |
| `lib/fleet/nodes.rb` | The fleet tool's reads |
| `lib/fleet/tailnet.rb`, `views/phone.rb` | Where the ui is on the tailnet, and Open on your phone with its QR code |
| `views/layout.rb` | The layout (Home, Nodes, Tools) and the rail |
| `views/home.rb`, `views/fleet_card.rb`, `views/nodes.rb` | Home, the fleet's card, the nodes |
| `public/` | This app's icons and manifest (the toolkit's `public/` after it) |
