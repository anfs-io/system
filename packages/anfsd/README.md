# anfsd

anfsd, the anfs service (anfs-io/runtime, Go), run as a service of yours, and `anfs bus` (the runs,
rules and pause are agm's: `agm session ls --headless`, `agm route ls`, `agm dispatch pause`; the approvals and unhandled work
are messages, answered with `agm message`). anfsd ships every line of the event log (`~/.local/state/anfs/events/`) to the NATS stream
`ANFS`, exactly once per event id; runs the dispatch routes of the installed spaces (`agm.routes` in
`space.yml`, each `on:` an event and `wake: coordinator`, read from agm's projection on the bus,
`agm route apply`, the spaces themselves from wsm's, `wsm projection apply`: anfsd calls no wsm;
the old `dispatch:` is refused: `wsm migrate` rewrites it; a wake route in
`anfsd.routes` is invalid: it is agm's), each run a headless run of the space's coordinator with the rule's prompt (`agm.coordinator`'s model, budget and tools, a rule's `model:` and `budget_usd:` over them) in its own job, supervised, and lands what a run committed as
the person approves each step (`land:`, `anfsd.approvals`; `agm message answer`); and follows `podman events`, writing what containers and
pods do as `container.*` and `pod.*` events in the machine scope; and records what other layers
publish to NATS directly (its consumer `anfsd-recorder`) into `<scope>/<YYYY-MM>.bus.jsonl` beside
the spool's month file, so the files stay the complete record; and tells you, through `anfs
notify`, of the events a space turns on (`anfsd.routes`' `notify: person`; none until one does). Every event follows the event
spec, https://github.com/anfs-io/events (`anfs validate events` runs `anfsd validate` over the
log). AGENTS.md, "The bus" and "Dispatch"; the code and its own
docs are in anfs-io/runtime.

```bash
stm install bus                    # the bus stack: anfs/nats, anfs/anfsd, agm (ui: the dashboard)
ppm install anfs/nats anfs/anfsd    # or the bus alone
anfs bus status                     # nats, jetstream, anfsd, the shipper's lag, the recorder, dispatch, podman, notify, inbox
                                    # (inbox: what waits on you, counted through anfsd's library: agm message ls --to person)
anfs bus logs anfsd -f
anfs bus restart anfsd
anfs bus reload                     # the projections published again (wsm projection apply, agm route apply), then SIGHUP
anfs bus route list                 # the notify routes (anfsd.routes): ROUTE STATUS SPACE ON
anfs bus test                # a notification through the running anfsd: sent, or why not
agm route ls                           # ROUTE STATUS SPACE ON HARNESS TOOLS (what a run may use: tools:, else read-only)
agm route check --type site.failed --space anfs --subject home/hosts/nas \
  --data step=apply                  # what the rules would do with that event; starts nothing
agm session ls --headless                          # the runs: RUN STATUS RULE SPACE HARNESS JOB SPENT AGE
agm session show <run>; agm session logs <run> -f; agm session remove <run>
agm message ls --to person          # what waits on you: approvals (merge, install, push, policy), unhandled work
                                    # (a verify: that failed again, a needs-decision: redispatch --note or dismiss)
agm message show <id>               # the commits, the diffstat, verify:, the exact commands approve runs
agm message answer <id> approve     # anfsd performs it (a policy or a push: typed back at the terminal)
                                    # then says what happened: merged core a..b, installed anfs/pcm,
                                    # by hand: ..., next: install ... (agm message answer <id> approve)
anfs event ls --type 'container.*' -f   # containers as podman reports them
anfs validate events                # the log against the event spec (anfsd validate)
```

## The binary: a release, or built from source

`pins.yml` pins anfs-io/runtime's release (`anfsd-<tag>-<os>-<arch>.tar.gz`, from its `v*` tags):
fetched into `~/.local/share/anfs/tools/anfsd/<version>/`, checked, linked from `~/.local/bin/anfsd`.

From source (this Mac before the first release, or to try a branch):

```bash
cd <a runtime checkout>/go && go build -o ~/.local/share/anfs/tools/anfsd/dev/anfsd ./cmd/anfsd
echo 'ANFSD_BIN=~/.local/share/anfs/tools/anfsd/dev/anfsd' >> ~/.config/anfs/tools/anfsd/anfsd.local.env
anfs bus restart anfsd              # the unit now runs it; anfs bus status says "from source"
```

Unset `ANFSD_BIN` (and `anfs bus restart anfsd`) to go back to the release. While no release is
pinned (`sha256: {}`), `ppm install anfs/anfsd` needs `ANFSD_BIN`.

## What it puts where

- The service: `io.anfs.anfsd` (launchd) or `anfsd.service` (systemd user: after
  `anfs-nats.service`, `KillMode=process`), running `<anfsd> run`. Long-running agents (`agm up`, `ANFSD_AGENTS`, the
  `agents` row of `anfs bus status`) are retired (anfs-5biq8).
- The packages' handlers on the bus (anfs-1e99h): a ppm callback (`anfsd_ppm_changed`, registered
  by install, unregistered by remove) puts every installed package's `meta.schedule` into ppm's KV
  bucket at each install and remove, `handler.<org>.<name>` = `{"package","schedule"}` (one no
  longer declared deleted), as NATS's user ppm (anfs/nats's `kv.sh`). anfsd reads them there and
  asks no tool; the bus away, a warning, and the next install or remove publishes them.
- `~/.local/lib/anfsd/anfsd.sh` (one link): anfsd's library, the operations on its state that
  work with anfsd down, which agm sources for its run and message
  commands (the pause is the bus's: `agm dispatch pause`, anfs-1e99h) (anfs-72pd1, anfs-iwpr3): `anfsd_pid`, `anfsd_reload` (SIGHUP), `anfsd_wake` (SIGUSR1), `anfsd_runs` (TSV), `anfsd_run_find`, `anfsd_run_read
  <id> record|event|prompt|log|verify|dismissed`, `anfsd_run_has`, `anfsd_run_pending`,
  `anfsd_run_cancel`, `anfsd_redispatch_request`; for `agm message` and `anfs bus status`'s inbox
  row, `anfsd_approvals` (TSV), `anfsd_approval_find`, `anfsd_approval_read <id>
  record|commits|diffstat|verify`, `anfsd_approval_where`, `anfsd_policy_where`, `anfsd_unhandled`
  (TSV) and `anfsd_inbox_summary` (the summary's line). They do the operation or give its data, never a path to read (the
  file's header says each). Later the same as anfsd's own commands.
- `~/.local/state/anfs/tools/anfsd/`: `cursors.json` (how far each month file is shipped), `anfsd.pid`,
  `anfsd.log` (macOS), `runs/<run id>/` (`run.json`, `event.json`, `prompt.md`, the harness's
  settings file, `out.log`, `exit`, a `cancel` marker, `events/` the run's own spool and
  `cursors.json` how far anfsd moved it into the log; `verify.log`; `dismissed.json`, an
  unhandled item dismissed), `redispatch/` (`agm session create --event`'s
  requests, removed once handled), `approvals/<id>/` (`approval.json`, `commits.txt`,
  `diffstat.txt`, `verify.log`, `step.log`: `agm message`; the answer, and what it led to, in
  `approval.json`'s `answer` and `outcome`), `inbox/summary.json`
  (what waits on the person, per space: `agm message count`), `policy/<space id>.json`
  (the `anfsd.approvals` in force, as the person last accepted it), `podman.json` (podman's state for `anfs
  bus status`: connected, away with the error and the next try, or off), `session-watch.json` and
  `session-watch.log` (the `agm session watch` anfsd keeps running, `ANFSD_WATCH`: its state for
  `anfs bus status` and its output), `notify.json` (the
  notifier's: ok with which and how many today, off, unavailable with why, failing; the notify
  rules loaded; the last `anfs bus test`'s result). Kept by `ppm remove anfs/anfsd`.
- Settings: `~/.config/anfs/tools/anfsd/anfsd.env` (linked; `anfsd.local.env` for this machine):
  `ANFSD_BIN`, the stream's `ANFSD_STREAM_MAX_AGE` (90d) and `ANFSD_STREAM_MAX_BYTES` (1GiB), a hub's
  `ANFSD_STAGING_MAX_BYTES` (16MiB: each leaf's staging stream; with ANFS it must fit in anfs/nats's
  `ANFS_NATS_MAX_FILE`, so 64 leaves at the defaults), the
  duplicate window `ANFSD_DUP_WINDOW` (24h), the shipper's `ANFSD_SHIP_RATE` (100/s per space)
  and `ANFSD_SHIP_BURST` (1000), `ANFSD_MAX_RUNS` (2: runs at once on this machine),
  `ANFSD_PODMAN` (on; `off` never runs podman), `ANFSD_HOOKS_PORT` (empty: off; a port: the
  webhook receiver, below), `ANFSD_RUN_EVENTS_MAX` (1000: lines a run's spool
  may put in the log), `ANFSD_CLAUDE_BARE` (off; `on` runs claude with `--bare`, for an API-key
  host only), `ANFSD_RPC` (on: anfsd serves the toolkit API, below), `ANFSD_RPC_MAX` (16 runs at
  once), `ANFSD_RPC_PORT` (macOS; empty: anfs/core's `rpc/port`, 47100). Notifications have no setting here: they are `anfs notify`'s (`ANFS_NOTIFY`,
  `ANFS_NOTIFY_CMD` in `anfs.env`); `ANFSD_NOTIFY=off` is still read by anfsd v0.50.0, with a
  warning.

## Webhooks

With `ANFSD_HOOKS_PORT` set, anfsd listens on `127.0.0.1:<port>` for this machine's own services'
alerts and writes each into the machine scope: GlitchTip's new issues as `error.created`, Grafana's
alerts as `telemetry.alert` (anfs-io/events REGISTRY.md has their data), deduped by fingerprint. A
container reaches it at `host.containers.internal`. Every address carries this machine's token:
`anfsd hooks url glitchtip|grafana` prints one, for the service's own settings (glitchtip's bind
`webhook=anfsd`, telemetry's alert webhook pick it up by themselves). The runtime's README has the
detail.

## The toolkit API

anfsd serves `anfs rpc`'s API itself, one process for every connection, a read one tool process
(~450 ms less than `anfs rpc` per connection): the install asks `anfsd rpc check`, and when it says
on writes `~/.local/state/anfs/rpc/resident` and hands the socket over (macOS: io.anfs.rpc
unloaded and deleted, anfsd binds 127.0.0.1:47100; Linux: the sockets `Accept=no`, given to
anfsd.service with `Sockets=`). `post_remove`, or `ANFSD_RPC=off` and an install, puts `anfs rpc`'s
own socket back. The kernel's AGENTS.md (Resident) has the detail; `anfsd rpc serve --stdio` is the
server on a pipe, for a test.

## Podman

anfsd runs `podman events --format json --filter type=container --filter type=pod` (from now, no
history) and keeps a container's create, start, stop, died, remove, pause, unpause and a change of
health, and a pod's create, start, stop, remove: `container.started` and so on, subject the
container's name, data `id` (12), `image`, `pod` (the pod's id, 12), `exit` (died), `health`,
`pcm` (the `io.pcm.name` label), actor `podman`. The same container, status and second is one
event; at most 20 a second, the rest counted in the log once a minute. When podman is away (not
installed; on macOS the podman machine stopped) the child ends and is started again after 5, 10,
30, then every 60 s, one log line per change; `podman.connected` when it is back (list once to
reconcile), `podman.disconnected` when it goes. `anfs bus status` shows it `away` without failing
the exit: on macOS a stopped machine is normal. podman is found on the service's PATH (the one
the install had).

## Notifications

Notifications are off until a space turns them on (from anfsd v0.50.0). A space names the events
it wants you told of in its `space.yml`'s `anfsd.routes`:

```yaml
anfsd:
  routes:
    - {on: approval.requested, notify: person}          # an approval waiting on you
    - {on: run.resolved, notify: person}                # what came of the work a run did
    - {name: nas-failed, on: {type: site.failed, subject: "home/hosts/*"}, notify: person}
```

`on:` is what a `wake:` rule takes (a type glob, `subject`, `data`, `space`). anfsd's notify sink
gathers a space's events for 10 s and tells you once (`anfs: merge core +3 (r-20261024-2)`,
`anfs: 2 approvals waiting`; the message is what to run next, `anfs event ls` or, for what
waits on you, `agm message ls --to person`), so an approval answered at once (`auto`) is not told; at most one a minute per space. It
delivers through `anfs notify` (anfs/core: terminal-notifier when it is on PATH, else osascript, on
macOS; notify-send on Linux, which needs your session bus; or `ANFS_NOTIFY_CMD`), and
`ANFS_NOTIFY=off` in `anfs.local.env` turns them off on a host. Each one sent, dropped or failed
is a line of anfsd's log and of anfs's (`anfs logs anfs`).

With several hosts on one bus, the hub tells you of every host's events, the host named (`lgat:
merge core +3 (r-1) on sapphire`); a leaf tells you of none, so nothing comes twice. Your Focus /
do-not-disturb decides when you see them.

`anfs bus test` tries the whole path: a `notify.test` event goes through the shipper, the
stream and the sink to `anfs notify`, whatever the rules, and it says what came of it (`sent`, or
`dropped` or `failed` and why). On a leaf it is published and the hub tells you. `anfs bus status`
says `notify ok, terminal-notifier, 3 sent today; 2 rules`, `off` (why), `unavailable` (why) or
`fail`.

## Pins after a release

`tests/pins --print` fetches the release's four assets and prints their sums: paste them under
`sha256:` in `pins.yml`; `tests/pins` checks them.
