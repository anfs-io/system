# anfs/updater

The runner of anfs's upgrades (anfs-zv09d): `anfs upgrade --now`, and `--tonight` through the
timer (anfs/updates), hand it their steps instead of running them themselves.

- **Install** (every install: it is in the system stack, with `anfs/linger` on Linux) copies
  `anfs-updater` (one bash file, for macOS's `/bin/bash` 3.2 and Linux's bash 5, that sources
  nothing of anfs) to `~/.local/lib/anfs/updater/anfs-updater`, the paths register's `lib.updater`
  (`anfs path show updater`): a copy, never a link, in a place no source holds and `anfs migrate`
  never moves, so no move or merge of a source changes the program running an upgrade.
  `~/.local/bin/anfs-updater` links to it. A different file there is kept aside and put back by
  its remove; the first spike's `~/anfs-updater` is removed (one of your own there is left).
  Then its own user service: a launchd agent (`io.anfs-updater`, macOS) or systemd user units (`anfs-updater.service` and `.path`, Linux), which run it at login and when a
  plan is queued.
- **A run**: every service down, each package's state saved (`anfs service down --all --save`:
  agents' sessions, dispatch), the plan's steps, what ran brought back (`anfs service up
  --saved`); on a failure the way back with the services down, then up again. A reboot in the
  middle is put back at the next start: the way back, then the services up.
- **Remove** (`ppm remove anfs/updater`) takes its service away and deletes the copy (unless you
  changed it); refused while a run is going on.
- **Not from a job's sandbox** (anfs-dvzsb): `service install|remove` and `submit` refuse in one
  line when `ANFS_AGM_SANDBOX` is set and HOME is the user's own (core's `anfs_host_ok`, inline:
  it sources nothing of anfs), since the service is the host's and would get the job's PATH and
  state. A HOME of its own (a test's) is no sandbox's.

`anfs-updater help` says the rest: a plan's sections, `run`, `submit`, `follow`, `status`,
`resume`, `service`, and `self-test`. Its logs are `~/.local/state/anfs-updater/runs/`.
