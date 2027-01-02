# Signals, events and work

Things happen on your machines all the time: a container restarts, a request fails, someone
creates a bug report. This page is how anfs records them, lets the people and agents who care hear
of them, and turns the ones that matter into work someone picks up, without burying you in
noise. It takes three layers, each with one job: **signals** are the raw record (logs, metrics,
traces), **events** are the moments someone may act on, and **work** is what someone has decided
to fix.

| Layer | What it is | Where it lives | Who reads it |
| --- | --- | --- | --- |
| **Signals** | logs, metrics, traces (with the exceptions recorded on them) | stack's `telemetry` service: VictoriaLogs, VictoriaMetrics, Tempo | people in Grafana; an agent looking into an event |
| **Events** | something happened that someone may act on: a tool's event, an alert | the event log per space, and the bus (NATS JetStream, stream `ANFS`) | anfsd's dispatch routes, the dashboard, agents |
| **Work** | a bug or a task to do | items in a space's document store (wim) | people and agents |

**Signals are never the bug list.** A trace with an error, a 404, a log line at `error` is a
signal. It becomes work only after something decides it is a cause worth fixing, files it once,
and links the signals behind it.

```mermaid
flowchart LR
  subgraph S["signals: anfs/telemetry"]
    APP["apps: OTLP"] -->|"OTLP/HTTP :4318"| COL[otel-collector]
    DEV["hosts, Proxmox, devices"] --> COL
    COL --> TEMPO[("Tempo: traces")]
    COL --> VM[("VictoriaMetrics: metrics")]
    COL --> VL[("VictoriaLogs: logs")]
  end
  subgraph E["events: the anfs bus"]
    TOOLS["the tools' events<br/>package.*, container.*, site.*"] --> BUS{{"stream ANFS"}}
    ALERT["alert rules<br/>(not built yet)"] -.-> BUS
  end
  subgraph W["work: wim"]
    AG["an agent<br/>dedupes"] -->|"dsm item create"| ITEMS[("items")]
  end
  VM -.-> ALERT
  VL -.-> ALERT
  BUS --> AG
  BUS --> UI["anfs-ui Events"]
  AG -. reads .-> TEMPO
  AG -. reads .-> VL
```

Dashed lines are not built yet.

## Signals

