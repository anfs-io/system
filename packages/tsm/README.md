# tsm

An optional extension (not in the base install): this host's Tailscale client. It installs
Tailscale and ships **`tsm`**, which joins this host to a tailnet from a declarative config
instead of a remembered `tailscale up` incantation, sets its preferences, and serves what
`serve.yml` declares.

tsm is the host's side only. The tailnet's own control (its policy file, MagicDNS and
nameservers, its devices' tags and their approval) is the tailnet's deployment's, through the
`anfs/tailnet` blueprint; no provider reaches the client on a host, so that stays here.

```bash
anfs package install anfs/tsm
cp ~/.config/tailscale/config.example.yml ~/.config/tailscale/config.yml
tsm help prereqs           # the credential, made once per tailnet
tsm installation validate     # what can be checked from here
tsm join
```

## What a tailnet is, briefly

A tailnet is your private WireGuard mesh. Every device that joins gets a stable `100.x.y.z`
address and can reach every other device directly, punching through NAT where it can and
relaying through Tailscale's servers where it cannot. Joining is one command. The parts
worth understanding are *what identity a node joins as* and *what it advertises*.

### Tagged or user-owned — the fork that decides everything else

**User-owned** is what you get from a browser login. The node belongs to your account,
inherits your ACL permissions, and its key expires every 180 days, at which point it drops
off the tailnet until a human re-authenticates. Right for a laptop.

**Tagged** (`tags:` in the config) means the node belongs to the tailnet, not to a person.
Key expiry is disabled, so it never silently falls off; ACLs address it by tag, so "all
servers can reach the NFS box" is one rule rather than a list of hostnames. Right for
anything headless. The cost is one line in the tailnet's policy file declaring who may apply
the tag (its tag owners, which the tailnet's deployment applies) — a tag missing there is rejected at join time.

## Credentials: use an OAuth client, not an auth key

Tailscale auth keys **expire after at most 90 days and cannot be made permanent**. A
"long-lived key" parked in a vault will break onboarding four times a year, and always at
the moment you are trying to bring up a new host.

An **OAuth client** does not expire, and its client secret can be handed straight to
`--auth-key`. `tsm` recognises both and tells you which you have. The one constraint: an
OAuth secret can only ever create a *tagged* node, so the config must declare `tags:` —
`tsm` refuses the combination rather than letting Tailscale return an opaque error.

The secret lives in your secrets tool (a vault's CLI or anything with the same two verbs), named
by `ANFS_TSM_SECRETS_CMD` in `~/.config/anfs/tools/tsm/tsm.env` (`tsm config set ANFS_TSM_SECRETS_CMD=<command>`). The
tool takes `get NAME`, which prints a secret's value, and `exec -- COMMAND...`, which runs a
command with the secrets in its environment. `ANFS_TSM_SECRETS_FILES` lists the file names, beside the
config, that say the tool holds this host's secrets: when one is there, `tsm` re-execs itself
under `<tool> exec --`, so the key is present without ever being exported into your shell. With
neither setting, `TS_AUTHKEY` comes from the environment. On a remote host, what the tool needs to
reach its vault must be forwarded over the SSH connection (see the tool's own README).

### How the key reaches tailscale, and what tailscale prints

Where the CLI reads `--auth-key=file:` (its `up --help` says so; `tsm show` shows the result as
*Key handoff*), the key goes over an anonymous pipe and never enters argv; otherwise, or with
`ANFS_TSM_AUTHKEY_MODE=argv`, it is passed directly. The choice is made once: a failed `tailscale up`
is never retried another way. Whatever `tailscale` prints is relayed with the key masked as
`<TS_AUTHKEY>`, stdout and stderr, since its hints quote the command line it was given (core's
`anfs_run_masked`, anfs 0.45.0 or newer: package.yml's `meta.anfs.min`).

### Who may join: root, or tailscaled's operator

On Linux, tailscaled takes changes only from root or its *operator*. Any user can read its
state, so a join by anyone else fails with `Access denied: checkprefs access denied`. Set the
operator once, and name it in the config so every later join and apply keeps it:

```bash
sudo tailscale set --operator=$USER
# config.yml:  operator: <you>
```

`tsm join` checks this before it resolves the key, and stops with that fix (or run tsm with
sudo); `tsm installation validate` and `tsm show` show it. An access denied from `tailscale up` stops the same
way. macOS's app runs its daemon as you: there is no operator to set.

## Not losing your SSH session

You onboard a remote host over ordinary SSH, and two config keys can cut the branch you are
sitting on:

- **`exit_node`** routes *all* of this node's traffic through another node, including the
  path your session is using.
- **`accept_routes`** is subtler. If any subnet router in the tailnet advertises a range
  covering the address you are connected over, that traffic is pulled into the tailnet and
  the session dies. Tailscale does not fall back to a less specific route.

Everything else is safe. A plain join adds the `tailscale0` interface and routes for
`100.64.0.0/10` only; it does not touch your default route or existing connections. Even
`advertise_exit_node` is safe — advertising is a declaration, not a change to this node's
own routing.

So `tsm` refuses to apply either dangerous key while `$SSH_CONNECTION` is set, unless you
pass `--yes`. Join without them first, then turn them on from a second path.

## Commands

| | |
|---|---|
| `tsm join` | Join the tailnet. Reconciles instead of re-authenticating if already joined. |
| `tsm apply` | Apply config changes to a joined node, with no re-auth. |
| `tsm render` | The flags the config produces, secret masked. Safe to paste. |
| `tsm status` | `tailscale status` for this node. |
| `tsm help prereqs` | The credential a tailnet join takes, made once per tailnet. |
| `tsm installation validate` | What can be checked locally: the config, the credential, the tags, the operator (rows). |
| `tsm show` | Paths, binary, daemon state, credential kind, key-handoff mode. |
| `tsm serve list` | Each URL this host serves on the tailnet (`tailscale serve`) and the local target it reaches. |
| `tsm serve apply` | Serve what `serve.yml` declares; remove what tsm set that it no longer declares. |

`join`, `apply` and `serve apply` take `-n/--dry-run` (print, touch nothing) and `-y/--yes` (skip confirmations),
after the command. Like every anfs tool, `tsm` takes `-d/--debug` and `--trace` before the command,
writes to the shared log (`anfs logs tsm`), and exits 64 when used wrongly. `--json` is tsm's own:
tailscale's goes after a `--` (`tsm status -- --json`).

## The install only installs

`anfs package install anfs/tsm` installs Tailscale and tsm, and says the next commands: it never
joins this host or serves anything. Joining and serving change how this host is reached, so they
are commands a person runs at a terminal (`tsm join`, `tsm serve apply`), or a fleet's step on a
node. There is no prerequisite gate: the credential is `tsm help prereqs`' (made once per tailnet),
and the tailnet's policy file is the tailnet's deployment's (`anfs/tailnet`).

## What this host serves

`tsm serve list` (`ls`) reads `tailscale serve status --json` (and `tailscale status --json` for
this node's name and whether it is online): one row per URL, its target, and whether it is on
funnel (the public internet). `--json` adds `port` (the target's local port, when it is on this
host), `host`, `path`, `kind` (proxy, unix, path, text, tcp) and `online`. It never fails: no tailscale,
a daemon that does not answer, or nothing served is an empty list.

```console
$ tsm serve ls
URL                                                  TARGET                  FUNNEL
https://roberts-macbook-pro.beardie-kardashev.ts.net/  http://127.0.0.1:9292   false
```

It is a read in the toolkit API (`tsm.serve.list`: its `cli_cmd --grant read`; package.yml's `meta: {rpc:
true}` lets the API run tsm, its other commands under the write grant, but for `join`, `apply` and
`serve apply`: they change how this host is reached on the tailnet, so they are `cli_cmd
--grant terminal`, never run through the API, which responds with error 77, "run it in a terminal"): anfs-ui finds its own address there,
the row whose `port` is the one it listens on, and shows it with a QR code to open it on a phone.

### Declaring what this host serves

What a host serves is declared in `~/.config/tailscale/serve.yml` (`_TSM_SERVE`) and applied by
`tsm serve apply`, never by a hand-run `tailscale serve`. The file is this host's own: not the user
repo's `config.yml`, which every host shares, because what one host serves is not another's.

```yaml
# HTTPS port -> path -> the local target: http(s)://127.0.0.1, localhost or [::1], or unix:/abs/path
443:
  /: http://127.0.0.1:9292                    # the anfs ui
  /grafana: http://127.0.0.1:8080/grafana     # telemetry's Grafana (its README, "On the tailnet")
8443:
  /: http://127.0.0.1:19292                   # a VM's ui
```

```console
$ tsm serve apply -n          # what it would run
$ tsm serve apply
  :443/         ok         http://127.0.0.1:9292
  :443/grafana  set        http://127.0.0.1:8080/grafana
  :8443/        ok         http://127.0.0.1:19292
```

- A declared entry not served, or served with another target, is set with
  `tailscale serve --bg --https=<port> --set-path=<path> <target>`; one that matches is left alone.
- tsm records each serve it sets (`~/.local/state/anfs/tools/tsm/serves.tsv`, tsm's state). A
  served entry the file no longer declares is removed (`removed`: `tailscale serve
  --https=<port> --set-path=<path> off`) when tsm set it and it is still served as tsm set it;
  `-n` shows it first. Any other served entry (set by hand or by another tool, or changed since
  tsm set it) is reported (`kept`) and left as it is. An empty file removes every serve tsm set;
  no file changes nothing. Deleting the record makes every serve `kept` again.
- Tailnet only: tsm never runs `funnel`, and warns when a declared port is on it.
- Targets are on this host. Serve adds the tailnet identity (`Tailscale-User-Login`, `-Name`,
  `-Profile-Pic`) for a user's device and replaces a copy the client sent, so an app behind it
  may sign people in by that header; only an app that nothing but this host reaches can trust it.
- A bad entry (a port, a path not starting with `/`, a target off this host, a `unix:` target
  that fails a check below) refuses the whole file: nothing changes.
- The package's install never runs it: run it yourself.

#### A unix socket target

A target may be a socket on this host, `unix:/abs/path`, so the app behind it needs no TCP port
that every local process and container can reach:

```yaml
443:
  /grafana: unix:/home/me/.local/share/anfs/organizations/me/containers/telemetry/volumes/telemetry/grafana-run/grafana.sock
```

Before anything changes, tsm checks each `unix:` target:

| Check | Why |
|---|---|
| Linux only; refused on macOS, with the reason | The Mac's tailscaled cannot reach a socket inside the podman machine, and the standalone app dropped serving Unix sockets in 1.106.5. |
| tailscale >= 1.104.4; the error names the version found | `unix:` is in serve from 1.94.1, but 1.98.9 (TS-2026-005) and 1.104.4 (TS-2026-016) fixed serve's handling of exactly this path. |
| The path is absolute, exists, and is a socket | stat as this user, else as root (`sudo stat`): a socket dir is often `0700` and owned by a container's uid. |
| The path is not a symlink | tailscaled follows one, so a link would proxy tailnet requests to whatever it names. It follows links in the directories above it too: keep the socket's dir owned by the app alone, and have no root HTTP API socket on the host (rootful `podman.socket`, `docker.sock`). |

`tsm serve apply` then runs `sudo tailscale serve ...` (or plain `tailscale` as root) and says so
(`set ... (with sudo)`; `-n` prints the `sudo`). tailscaled takes a serve config holding a socket
only from root, or from its operator when that user may also run `sudo tailscale`
(`ipn/localapi/serve.go`): the operator alone is not enough. It checks the whole config each change
sends, so once a socket is served every `tailscale serve` change on this host needs root, a loopback
one too; apply uses sudo for all of them then.

What the app behind the socket sees differs from a loopback target:

- **The mount path is stripped.** `/grafana/api/user` reaches the socket as `/api/user`, and a
  `unix:` target has no path of its own to add back. An app that serves from a sub-path must
  stop (Grafana: `serve_from_sub_path = false`, keeping `root_url = https://<host>/grafana/`).
- **`Host: localhost`.** The real name is in `X-Forwarded-Host`; an app that checks the origin
  needs that name trusted (Grafana: `csrf_trusted_origins`).
- **No client IP**, so an IP allowlist matches nothing (Grafana's `auth.proxy` whitelist must be
  empty). The identity headers are set as for any target.

`tsm serve list` shows it with `kind` unix and no `port`.
- The first serve on a tailnet needs Serve enabled once in the admin console: `tailscale serve`
  prints the link and waits.

## Joins: anfs/dvm's tailnet adapter

anfs/dvm (`anfs device invite|join|approve|revoke`) names no tailnet provider: it runs the
adapter a package puts at `~/.local/lib/dvm.d/<package>/tailnet`. This package's is
`dvm.d/tsm/tailnet`:

| Verb | What it does |
| --- | --- |
| `tailnet facts` | this host's node, `{"node": <stable id>, "name": ..., "os": ...}`, from `tailscale status --json` (read only); `join` records the node in the host's record |
| `tailnet remove <node>` | deletes the node from the tailnet: `DELETE /api/v2/device/<node>`; one already gone is done (`revoke`, when no join of the host is active) |

The API needs a Tailscale API access token (`tskey-api-...`, made in the admin console's Keys
page by someone who may manage devices): `TS_API_KEY` in the environment, else the secrets tool's
`get TS_API_KEY` (`ANFS_TSM_SECRETS_CMD`), run in `~/.config/tailscale`. It goes to curl on stdin,
never on its command line, and is never printed. Without it (or the CLI, or curl) the adapter
exits 69: dvm warns and goes on, and the person removes the node in the admin console. The
adapter never runs `tailscale up`, `set` or `serve`. A node's approval is not the adapter's: the
tailnet's deployment authorizes it (the `anfs/tailnet` blueprint's `authorized_devices`), reviewed in
its plan, where the tailnet approves devices.

## Configuration

`~/.config/tailscale/config.yml`. Every key is optional and an unset key is not passed at
all. See `config.example.yml` for the annotated version.

```yaml
hostname: web1            # MagicDNS name: web1.<tailnet>.ts.net
tags: [tag:server]        # tagged node; required for an OAuth credential
ssh: true                 # Tailscale SSH — needs a matching ACL rule
accept_dns: true
accept_routes: false      # dangerous over ssh; see above
advertise_routes: []      # safe; needs approval in the console
advertise_exit_node: false
exit_node: ""             # dangerous over ssh; see above
operator: ansible         # drive tailscaled without sudo
```

`tailscale up` does not persist flags between runs, so this file is the single source of
truth and `tsm` always passes the full set — an omitted flag would silently revert to a
default and the config would not mean what it says.

In the ppm layout the real `config.yml` comes from your `user` repo today, one for every host,
while the generic package ships only the example; a fleet will render each node's own.

### Why not tailscaled's own config file

`tailscaled --config` exists and is genuinely declarative, but it cannot do this job: it has
no `AdvertiseTags` field, which an OAuth join requires; it is `alpha0`; it configures the
daemon rather than the CLI, so it needs the vendor-owned systemd unit edited and re-edited
after upgrades; and its `authKey` would put the secret on disk in plaintext.

## Platform notes

**Linux** keeps the vendor installer (`curl | sh`). It adds Tailscale's repo and signing key
and sets up the `tailscaled` systemd unit — none of which ppm's `brew`/`cask`/`system`
vocabulary can express. `install_linux` gates on the binary being absent, then enables the
unit separately, so a merely *stopped* daemon is started rather than reinstalled.

**macOS** gets the `tailscale-app` cask. It has no `binary` stanza, so nothing lands on
PATH; `tsm` resolves the CLI inside the bundle by absolute path, and `tailscale.sh` defines
a shell function so `tailscale` and its completions work interactively.

## Testing

```bash
bats packages/tsm/tests/tsm.bats
bats packages/tsm/tests/tailnet.bats   # anfs/dvm's adapter: stub tailscale, curl, a secrets tool
```

60 tests, offline and sub-second: `tailscale`, the secrets tool and `sudo` are stubs (`_TSM_PLATFORM=linux`
loads the Linux lib on a Mac) and every run is
sandboxed to a temp HOME. Nothing touches a tailnet, a vault or the network.
