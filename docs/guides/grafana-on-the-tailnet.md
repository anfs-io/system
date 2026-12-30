# Grafana on your tailnet, signed in as you

So you want to see how your machines are doing from your phone or another laptop, wherever you
are, without opening anything to the internet or keeping one more password. This guide puts
Grafana, the charts and dashboards, on your tailnet (the private network Tailscale makes between
your own computers and phones) and signs you in by your Tailscale account.

**At the end**, `https://<host>.<tailnet>.ts.net/grafana/` opens Grafana on any of your
computers or phones on the tailnet, signed in as you. There is no Grafana password and no
anonymous access, and the people you name as operators are Grafana Admins.

**What you need first:** a machine that runs telemetry and already serves the anfs ui on its
tailnet name, with Tailscale signed in.

**The tools you'll use:** **pcm**, which runs containers for you, here `telemetry`, Grafana and
the stores it charts in one service; and **tsm**, which serves on your tailnet what one file
declares, so you never hand-type a `tailscale serve` command.

| Piece | Role | Reference |
| --- | --- | --- |
| anfs/telemetry | Grafana, published on 127.0.0.1 only; `GRAFANA_AUTH_PROXY` signs people in by a header | [its README, "On the tailnet"](https://github.com/anfs-io/anfs-extensions/blob/main/containers/telemetry/README.md) |
| anfs/tsm (`tsm`, an extension: `anfs package install anfs/tsm`) | `tsm serve apply` serves what `~/.config/tailscale/serve.yml` declares | [its README, "What this machine serves"](../../packages/tsm/README.md) |
| `tailscale serve` | tailnet-only HTTPS; adds `Tailscale-User-Login` for a user's device and replaces a copy the client sent | [kb/1312](https://tailscale.com/kb/1312/serve) |

```mermaid
flowchart LR
  P["your phone<br/>(tailnet user)"] -->|"https://host.ts.net/grafana/"| S["tailscale serve<br/>sets Tailscale-User-Login"]
  S -->|"http://127.0.0.1:8080/grafana"| G["Grafana<br/>auth.proxy"]
  S -->|"/ → 127.0.0.1:9292"| U["anfs ui"]
```

## 1. Telemetry's settings

In `~/.config/anfs/tools/pcm/containers/telemetry/local.env` (yours, this machine's):

```sh
GRAFANA_ANONYMOUS=false
GRAFANA_ROOT_URL=https://<host>.<tailnet>.ts.net/grafana/
GRAFANA_SERVE_FROM_SUB_PATH=true
GRAFANA_AUTH_PROXY=true
_ANFS_UI_OPERATORS=you@example.com        # tailnet logins, comma-separated: Grafana Admins
```

`tsm serve ls` shows your host's name. `_ANFS_UI_OPERATORS` is the same list the ui uses for its
operators: keep the ui's `local.env` the same. Then:

```sh
pcm up telemetry
pcm logs telemetry -s grafana | grep grafana-start
#   grafana-start: auth proxy: header believed from 127.0.0.1,10.89.6.7
#   grafana-start: operator you@example.com: Admin
```

With `GRAFANA_AUTH_PROXY=true` the login form and basic auth are off: the admin password is no
way in. A host without these settings (a site's telemetry) is unchanged.

## 2. Serve it

Declare the entry beside the ui's in `~/.config/tailscale/serve.yml`, never with a hand-run
`tailscale serve`:

```yaml
443:
  /: http://127.0.0.1:9292                    # the anfs ui
  /grafana: http://127.0.0.1:8080/grafana     # telemetry's GRAFANA_PORT; the path is kept
```

```sh
tsm serve apply -n     # what it would run
tsm serve apply
```

It adds and changes what the file declares and leaves anything else served as it is.

On a Linux site host, telemetry's `GRAFANA_SOCKET=true` puts Grafana on a unix socket with no
published port, so nothing on loopback takes a forged header (telemetry's README, "On a unix
socket"); its entry is then a `unix:` target, the socket's path, with no `/grafana` on it.

## 3. Check it

```sh
U=https://<host>.<tailnet>.ts.net/grafana
curl -s $U/api/user                                         # your login, isGrafanaAdmin: true for an operator
curl -s -H 'Tailscale-User-Login: admin' $U/api/user        # still you: serve replaced the header
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/grafana/api/user   # 401: no header, no way in
```

Open `$U/` in a browser on the tailnet: Grafana's home, your avatar top right.

## 4. Show this machine (optional)

Grafana holds only telemetry's own metrics until something sends it more. To see this Mac's CPU,
memory, disk and network in Site / Node Exporter Full:

```sh
ppm install anfs/node-exporter      # node_exporter on 127.0.0.1:9100, a launchd agent
echo TELEMETRY_SCRAPE_HOST=true >> ~/.config/anfs/tools/pcm/containers/telemetry/local.env
pcm up telemetry
curl -s http://127.0.0.1:8428/api/v1/query --data-urlencode 'query=up{job="host-node"}'   # 1
```

Pick the job `host-node` in the dashboard. The dashboard is written for Linux: on a Mac some
panels stay empty (the memory ones read Linux's names). Telemetry's README, "This machine", has
the settings.

## What it trusts

Grafana believes the header only from `127.0.0.1` and its own container address (where podman's
port forwarder delivers serve's requests); another container on telemetry's network is refused.
Nothing off this machine reaches port 8080. But a process on this machine, or (on a Mac) a
container through `host.containers.internal`, can send the header to `127.0.0.1:8080` and be any
login: telemetry's README has the full table, and anfs-io/docs anfs-sakp8 the open question.
Keep that in mind before running containers you do not trust beside it.
