# Keep your host up to date

You want your host (the computer anfs runs on) to tell you when a new anfs, a source's changes or
newer software for your packages is ready, and to upgrade only when you say: now, or tonight while
you sleep. This is how anfs keeps a host up to date. It works like macOS: you are told an update
is ready and what it brings, it can be downloaded ahead, and nothing is installed until you say
so.

## See what is ready

```sh
anfs upgrade -n --fetch
```

It looks for what is new, then lists what is ready, a row each, and what each brings:

- **anfs itself**: the newer release, with the first lines of its release notes.
- **Your sources**: each one with commits you do not have yet, and what they are.
- **Your packages**: the packages, and the software they brought in, that have newer versions.

Nothing is installed. `anfs upgrade -n` says the same from the last check, without looking for
anything new, and the steps an upgrade would run.

## Upgrade now, or tonight

```sh
anfs upgrade             # upgrade now: the same rows, then it asks
anfs upgrade --tonight   # upgrade once, in tonight's window
anfs upgrade --cancel    # drop the upgrade planned for tonight
```

An upgrade goes in this order: anything that must be ready first (if you run agents, their
dispatch is paused and the work they are doing is allowed to finish), anfs itself where Homebrew
installed it, your sources, your packages, then a check that the tools still run. Afterwards
what was paused for the upgrade starts again; a pause you made yourself stays.

The steps are run by the updater, a small program kept apart from the rest of anfs
(`~/.local/lib/anfs/updater/anfs-updater`, with `anfs-updater` on your PATH) that anfs itself
never changes or moves, so an upgrade cannot pull the floor from under its own feet. Before
the steps it stops everything anfs runs here, saving what was running (and, if you run agents,
their sessions); afterwards it starts exactly that again. If the host restarts in the middle,
the updater puts things back when you log in again (on Linux, when the host starts: anfs turns
on systemd's linger for you). Every install has it; one from before it came with every install
gets it with:

```sh
ppm install anfs/updater
```

`anfs-updater status` says how the last run went, and its log is in
`~/.local/state/anfs-updater/runs/`.

If your agents are still at work when the wait is over, or something running here will not stop,
nothing is changed: anfs says what was busy and stops. An upgrade planned for tonight that finds
your host busy is put off to the next night, and `anfs updates show` counts how often.

If a step fails, anfs puts back what it can: your sources go back to where they were and the
packages that changed are installed again. Homebrew cannot go back to an older version, so anfs
itself stays upgraded; anfs says so, and says the commands for anything it could not put back.
A failed upgrade always tells you with a notification, whatever your settings say.
`anfs updates show` says how the last upgrade went.

## The timer

Every install has the updates timer, which looks for updates for you and runs what you planned
for tonight (one from before it came with every install gets it with `ppm install
anfs/updates`). Every 15 minutes it runs an upgrade you planned for tonight once its window has
come, and, as often as your settings say, looks for what is ready and, if you asked for it, tells
you with a notification when something new is. `ppm remove anfs/updates` takes it away again;
`--tonight` needs it.

## Your update settings

How often to look, whether to download ahead, whether to ask or install tonight, when tonight's
window is and whether to tell you are yours to choose, in `~/.config/anfs/machine.yml`:

```yaml
updates:
  check: daily      # never, hourly, daily, weekly, or a time: daily 09:00, weekly mon 09:00, every 6h
  download: false   # download what an upgrade needs ahead, so it is quick
  install: ask      # ask: wait for you; tonight: plan each new set for tonight's window
  window: "03:00"   # when a planned upgrade runs: 03:00 (for two hours), or 02:00-05:00
  notify: false     # tell me when something new is ready, and how an upgrade went
```

Each key is optional: what you leave out keeps its default, shown above. `anfs updates
show` shows your settings and where each value comes from; `anfs updates set download=true`
changes one, and `anfs updates set download=` puts it back to its default.
If you develop anfs itself and run it from a checkout (`anfs setup --dev`), `development: true`
keeps anfs on its development branch (`main`), every commit as it lands; `anfs updates set
development=true` switches to it. `development=false` runs releases only: anfs stays where it is
until the next release, then follows each release's tag. Installed with Homebrew, anfs follows
releases and this setting is not yours to change.

Nothing installs the moment it is found: with `install: ask` an upgrade waits for you, and with
`install: tonight` each new set is planned for tonight's window, as if you had run `anfs upgrade
--tonight`.
