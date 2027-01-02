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
anfs ui shell anfs/technical  # IRB on the ui's models: store.items.where(state: "ready")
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
  - the plugins' directories (`_ANFS_UI_PLUGINS`);
  - the collections (`_ANFS_UI_COLLECTIONS`);
  - each plugin's collection (`_ANFS_UI_PLUGIN_ROWS`);
  - each installed package's collection (`_ANFS_UI_MEMBERS`).

  All of these come from `ppm list --meta`. The app never reads the sources itself.
- **Reaching the tools.** The app reaches every tool through the toolkit API (`anfs rpc`). An
  overview's tiles are reads of it, declared in the door package's `dashboard:`.
- **Writes.** Requests from this computer (127.0.0.1) are the person's. A request that the tailnet's
  serve passes on carries the sender's `Tailscale-User-Login`, and may change things only when that
  login is a writer: one listed in `ANFS_UI_WRITERS`, else no one's.
- **Sessions across a restart.** The sessions' secret is a file of the ui's state
  (`session.secret`, 0600, made at the first start, `_ANFS_UI_SESSION_SECRET_FILE`; anfs-iwhln),
  so `anfs ui restart` keeps every open page's writes working. A write that is refused or fails
  says so beside its form; a page that is out of date offers Reload. `ppm remove anfs/ui` takes the
  secret with the state.

## The console

`anfs ui shell [<space>] [--write]` is IRB with what the ui loads: the SDK, the models, the installed
plugins and its client of the toolkit API (`containers/ui/bin/console`, `Anfs::Console`). It runs the
app's code in a process of its own, on the service's Ruby and bundle with the plugins the service
loads, so it needs the bundle, not the service running.

- **The space** is the argument (a space path or id), else `ANFS_SPACE`, else the current
  directory's, as every tool resolves it; with none, the helpers take a name each time.
- **The helpers:** `space` (the SDK's `Anfs::Space`), `store` (its store's models: `store.items`,
  `store.units`, `store.reports`, `store.records`; `item.unit`, `item.blocked_by`,
  `record.recordable`: a class per schema, shared by every store, `Anfs::Item`, `Anfs::Report`),
  `registry`, `rpc` (the client: `rpc.read { it.wim.item.list(store: "anfs") }`), `app` (the ui:
  `app.opts[:plugins]`), `reload!` (forget the registries and the reads kept) and `help`.
- **Read only** by default: the client is the read grant's, and a write through it (a model's
  `save`, a write method) is refused before it is sent, naming `--write`. With `--write` the grant
  is the person's and a write goes to its tool (wim, dsm: a commit to the real store).
- **Without a terminal** it reads its input: `echo 'store.items.count' | anfs ui shell anfs/technical`.
- Its history is `console_history` in the ui's state (never `~/.irb_history`); `ppm remove anfs/ui`
  takes it with the state.
- A bundle that is not the app's lock (a gem added, as irb was for the console) says to run `anfs ui
  restart`, which installs it; no bundle, `ppm install anfs/ui`.

## A job's ui, in the foreground

`anfs ui up`, `down` and `restart` change the host's service. In a job's sandbox (agm's: a shell
that goes into a job, `ANFS_AGM_SANDBOX=<job>`) they are refused, because they would load the live
`io.anfs.ui` with the sandbox's homes and the job's app (core's `anfs_host_ok`, anfs-xdfw1). To
try a job's ui, run its app in the foreground on a port of its own, from the job's sandbox (the
job's `anfs-ui` is first on PATH there):

```sh
cd "$(agm job path <job> kernel)"
_ANFS_UI_APP="$PWD/containers/ui" ANFS_UI_PORT=$((9292 + ANFS_JOB_NUMBER)) anfs-ui __serve   # Ctrl-C stops it
```

- Its bundle, its pidfile and its styles are in the sandbox's homes. The first start installs the
  gems there.
- The sandbox's homes start empty. No package is installed in them, so it loads no plugins, and its
  pages read the sandbox's homes. Its Restart is refused, like `anfs ui restart`. A job's own
  instances, with its data, come with tailor (anfs-f0rz0).
- A job's ui never joins the bus (the live ui's durable consumer is not a preview's to share): in a
  sandbox it knows it is one (`ANFS_AGM_SANDBOX`), outside one say so with `ANFS_UI_PREVIEW=<job>`.
  Its top bar says "Preview: not on the live bus", never that the bus is down, and its lists are
  re-read on their interval.
- Outside a sandbox, give it a state of its own (`ANFS_UI_STATE_HOME=$(agm job path <job> scratch
  -p)/ui`). The live ui serves its stylesheet from its state (`tailwind.css`, read on each
  request), and a run there would build it again from the job's app.

## The container way, on hold

The `ui` stack and the `fleet-ui` stack (containers/ui, containers/fleet-ui) are deprecated: kept,
not developed further, not removed yet. Never run the ui container and this service together,
because each listens on 9292.

## Test

- **The package and the CLI:** `bats packages/ui/tests/ui.bats` and `bats
  packages/ui/tests/shell.bats` (the console's command). They use stubs for launchctl, systemctl,
  ppm, the Ruby and its bundle.
- **The console's helpers:** containers/ui's `test/console_test.rb` (the read-only guard, `--write`).
- **The app:** containers/ui's README, "Test".
