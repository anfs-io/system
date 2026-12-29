# anfs/updates

The timer that keeps your host up to date (core's `anfs upgrade`, anfs-c1d9b, anfs-x3638), in
every install (the system stack). Like macOS: your host tells you an update is ready and what it
brings, downloads it ahead when your update settings allow, and installs only when you say: now,
or in the window tonight (`install: tonight` says it for every new set). It never installs at once
on its own.

- **Install** writes and loads a launchd agent (`~/Library/LaunchAgents/io.anfs.updates.plist`,
  macOS) or a systemd user timer (`~/.config/systemd/user/anfs-updates.timer` and its
  `.service`, Linux) that runs `anfs __upgrade_tick` every 15 minutes. Each tick:
  - an upgrade you scheduled (`anfs upgrade --tonight`) runs when its window has come; a window
    missed (the host asleep) moves to the next night;
  - else, when `updates.check` is due, the check: what is ready, and what it brings; with
    `download: true`, Homebrew's bottles fetched ahead; and a notification (`anfs notification send`) when
    what is ready is new.
- **Remove** (`ppm remove anfs/updates`, `ppm implode`, `anfs implode`) unloads and deletes the
  timer, and drops an upgrade scheduled for the window. Your update settings stay in `machine.yml`.
- `ppm install -n anfs/updates` shows what its install puts on the host.

The host's update settings are `updates:` in `~/.config/anfs/machine.yml`:

```yaml
updates:
  check: daily      # never, hourly, daily, weekly, or a schedule (every 6h, daily 09:00, weekly mon 09:00)
  download: false   # fetch ahead what an upgrade needs
  install: ask      # ask, or tonight: a new set scheduled for the window (never at once)
  window: "03:00"   # when --tonight runs it: HH:MM (two hours), or HH:MM-HH:MM
  notify: false     # tell you when something new is ready, and how an upgrade ended
```

With `development: false` (a host that follows releases, as a Homebrew install does), anfs and
every source of its organisation (anfs/kernel, anfs/extensions, anfs/anfs) stay at their newest
release tag (`v0.52.0`: every part of a release is tagged with it) and move when a newer one is
tagged; they are never pulled at their main. Your own organisations' sources follow their main.

`anfs updates show` shows it, each value with where it comes from; `anfs updates set
download=true` writes it. `anfs upgrade -n` is what is ready; `anfs upgrade` and `anfs upgrade
--tonight` upgrade (core AGENTS.md, "Updates").

On Linux a user timer runs without a login only while systemd lingers for you (anfs/linger,
which the bus brings).