The `telemetry` container in stack ([its README](https://github.com/anfs-io/anfs-extensions/blob/main/containers/telemetry/README.md))
runs the receiver and the stores:

| Port | Service | Takes |
| --- | --- | --- |
| 4318, 4317 | otel-collector | OTLP over HTTP and gRPC: traces, metrics, logs |
| — | Tempo | traces, from the collector |
| 8428 | VictoriaMetrics | metrics, from the collector, scrapes, Graphite (2003) and Influx (8089) |
| 9428 | VictoriaLogs | logs, from the collector, journald upload, syslog (1514) |
| 8080 | Grafana | the three stores as datasources, and the shipped dashboards |

- `pcm up telemetry` runs it on a dev machine. On a site, cim's `pcm-telemetry` service kind runs
  it on the site host and points the hosts, the cluster and the NAS at it.
- An app emits signals to it with OpenTelemetry. `pcm bind telemetry --as <app> host=localhost` prints
  the addresses (`OTLP_HTTP` is the one for `OTEL_EXPORTER_OTLP_ENDPOINT`); a pcm service that
  lists `telemetry` in its container.yml's `depends_on` gets them as `PCM_TELEMETRY_*`.
- Ingest has no authentication or TLS: it listens on `127.0.0.1` on a dev machine and on the
  management network on a site.

## Events

An event is one CloudEvent ([the spec](https://github.com/anfs-io/events)). The tools write
their own as they work, to the log of the space they ran in:

| Event types | Written by |
| --- | --- |
| `organization.created`, `organization.removed`, `organization.updated`, `source.created`, `source.removed`, `source.updated`, `source.pulled` | `anfs organization`, `anfs source` |
| `package.installed`, `package.removed`, `package.failed` | `ppm` |
| `container.*`, `pod.*` | anfsd, from `podman events` |
| `site.applied`, `site.failed`, `site.blocked` | cim |
| `run.*`, `approval.*` | anfsd's dispatch and lander |
| `message.sent`, `message.answered` | `agm message send`, `agm message answer` (a note or a report) |

The organisation and source events go to the machine scope. The subject is the organisation's
name, or the source's id (`<org>/<label>`):

| Event | When | Data |
| --- | --- | --- |
| `organization.created` | an organisation is in the merged view and was not | `origin`, `resolve` (`auto` or `explicit`), `priority` (empty: none), `ui` (`true` or `false`), `layer` (`default`, `org`, `machine`), `rank` (its place, 1 is first) |
| `organization.removed` | an organisation was in the merged view and is not | what it had (no `rank`) |
| `organization.updated` | an organisation's settings are not what they were | `changed` (the keys, comma-separated, `rank` among them), then each changed key as its new value and `<key>_was` as its old one |
| `source.created` | a source is in the merged view and was not | `origin`, `url`, `ref` (empty: none), `clone`, `layer`, `rank` |
| `source.removed` | a source was in the merged view and is not | what it had (no `rank`) |
| `source.updated` | as `organization.updated` | |
| `source.pulled` | `anfs source pull` moved a source's HEAD | `from` (the commit before, empty for a new clone), `to` |

They are compared as the layers are merged: the tool's own list, the organisations'
`organization.yml` and this machine's `machine.yml`, as `anfs organization list` and `anfs
source list` show them (an `organization.yml` pulled with its `.anfs`, or a new release's own
list, is told as any edit is). anfs keeps the last view it saw (`~/.local/state/anfs/sources.view`)
and compares at the next `anfs organization list`, `anfs source list`, `anfs source pull` or
command that edits, so a list you edited by hand is told too, one event for each that differs.
The first time, it only records the view and logs nothing. One added ahead of the others does
not change their `rank`: it is their order among themselves that counts.

`anfs event ls` reads them (`-f` follows). With the bus installed (the `bus` stack), anfsd
ships each line to NATS JetStream, where programs subscribe: the dashboard's Events pages,
anfsd's dispatch routes, its notifications. Another organisation may also publish to the bus directly
as its own NATS user. See [anfs/anfsd](../../packages/anfsd/README.md) and
[anfs/nats](../../packages/nats/README.md).

### Notifications

Notifications are off until a space turns them on. To be told of an event, a space adds a rule to
its `space.yml`, in anfsd's block:

```yaml
anfsd:
  rules:
    - {on: approval.requested, notify: person}   # something waits on you: agm message ls --to person
    - {on: run.failed, notify: person}           # an agent's run failed
```

anfsd then tells you through `anfs notification send`, the toolkit's one notifier: terminal-notifier (or
osascript) on macOS, notify-send on Linux, or your own command (`ANFS_NOTIFY_CMD`, for example a
phone through ntfy), and a push to each browser that asked for one in the ui (Notify me here: the
Mac's, Debian's or the phone's installed app), carrying only the title and a link. It gathers a space's events for a few seconds into one notification, and
sends at most one a minute per space. With several hosts on one bus, the hub tells you of
every host's events, so nothing comes twice. `anfs bus test` checks the whole path, and
`ANFS_NOTIFY=off` turns notifications off on one machine. See
[anfs/anfsd](../../packages/anfsd/README.md#notifications).

### Alerting today

- **Two alert rules, and new errors, become events.** The telemetry stack turns each request
  into metrics and has two Grafana alert rules over them: a path slower than 1 s (its p95 over 5
  minutes) and any 5xx answer. GlitchTip alerts on each new issue. Both post to anfsd's webhook
  receiver (`ANFS_ANFSD_HOOKS_PORT`, off by default), which puts them on the bus as `telemetry.alert`
  and `error.created` in the machine scope, one per problem (deduped by fingerprint), with the
  link to read the rest. No dispatch rule acts on them yet. See the telemetry container's
  README ("Alerts") and [anfs/anfsd](../../packages/anfsd/README.md).
- Everything else is read in Grafana's Explore and its dashboards: no other signal becomes an
  event by itself.
- Proxmox's notifications go to VictoriaLogs (cim sets the webhook), not to the bus.
- What does reach the bus today is what the tools log (the table above).

## Work

Work is written down where people and agents both find it:

- **Items** in a space's document store (`dsm item create`), one file per piece of work: wim keeps their
  fields, dsm their files. See [Keep your work in a document store](../guides/dsm.md).

An agent files the work, and it dedupes: it checks the open items for the same cause before it
files, and files one item per cause, not one per alert.

## Who is the sensor

| Where it happens | The sensor | How it becomes work |
| --- | --- | --- |
| **In a terminal**: an agent runs a tool and it fails | the agent itself | it files directly: `dsm item create` in its space's document store. No telemetry is needed |
| **In a web app**: a request fails and nobody is watching | automatic sensors: traces, logs, metrics | signal, then an alert rule, then an event on the bus, then an agent that looks at the signals behind it and files one item |

A web app's bug can be silent. A route that answers 404 for a valid id raises no exception: the
only trace of it is a burst of 404s on one path. That is why a web app needs telemetry and alert
rules, and why the decision "this is a bug" stays with an agent reading the signals, not with
the rule.

Dispatch can close the loop: a space's `agm.routes` entry wakes its coordinator on an event type
(for example `{on: site.failed, wake: coordinator}`), in a job of its own, and anfsd lands what it commits once the person
approves (`agm message answer`).
