# anfs/ui

anfs's dashboard: one app, core's, in a browser. It has the framework and its menu. Every tool's
pages are a plugin its package adds (`meta: {ui: {plugin: <dir>}}`). The menu's sections are the
collections that the layers' door packages declare (`meta: {ui: {collection: ...}}` in anfs/core,
anfs/agents and anfs/fleet). Each collection has an overview, built from its tools' commands.

```sh
ppm install anfs/ui     # Homebrew's Ruby, the gems, a user service on http://127.0.0.1:9292
anfs ui status          # the service, the app, the Ruby, the bundle, the plugins
anfs ui restart         # after a plugin is installed or removed: the menu is read at start
anfs ui logs -f
anfs ui plugin list         # the installed packages' plugins, their layers and directories
anfs ui collection list     # the installed collections, in the menu's order
anfs ui config set ANFS_UI_HOSTS=box.tail.ts.net
ppm remove anfs/ui      # the service, the bundle and its state go; the Ruby when ppm brewed it
```

## How it runs

- **The service.** A launchd agent (`io.anfs.ui`) or a systemd user unit (`anfs-ui.service`),
  written by core's `lib/anfs/service.sh`. It runs `anfs-ui __serve`, which does the following:
  - checks the bundle (in `~/.local/share/anfs/tools/anfs-ui/bundle`), installing it when the lock changed;
  - builds the Tailwind styles;
  - runs Puma on the app at `containers/ui` in the same source.
- **What the app is told.** `anfs ui` computes what the app shows and passes it through the
  environment at start:
  - the plugins' directories (`ANFS_UI_PLUGINS`);
  - the collections (`ANFS_UI_COLLECTIONS`);
  - each plugin's collection (`ANFS_UI_PLUGIN_ROWS`);
  - each installed package's collection (`ANFS_UI_MEMBERS`).

  All of these come from `ppm list --meta`. The app never reads the sources itself.
- **Reaching the tools.** The app reaches every tool through the toolkit API (`anfs rpc`). An
  overview's tiles are reads of it, declared in the door package's `dashboard:`.
- **Writes.** Requests from this computer (127.0.0.1) are the person's. A request that the tailnet's
  serve passes on carries the sender's `Tailscale-User-Login`, and may change things only when that
  login is a writer: one listed in tsm's policy, else in `ANFS_UI_WRITERS`, else no one's.

## The container way, on hold

The `ui` stack and the `fleet-ui` stack (containers/ui, containers/fleet-ui) are deprecated: kept,
not developed further, not removed yet. Never run the ui container and this service together,
because each listens on 9292.

## Test

- **The package and the CLI:** `bats packages/ui/tests/ui.bats`. It uses stubs for launchctl,
  systemctl, ppm, the Ruby and its bundle.
- **The app:** containers/ui's README, "Test".
