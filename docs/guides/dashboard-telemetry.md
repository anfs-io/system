# See what your dashboard is doing: traces, request logs and errors

So the anfs dashboard (the ui in your browser) answered slowly, or showed a page that says
something failed, and you want to know what happened without guessing. This guide turns on
three things the dashboard can send, all to services running on your own machine:

- **traces**: one record per page you open, how long it took and whether it failed, which you
  read in Grafana;
- **request logs**: one line per page, with the same trace's id, so a line leads to its trace;
- **errors**: every failure grouped into an issue, with the line of code it came from, in
  GlitchTip.

At the end you will press a button that raises a harmless test error and see it arrive in both
places. Nothing leaves your machine.

## What you need first

- anfs installed, with the dashboard running (`ppm install anfs/ui`; `anfs ui status` says so),
  and pcm, the tool that runs anfs's containers, for the two services below.
- About 2 GB of free memory for the two services below.

## 1. Start the two services

```sh
pcm up telemetry    # the collector, Tempo (traces), VictoriaLogs (logs), Grafana
pcm up glitchtip    # GlitchTip (errors), with the shared postgres and valkey
```

Both listen on this machine only (`127.0.0.1`). GlitchTip's secret key and its admin password
are made for you the first time and kept in pcm's state for glitchtip
(`~/.local/state/anfs/tools/pcm/containers/glitchtip/state.env`, readable by you alone); that file is where
you find the password to sign in at <http://localhost:8000> as `admin@glitchtip.example.com`.

## 2. Point the dashboard at them

The dashboard's settings live in `~/.config/anfs/tools/anfs-ui/anfs-ui.local.env` (`anfs ui config
list` shows them). Add the collector's address, and let GlitchTip make a project for the dashboard
and hand over its key (the DSN) straight into the settings, so it never shows on your screen:

```sh
anfs ui config set ANFS_UI_OTLP_ENDPOINT=http://127.0.0.1:4318
pcm bind glitchtip --as anfs/ui project=anfs-ui org=anfs platform=ruby-rack |
  sed -n 's/^DSN=/ANFS_UI_SENTRY_DSN=/p; s/^URL=/ANFS_UI_GLITCHTIP_URL=/p' \
  >> ~/.config/anfs/tools/anfs-ui/anfs-ui.local.env
anfs ui restart
```

If you reach Grafana somewhere other than <http://localhost:8080> (on your tailnet, say), add
`ANFS_UI_GRAFANA_URL=` with that address too, so the dashboard's links go there.

## 3. Check it, with a test error

Open the dashboard's **Telemetry** page (under Observe in the rail, or `/admin/telemetry`).
Both cards say **On**, and show where each one sends (for errors only GlitchTip's address and the project: the
key stays hidden).

Press **Raise a test error**. The dashboard shows its failure page, on purpose. Then:

- **Issues in GlitchTip** opens the project: the issue `Anfs::TelemetryTestError`, with the line
  that raised it, the dashboard's version as the release, and a `trace_id` tag.
- **Traces in Grafana** lists the dashboard's recent traces; the test error's is marked an error
  (status 500) and holds the exception. Searching Tempo for the `trace_id` from GlitchTip opens
  that very request.
- **Request log in Grafana** shows one line per page you opened; `trace_id:<id>` finds the
  test error's line.

## 4. Alerts on the bus (optional)

With anfsd's webhook receiver on, a new error and a slow or failing page also arrive on the bus,
where agents and rules can see them:

```sh
echo 'ANFS_ANFSD_HOOKS_PORT=4319' >> ~/.config/anfs/tools/anfsd/anfsd.local.env
anfs bus restart
pcm up telemetry          # its alert rules turn on by themselves once there is a receiver
pcm bind glitchtip --as anfs/ui project=anfs-ui org=anfs platform=ruby-rack webhook=anfsd
```

Then press **Raise a test error** again, and **Make a slow request** (it answers after 3 seconds):
within a minute or two `anfs event list --type 'error.*'` shows the issue and
`anfs event list --type 'telemetry.*'` the alerts (a server error, a slow route), each with its
link.

## Turning it off

Take them out (`anfs ui config remove ANFS_UI_OTLP_ENDPOINT ANFS_UI_SENTRY_DSN
ANFS_UI_GLITCHTIP_URL`) and run `anfs ui restart`. With them gone the dashboard loads nothing of
either: no cost at all.
If the services are down while the settings are on, the dashboard carries on as usual and drops
what it cannot send.

## More

The dashboard's README (its "Telemetry" section) has every setting and what each one does; the
telemetry and glitchtip containers' READMEs say how each service is set up.
