# anfs/updates

The timer of anfs's machine care (core's `anfs upgrade`, anfs-c1d9b). Like macOS: your machine
tells you an update is ready and what it brings, downloads it ahead when your policy allows, and
installs only when you say: now, or in the window tonight. It never installs on its own.

- **Install** writes and loads a launchd agent (`~/Library/LaunchAgents/io.anfs.updates.plist`,
  macOS) or a systemd user timer (`~/.config/systemd/user/anfs-updates.timer` and its
  `.service`, Linux) that runs `anfs __upgrade_tick` every 15 minutes. Each tick:
  - an upgrade you scheduled (`anfs upgrade --tonight`) runs when its window has come; a window
    missed (the machine asleep) moves to the next night;
  - else, when the policy's `check` is due, the check: what is ready, and what it brings; with
    `download: true`, Homebrew's bottles fetched ahead; and a notification (`anfs notification send`) when
    what is ready is new.
- **Remove** (`ppm remove anfs/updates`, `ppm implode`, `anfs implode`) unloads and deletes the
  timer, and drops an upgrade scheduled for the window. Your policy stays in `machine.yml`.
- `ppm install -n anfs/updates` shows what its install puts on the machine.

The policy is `updates:` in `~/.config/anfs/machine.yml`:

```yaml
updates:
  check: daily      # never, hourly, daily, weekly, or a schedule (every 6h, daily 09:00, weekly mon 09:00)
  download: false   # fetch ahead what an upgrade needs
  install: ask      # ask, or tonight: a new set scheduled for the window (never at once)
  window: "03:00"   # when --tonight runs it: HH:MM (two hours), or HH:MM-HH:MM
  notify: false     # tell you when something new is ready, and how an upgrade ended
```

`anfs updates show` shows it, each value with where it comes from; `anfs updates set
download=true` writes it. `anfs upgrade -n` is what is ready; `anfs upgrade` and `anfs upgrade
--tonight` upgrade (core AGENTS.md, "Machine care").

On Linux a user timer runs without a login only while systemd lingers for you (anfs/linger,
which the bus brings).
